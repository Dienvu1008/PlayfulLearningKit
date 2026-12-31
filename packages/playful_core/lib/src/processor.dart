import 'catalog.dart';
import 'condition.dart';
import 'config.dart';
import 'event.dart';
import 'models.dart';
import 'repository.dart';
import 'scoring.dart';

/// Thrown when an event fails validation. Nothing was stored.
class InvalidEventException implements Exception {
  /// Creates the exception.
  InvalidEventException(this.issues);

  /// Every problem found.
  final List<EventIssue> issues;

  @override
  String toString() => 'InvalidEventException: ${issues.join('; ')}';
}

/// Thrown when an event refers to a profile that was never registered.
class UnknownProfileException implements Exception {
  /// Creates the exception.
  UnknownProfileException(this.profileId);

  /// Missing profile id.
  final String profileId;

  @override
  String toString() =>
      'UnknownProfileException: profile "$profileId" '
      'is not registered';
}

/// Processes events deterministically and atomically.
///
/// Calls are serialized, so concurrent `process` calls cannot interleave.
class EventProcessor {
  /// Creates a processor. Throws [ConfigurationProblem] when [config] and
  /// [catalog] are inconsistent.
  EventProcessor({
    required this.repository,
    required this.config,
    ContentCatalog? catalog,
    DateTime Function()? clock,
    this.validator = const EventValidator(),
  }) : catalog = catalog ?? ContentCatalog.empty(),
       _clock = clock ?? (() => DateTime.now().toUtc()),
       _scoring = ScoringEngine(config.scoring) {
    final problems = [
      ...this.catalog.validate(),
      ...config.validate(this.catalog),
    ];
    if (problems.isNotEmpty) throw ConfigurationProblem(problems);
  }

  /// Storage.
  final PlayfulRepository repository;

  /// Rules.
  final GamificationConfig config;

  /// Content definitions.
  final ContentCatalog catalog;

  /// Event validator.
  final EventValidator validator;

  final DateTime Function() _clock;
  final ScoringEngine _scoring;
  Future<void> _tail = Future.value();

  static const _maxPasses = 12;

  /// Processes [event]. A repeat of an identical event returns the stored
  /// result with `replayed: true`. Reuse of an id with other content throws
  /// [EventConflictException].
  Future<EventResult> process(PlayfulEvent event) {
    final run = _tail.then(
      (_) => repository.transaction(() => _process(event)),
    );
    _tail = run.then((_) {}, onError: (_) {});
    return run;
  }

