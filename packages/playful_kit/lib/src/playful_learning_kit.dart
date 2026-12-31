import 'dart:async';
import 'dart:convert';

import 'package:playful_core/playful_core.dart';
import 'package:playful_storage_sqlite/playful_storage_sqlite.dart';

import 'views.dart';

/// Everything needed to start the kit.
class PlayfulConfiguration {
  /// Creates a configuration.
  ///
  /// [appId] identifies the consumer app in events it submits. [repository]
  /// is where data is stored; use [PlayfulLearningKit.openLocal] for a file.
  PlayfulConfiguration({
    required this.appId,
    required this.repository,
    required this.gamification,
    ContentCatalog? catalog,
    this.clock,
  }) : catalog = catalog ?? ContentCatalog.empty();

  /// Parses JSON text for the rules and the catalog.
  factory PlayfulConfiguration.fromJsonText({
    required String appId,
    required PlayfulRepository repository,
    required String gamificationJson,
    String? catalogJson,
    DateTime Function()? clock,
  }) => PlayfulConfiguration(
    appId: appId,
    repository: repository,
    gamification: GamificationConfig.fromJson(
      (jsonDecode(gamificationJson) as Map).cast<String, Object?>(),
    ),
    catalog: catalogJson == null
        ? null
        : ContentCatalog.fromJson(
            (jsonDecode(catalogJson) as Map).cast<String, Object?>(),
          ),
    clock: clock,
  );

  /// Identifier of the consumer app, snake_case.
  final String appId;

  /// Storage backend.
  final PlayfulRepository repository;

  /// Scoring, XP, rewards and achievements.
  final GamificationConfig gamification;

  /// Items and collections.
  final ContentCatalog catalog;

  /// Time source, mainly for tests.
  final DateTime Function()? clock;
}

/// Entry point for consumer apps.
///
/// ```dart
/// final kit = await PlayfulLearningKit.initialize(configuration: config);
/// await kit.profiles.ensure('kid_1', displayName: 'Mai');
/// final result = await kit.events.submit(PlayfulEvent(...));
/// ```
class PlayfulLearningKit {
  PlayfulLearningKit._(this.configuration, this._processor) {
    profiles = ProfileApi._(this);
    events = EventApi._(this);
    progress = ProgressApi._(this);
    achievements = AchievementApi._(this);
    inventory = InventoryApi._(this);
    collections = CollectionApi._(this);
  }

  /// Version of this public API. Changes only with breaking changes.
  static const apiVersion = 1;

  /// Starts the kit. Throws [ConfigurationProblem] when the rules refer to
  /// items that the catalog does not contain.
  static Future<PlayfulLearningKit> initialize({
    required PlayfulConfiguration configuration,
  }) async {
    final validator = EventValidator.typePattern;
    if (!validator.hasMatch(configuration.appId)) {
      throw ArgumentError.value(
        configuration.appId,
        'appId',
        'must be snake_case, 2-64 chars, start with a letter',
      );
    }
    final processor = EventProcessor(
      repository: configuration.repository,
      config: configuration.gamification,
      catalog: configuration.catalog,
      clock: configuration.clock,
    );
    return PlayfulLearningKit._(configuration, processor);
  }

  /// Opens a SQLite database file and starts the kit with it.
  static Future<PlayfulLearningKit> openLocal({
    required String appId,
    required String databasePath,
    required GamificationConfig gamification,
    ContentCatalog? catalog,
  }) => initialize(
    configuration: PlayfulConfiguration(
      appId: appId,
      repository: SqliteRepository.open(databasePath),
      gamification: gamification,
      catalog: catalog,
    ),
  );

  /// The configuration used.
  final PlayfulConfiguration configuration;
  final EventProcessor _processor;
  final _results = StreamController<EventResult>.broadcast();
  final _changes = StreamController<void>.broadcast();

  /// Profile registration and lookup.
  late final ProfileApi profiles;

  /// Event submission.
  late final EventApi events;

  /// XP and levels.
  late final ProgressApi progress;

  /// Achievements.
  late final AchievementApi achievements;

  /// Inventory.
  late final InventoryApi inventory;

  /// Collections.
  late final CollectionApi collections;

  /// Content definitions in use.
  ContentCatalog get catalog => configuration.catalog;

  /// Every newly processed event result (not replays). Use it to show reward
  /// animations.
  Stream<EventResult> get results => _results.stream;

  /// Fires after any change to stored data. Use it to refresh views.
  Stream<void> get changes => _changes.stream;

  /// Called by sibling engines (characters, rooms) after they write data.
  void notifyChanged() => _changes.add(null);

  PlayfulRepository get _repo => configuration.repository;

  DateTime _now() => (configuration.clock ?? () => DateTime.now().toUtc())();

  /// Closes streams and storage.
  Future<void> close() async {
    await _results.close();
    await _changes.close();
    await _repo.close();
  }
}

/// Profile registration.
class ProfileApi {
  ProfileApi._(this._kit);
  final PlayfulLearningKit _kit;

