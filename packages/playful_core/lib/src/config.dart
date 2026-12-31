import 'catalog.dart';
import 'condition.dart';
import 'json_reader.dart';
import 'levels.dart';
import 'scoring.dart';

/// Names of profile counters that rules and achievements may read.
///
/// Additional dynamic counters exist: `events.type.<type>`,
/// `events.source.<app>`.
abstract final class Metrics {
  /// Events processed for the profile.
  static const eventsTotal = 'events.total';

  /// Events with `completed == true`.
  static const activitiesCompleted = 'activities.completed';

  /// Distinct activity ids seen.
  static const activitiesDistinct = 'activities.distinct';

  /// Distinct event types seen.
  static const eventTypesDistinct = 'event_types.distinct';

  /// Distinct source apps seen.
  static const sourceAppsDistinct = 'source_apps.distinct';

  /// Distinct UTC calendar days with at least one event. Never decreases.
  static const daysActive = 'days.active';

  /// Total XP.
  static const xpTotal = 'xp.total';

  /// Current level.
  static const level = 'level';

  /// Distinct items owned.
  static const itemsOwned = 'items.owned';

  /// Collections completed.
  static const collectionsCompleted = 'collections.completed';

  /// Per-type counter name.
  static String eventType(String type) => 'events.type.$type';

  /// Per-app counter name.
  static String eventSource(String app) => 'events.source.$app';
}

/// An XP rule. All matching rules apply and their XP adds up.
///
/// Conditions may use event attributes plus derived keys: `event_type`,
/// `source_app`, `activity_id`, `activity_score`, `previous_best_score`,
/// `improved` (bool), `first_attempt` (bool).
class XpRule {
  /// Creates a rule.
  const XpRule({
    required this.id,
    this.eventTypes = const [],
    this.conditions = const [],
    this.xp = 0,
    this.scoreFactor = 0,
    this.maxPerActivityPerDay,
  });

  /// Parses a rule.
  factory XpRule.fromJson(JsonReader r) {
    final xp = r.optInt('xp', 0);
    final factor = r.optNum('score_factor', 0);
    if (xp < 0 || factor < 0) {
      throw ConfigException(r.path, 'xp and score_factor must not be negative');
    }
    final cap = r.has('max_per_activity_per_day')
        ? r.integer('max_per_activity_per_day')
        : null;
    if (cap != null && cap < 1) {
      throw ConfigException(
        '${r.path}.max_per_activity_per_day',
        'must be at least 1',
      );
    }
    return XpRule(
      maxPerActivityPerDay: cap,
      id: r.string('id'),
      eventTypes: r.strings('event_types'),
      conditions: Condition.list(r, 'conditions'),
      xp: xp,
      scoreFactor: factor,
    );
  }

  /// Unique rule id.
  final String id;

  /// Event types the rule applies to; empty means all.
  final List<String> eventTypes;

  /// Extra conditions, all must pass.
  final List<Condition> conditions;

  /// Fixed XP.
  final int xp;

  /// XP per activity score point (`floor(score * factor)`).
  final double scoreFactor;

  /// How many times this rule may award XP for the same activity on the same
  /// day (see `PlayfulEvent.activityDay`). Null means no limit. Use it on
  /// participation and persistence rules so repeating an activity many times
  /// in a row cannot farm XP.
  final int? maxPerActivityPerDay;

  /// JSON form.
  Map<String, Object?> toJson() => {
    'id': id,
    'event_types': eventTypes,
    'conditions': [for (final c in conditions) c.toJson()],
    'xp': xp,
    'score_factor': scoreFactor,
    if (maxPerActivityPerDay != null)
      'max_per_activity_per_day': maxPerActivityPerDay,
  };
}

/// Grants items or XP when an event matches.
///
/// With [once] true (default) the rule fires one time per profile.
/// Otherwise it fires once per event.
class RewardRule {
  /// Creates a rule.
  const RewardRule({
    required this.id,
    required this.grants,
    this.eventTypes = const [],
    this.sourceApps = const [],
    this.conditions = const [],
    this.once = true,
  });

  /// Parses a rule.
  factory RewardRule.fromJson(JsonReader r) => RewardRule(
    id: r.string('id'),
    eventTypes: r.strings('event_types'),
    sourceApps: r.strings('source_apps'),
    conditions: Condition.list(r, 'conditions'),
    once: r.optBool('once', true),
    grants: [for (final g in r.objects('grants')) RewardGrantSpec.fromJson(g)],
  );

  /// Unique id.
  final String id;

  /// Event types; empty means all.
  final List<String> eventTypes;

  /// Source apps; empty means all.
  final List<String> sourceApps;

  /// Conditions over the event context.
  final List<Condition> conditions;

  /// One grant per profile when true.
  final bool once;

  /// What to grant.
  final List<RewardGrantSpec> grants;

  /// JSON form.
  Map<String, Object?> toJson() => {
    'id': id,
    'event_types': eventTypes,
    'source_apps': sourceApps,
    'conditions': [for (final c in conditions) c.toJson()],
    'once': once,
    'grants': [for (final g in grants) g.toJson()],
  };
}

/// Achievement categories.
const achievementCategories = [
  'milestone',
  'activity',
  'skill',
  'collection',
  'exploration',
  'consistency',
];