  Future<EventResult> _process(PlayfulEvent event) async {
    final now = _clock();
    final issues = validator.validate(event, now: now);
    if (issues.isNotEmpty) throw InvalidEventException(issues);

    final existing = await repository.getEventRecord(
      event.sourceApp,
      event.eventId,
    );
    if (existing != null) {
      if (existing.payloadHash != event.payloadHash) {
        throw EventConflictException(event.sourceApp, event.eventId);
      }
      return existing.result.asReplay();
    }

    final profile = await repository.getProfile(event.profileId);
    if (profile == null) throw UnknownProfileException(event.profileId);

    final run = _Run(
      repo: repository,
      config: config,
      catalog: catalog,
      event: event,
      now: now,
      profile: profile,
      counters: await repository.getCounters(profile.id),
    );
    await run.loadInventory();

    final score = _scoring.score(event);
    final prior = await repository.getActivityProgress(
      profile.id,
      event.activityId,
    );
    run.updateCounters(isNewActivity: prior == null);

    final context = <String, Object?>{
      ...event.attributes,
      'event_type': event.eventType,
      'source_app': event.sourceApp,
      'activity_id': event.activityId,
      'activity_day': event.activityDay,
      'activity_score': score.value,
      'previous_best_score': prior?.bestScore,
      'improved': prior != null && score.value > prior.bestScore,
      'first_attempt': prior == null,
    };
    run.context = context;

    final breakdown = <String, int>{};
    for (final rule in config.xpRules) {
      if (rule.eventTypes.isNotEmpty &&
          !rule.eventTypes.contains(event.eventType)) {
        continue;
      }
      if (!Condition.allPass(rule.conditions, context)) continue;
      final cap = rule.maxPerActivityPerDay;
      if (cap != null &&
          !run.takeSlot(
            'cap.xp.${rule.id}.${event.activityId}.${event.activityDay}',
            cap,
          )) {
        continue;
      }
      final amount = rule.xp + (score.value * rule.scoreFactor).floor();
      if (amount <= 0) continue;
      breakdown[rule.id] = amount;
      await run.addXp(amount, 'xp_rule:${rule.id}');
    }

    await repository.saveActivityProgress(
      ActivityProgress(
        profileId: profile.id,
        activityId: event.activityId,
        attempts: (prior?.attempts ?? 0) + 1,
        bestScore: prior == null || score.value > prior.bestScore
            ? score.value
            : prior.bestScore,
        lastScore: score.value,
        firstSeenAt: prior?.firstSeenAt ?? event.occurredAt,
        lastSeenAt: event.occurredAt,
      ),
    );

    for (final rule in config.rewardRules) {
      if (rule.eventTypes.isNotEmpty &&
          !rule.eventTypes.contains(event.eventType)) {
        continue;
      }
      if (rule.sourceApps.isNotEmpty &&
          !rule.sourceApps.contains(event.sourceApp)) {
        continue;
      }
      if (!Condition.allPass(rule.conditions, context)) continue;
      final key = rule.once
          ? 'rule:${rule.id}'
          : 'rule:${rule.id}:${event.sourceApp}:${event.eventId}';
      await run.applyGrants(key, 'rule', rule.grants);
    }

    for (var pass = 0; pass < _maxPasses; pass++) {
      final a = await run.evaluateAchievements();
      final c = await run.evaluateCollections();
      if (!a && !c) break;
    }

    await run.flush();
    final result = EventResult(
      eventId: event.eventId,
      profileId: profile.id,
      activityScore: score.value,
      xpAwarded: run.xpAwarded,
      totalXp: run.xp,
      previousLevel: profile.level,
      level: run.level,
      xpBreakdown: Map.unmodifiable(breakdown),
      grants: List.unmodifiable(run.outcomes),
      unlockedAchievements: List.unmodifiable(run.unlocked),
      completedCollections: List.unmodifiable(run.completed),
    );
    await repository.addEventRecord(
      EventRecord(
        sourceApp: event.sourceApp,
        eventId: event.eventId,
        profileId: profile.id,
        eventType: event.eventType,
        payloadHash: event.payloadHash,
        occurredAt: event.occurredAt,
        processedAt: now,
        result: result,
      ),
    );
    return result;
  }
}

/// Thrown when configuration and catalog do not fit together.
class ConfigurationProblem implements Exception {
  /// Creates the exception.
  ConfigurationProblem(this.problems);

  /// Human readable problems.
  final List<String> problems;

  @override
  String toString() => 'ConfigurationProblem:\n - ${problems.join('\n - ')}';
}

class _Run {
  _Run({
    required this.repo,
    required this.config,
    required this.catalog,
    required this.event,
    required this.now,
    required this.profile,
    required this.counters,
  }) : xp = profile.xp,
       level = profile.level,
       _eventKey = '${event.sourceApp}:${event.eventId}' {
    counters[Metrics.level] = level;
    counters[Metrics.xpTotal] = xp;
    _dirty.addAll([Metrics.level, Metrics.xpTotal]);
  }

  final PlayfulRepository repo;
  final GamificationConfig config;
  final ContentCatalog catalog;
  final PlayfulEvent event;
  final DateTime now;
  final Profile profile;
  final Map<String, int> counters;
  final String _eventKey;
  final _dirty = <String>{};
  final owned = <String>{};
  final outcomes = <GrantOutcome>[];
  final unlocked = <String>[];
  final completed = <String>[];
  Map<String, Object?> context = const {};
  int xp;
  int level;
  int xpAwarded = 0;
  int _seq = 0;

  Future<void> loadInventory() async {
    for (final e in await repo.listInventory(profile.id)) {
      owned.add(e.itemId);
    }
    counters[Metrics.itemsOwned] = owned.length;
    _dirty.add(Metrics.itemsOwned);
  }

  void _set(String key, int v) {
    counters[key] = v;
    _dirty.add(key);
  }

  void _inc(String key) => _set(key, (counters[key] ?? 0) + 1);

  /// Counts one use of a capped rule. Returns false when [max] is reached.
  bool takeSlot(String key, int max) {
    final used = counters[key] ?? 0;
    if (used >= max) return false;
    _set(key, used + 1);
    return true;
  }

  bool _firstSeen(String marker) {
    final k = 'seen.$marker';
    if (counters.containsKey(k)) return false;
    _set(k, 1);
    return true;
  }