  /// Returns the profile [id], creating it when it does not exist.
  Future<Profile> ensure(String id, {required String displayName}) =>
      _kit._repo.transaction(() async {
        final existing = await _kit._repo.getProfile(id);
        if (existing != null) return existing;
        final now = _kit._now();
        final p = Profile(
          id: id,
          displayName: displayName,
          originApp: _kit.configuration.appId,
          createdAt: now,
          updatedAt: now,
        );
        await _kit._repo.saveProfile(p);
        _kit._changes.add(null);
        return p;
      });

  /// Profile by id.
  Future<Profile?> get(String id) => _kit._repo.getProfile(id);

  /// All local profiles.
  Future<List<Profile>> list() => _kit._repo.listProfiles();
}

/// Event submission.
class EventApi {
  EventApi._(this._kit);
  final PlayfulLearningKit _kit;

  /// Processes [event].
  ///
  /// Safe to retry with the same event id: a repeat returns the stored
  /// result with `replayed: true` and changes nothing.
  /// Throws [InvalidEventException], [UnknownProfileException] or
  /// [EventConflictException].
  Future<EventResult> submit(PlayfulEvent event) async {
    final r = await _kit._processor.process(event);
    if (!r.replayed) {
      _kit._results.add(r);
      _kit._changes.add(null);
    }
    return r;
  }

  /// Convenience for an event from this app's own id.
  ///
  /// When [occurredAt] is omitted the current time is used, so a retry of the
  /// same [eventId] would carry a different timestamp and be rejected as a
  /// conflict. Retry-safe callers must pass a fixed [occurredAt] (store it with
  /// the pending event) or submit a saved [PlayfulEvent] through [submit].
  Future<EventResult> report({
    required String eventId,
    required String eventType,
    required String profileId,
    required String activityId,
    DateTime? occurredAt,
    bool? completed,
    double? accuracy,
    String? difficulty,
    int? attempts,
    Map<String, Object?> extra = const {},
  }) => submit(
    PlayfulEvent(
      eventId: eventId,
      eventType: eventType,
      sourceApp: _kit.configuration.appId,
      profileId: profileId,
      activityId: activityId,
      occurredAt: occurredAt ?? _kit._now(),
      attributes: {
        ...extra,
        'completed': ?completed,
        'accuracy': ?accuracy,
        'difficulty': ?difficulty,
        'attempts': ?attempts,
      },
    ),
  );

  /// Recent processed events of a profile.
  Future<List<EventRecord>> history(String profileId, {int limit = 50}) =>
      _kit._repo.listEventRecords(profileId, limit: limit);
}

/// XP and level reads.
class ProgressApi {
  ProgressApi._(this._kit);
  final PlayfulLearningKit _kit;

  /// XP and level details, or null for an unknown profile.
  Future<ProgressSnapshot?> of(String profileId) async {
    final p = await _kit._repo.getProfile(profileId);
    if (p == null) return null;
    return ProgressSnapshot(
      p,
      _kit.configuration.gamification.levels.progress(p.xp),
    );
  }

  /// XP ledger, newest first.
  Future<List<XpTransaction>> ledger(String profileId, {int limit = 100}) =>
      _kit._repo.listXpTransactions(profileId, limit: limit);
}

/// Achievement reads.
class AchievementApi {
  AchievementApi._(this._kit);
  final PlayfulLearningKit _kit;

  /// Every defined achievement with the profile's progress.
  Future<List<AchievementStatus>> list(String profileId) async {
    final records = {
      for (final r in await _kit._repo.listAchievements(profileId))
        r.achievementId: r,
    };
    return [
      for (final d in _kit.configuration.gamification.achievements)
        AchievementStatus(d, records[d.id]),
    ];
  }
}

/// Inventory reads.
class InventoryApi {
  InventoryApi._(this._kit);
  final PlayfulLearningKit _kit;

  /// Items owned by the profile, oldest first. Entries whose definition is
  /// missing from the catalog (for example a removed pack) are skipped, not
  /// deleted.
  Future<List<InventoryItem>> list(String profileId) async => [
    for (final e in await _kit._repo.listInventory(profileId))
      if (_kit.catalog.item(e.itemId) != null)
        InventoryItem(_kit.catalog.item(e.itemId)!, e),
  ];

  /// Whether the profile owns [itemId].
  Future<bool> owns(String profileId, String itemId) async =>
      await _kit._repo.getInventoryEntry(profileId, itemId) != null;
}

/// Collection reads.
class CollectionApi {
  CollectionApi._(this._kit);
  final PlayfulLearningKit _kit;

  /// All collections with the profile's progress.
  Future<List<CollectionStatus>> list(String profileId) async {
    final owned = {
      for (final e in await _kit._repo.listInventory(profileId)) e.itemId,
    };
    final done = {
      for (final g in await _kit._repo.listGrants(profileId))
        if (g.kind == 'collection') g.key: g.createdAt,
    };
    return [
      for (final c in _kit.catalog.collections)
        CollectionStatus(
          definition: c,
          items: [for (final id in c.itemIds) _kit.catalog.item(id)!],
          ownedItemIds: owned,
          completedAt: done['collection:${c.id}'],
        ),
    ];
  }
}