/// A goal on a named counter.
class AchievementDefinition {
  /// Creates a definition.
  const AchievementDefinition({
    required this.id,
    required this.title,
    required this.metric,
    required this.threshold,
    this.category = 'milestone',
    this.description = '',
    this.rewards = const [],
    this.hidden = false,
    this.iconAssetId,
  });

  /// Parses a definition.
  factory AchievementDefinition.fromJson(JsonReader r) {
    final threshold = r.integer('threshold');
    if (threshold < 1) {
      throw ConfigException('${r.path}.threshold', 'must be >= 1');
    }
    return AchievementDefinition(
      id: r.string('id'),
      title: r.string('title'),
      description: r.optString('description') ?? '',
      category: r.oneOf(
        'category',
        achievementCategories,
        fallback: 'milestone',
      ),
      metric: r.string('metric'),
      threshold: threshold,
      hidden: r.optBool('hidden', false),
      iconAssetId: r.optString('icon'),
      rewards: [
        for (final g in r.objects('rewards')) RewardGrantSpec.fromJson(g),
      ],
    );
  }

  /// Unique id.
  final String id;

  /// Display title.
  final String title;

  /// Display description.
  final String description;

  /// One of [achievementCategories].
  final String category;

  /// Counter the progress is read from.
  final String metric;

  /// Counter value at which the achievement unlocks.
  final int threshold;

  /// Rewards granted once at unlock.
  final List<RewardGrantSpec> rewards;

  /// Hide until unlocked in UIs.
  final bool hidden;

  /// Asset id of the icon.
  final String? iconAssetId;

  /// JSON form.
  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'description': description,
    'category': category,
    'metric': metric,
    'threshold': threshold,
    'hidden': hidden,
    if (iconAssetId != null) 'icon': iconAssetId,
    'rewards': [for (final g in rewards) g.toJson()],
  };
}

/// The complete rule set for one deployment.
class GamificationConfig {
  /// Creates a configuration.
  GamificationConfig({
    this.schemaVersion = currentSchemaVersion,
    this.scoring = const ScoringConfig(),
    LevelCurve? levels,
    this.xpRules = const [],
    this.rewardRules = const [],
    this.achievements = const [],
  }) : levels = levels ?? PolynomialLevelCurve(base: 100, exponent: 1.5);

  /// Parses a configuration document.
  factory GamificationConfig.fromJson(Map<String, Object?> json) {
    final r = JsonReader(json, 'config');
    final v = r.integer('schema_version');
    if (v != currentSchemaVersion) {
      throw ConfigException('config.schema_version', 'unsupported version $v');
    }
    final scoring = r.object('scoring');
    final levels = r.object('levels');
    return GamificationConfig(
      schemaVersion: v,
      scoring: scoring == null
          ? const ScoringConfig()
          : ScoringConfig.fromJson(scoring),
      levels: levels == null ? null : LevelCurve.fromJson(levels),
      xpRules: [for (final x in r.objects('xp_rules')) XpRule.fromJson(x)],
      rewardRules: [
        for (final x in r.objects('reward_rules')) RewardRule.fromJson(x),
      ],
      achievements: [
        for (final x in r.objects('achievements'))
          AchievementDefinition.fromJson(x),
      ],
    );
  }

  /// Latest configuration schema version.
  static const currentSchemaVersion = 1;

  /// Version of this document format.
  final int schemaVersion;

  /// Activity score settings.
  final ScoringConfig scoring;

  /// Level ladder.
  final LevelCurve levels;

  /// XP rules.
  final List<XpRule> xpRules;

  /// Reward rules.
  final List<RewardRule> rewardRules;

  /// Achievements.
  final List<AchievementDefinition> achievements;

  /// Checks ids and references against [catalog]. Empty list means valid.
  List<String> validate(ContentCatalog catalog) {
    final problems = <String>[];
    void dupes(String kind, Iterable<String> ids) {
      final seen = <String>{};
      for (final id in ids) {
        if (!seen.add(id)) problems.add('duplicate $kind id "$id"');
      }
    }

    dupes('xp rule', xpRules.map((e) => e.id));
    dupes('reward rule', rewardRules.map((e) => e.id));
    dupes('achievement', achievements.map((e) => e.id));
    void grants(String owner, List<RewardGrantSpec> list) {
      for (final g in list) {
        if (g.type == 'item' && catalog.item(g.itemId!) == null) {
          problems.add('$owner grants unknown item "${g.itemId}"');
        }
      }
    }

    for (final r in rewardRules) {
      grants('reward rule "${r.id}"', r.grants);
      if (r.grants.isEmpty) problems.add('reward rule "${r.id}" has no grants');
    }
    for (final a in achievements) {
      grants('achievement "${a.id}"', a.rewards);
      final t = a.iconAssetId;
      if (t != null && catalog.asset(t) == null) {
        problems.add('achievement "${a.id}" references missing asset "$t"');
      }
    }
    return problems;
  }

  /// JSON form.
  Map<String, Object?> toJson() => {
    'schema_version': schemaVersion,
    'scoring': scoring.toJson(),
    'levels': levels.toJson(),
    'xp_rules': [for (final x in xpRules) x.toJson()],
    'reward_rules': [for (final x in rewardRules) x.toJson()],
    'achievements': [for (final x in achievements) x.toJson()],
  };
}