  void updateCounters({required bool isNewActivity}) {
    _inc(Metrics.eventsTotal);
    _inc(Metrics.eventType(event.eventType));
    _inc(Metrics.eventSource(event.sourceApp));
    if (event.attributes['completed'] == true) {
      _inc(Metrics.activitiesCompleted);
    }
    if (isNewActivity) _inc(Metrics.activitiesDistinct);
    if (_firstSeen('type.${event.eventType}')) _inc(Metrics.eventTypesDistinct);
    if (_firstSeen('app.${event.sourceApp}')) _inc(Metrics.sourceAppsDistinct);
    if (_firstSeen('day.${event.activityDay}')) _inc(Metrics.daysActive);
  }

  Future<void> addXp(int amount, String source) async {
    if (amount <= 0) return;
    xp += amount;
    xpAwarded += amount;
    await repo.addXpTransaction(
      XpTransaction(
        id: '$_eventKey#${_seq++}',
        profileId: profile.id,
        amount: amount,
        source: source,
        balanceAfter: xp,
        eventId: event.eventId,
        createdAt: now,
      ),
    );
    level = config.levels.levelForXp(xp);
    _set(Metrics.xpTotal, xp);
    _set(Metrics.level, level);
  }

  /// Records [key] once and applies [grants]. Returns false if already granted.
  Future<bool> applyGrants(
    String key,
    String kind,
    List<RewardGrantSpec> grants,
  ) async {
    final first = await repo.tryAddGrant(
      GrantRecord(
        profileId: profile.id,
        key: key,
        kind: kind,
        eventId: event.eventId,
        createdAt: now,
        detail: {
          'grants': [for (final g in grants) g.toJson()],
        },
      ),
    );
    if (!first) return false;
    for (final g in grants) {
      if (g.type == 'xp') {
        await addXp(g.xp, 'grant:$key');
        outcomes.add(GrantOutcome(key: key, type: 'xp', xp: g.xp));
      } else {
        await _addItem(key, g);
      }
    }
    return true;
  }

  Future<void> _addItem(String key, RewardGrantSpec g) async {
    final id = g.itemId!;
    final def = catalog.item(id);
    if (def == null) throw StateError('unknown item "$id" in grant "$key"');
    final existing = await repo.getInventoryEntry(profile.id, id);
    if (existing == null) {
      final qty = def.stackable ? g.quantity : 1;
      await repo.saveInventoryEntry(
        InventoryEntry(
          profileId: profile.id,
          itemId: id,
          quantity: qty,
          acquiredAt: now,
          origin: key,
          eventId: event.eventId,
        ),
      );
      owned.add(id);
      _set(Metrics.itemsOwned, owned.length);
      outcomes.add(
        GrantOutcome(
          key: key,
          type: 'item',
          itemId: id,
          quantity: qty,
          newItem: true,
        ),
      );
    } else if (def.stackable) {
      await repo.saveInventoryEntry(
        existing.copyWith(quantity: existing.quantity + g.quantity),
      );
      outcomes.add(
        GrantOutcome(key: key, type: 'item', itemId: id, quantity: g.quantity),
      );
    } else {
      outcomes.add(GrantOutcome(key: key, type: 'item', itemId: id));
    }
  }

  Future<bool> evaluateAchievements() async {
    var changed = false;
    for (final def in config.achievements) {
      final record = await repo.getAchievement(profile.id, def.id);
      if (record?.unlockedAt != null) continue;
      final value = counters[def.metric] ?? 0;
      final reached = value >= def.threshold;
      if (reached) {
        await repo.saveAchievement(
          AchievementRecord(
            profileId: profile.id,
            achievementId: def.id,
            progress: value,
            threshold: def.threshold,
            unlockedAt: now,
          ),
        );
        unlocked.add(def.id);
        await applyGrants('ach:${def.id}', 'achievement', def.rewards);
        changed = true;
      } else if (record == null && value > 0 ||
          record != null && record.progress != value) {
        await repo.saveAchievement(
          AchievementRecord(
            profileId: profile.id,
            achievementId: def.id,
            progress: value,
            threshold: def.threshold,
          ),
        );
      }
    }
    return changed;
  }

  Future<bool> evaluateCollections() async {
    var changed = false;
    for (final c in catalog.collections) {
      if (!c.itemIds.every(owned.contains)) continue;
      final first = await applyGrants(
        'collection:${c.id}',
        'collection',
        c.rewards,
      );
      if (!first) continue;
      _inc(Metrics.collectionsCompleted);
      completed.add(c.id);
      changed = true;
    }
    return changed;
  }

  Future<void> flush() async {
    for (final k in _dirty) {
      await repo.setCounter(profile.id, k, counters[k]!);
    }
    await repo.saveProfile(
      profile.copyWith(xp: xp, level: level, updatedAt: now),
    );
  }
}
