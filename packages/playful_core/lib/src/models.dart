/// A local profile. Exists without any online account.
class Profile {
  /// Creates a profile.
  const Profile({
    required this.id,
    required this.displayName,
    required this.createdAt,
    required this.updatedAt,
    this.originApp,
    this.xp = 0,
    this.level = 1,
    this.schemaVersion = currentSchemaVersion,
  });

  /// Latest profile schema version.
  static const currentSchemaVersion = 1;

  /// Stable profile id, chosen by the consumer app or generated.
  final String id;

  /// Name shown in UIs. Use a nickname, not personal data.
  final String displayName;

  /// App that first registered the profile.
  final String? originApp;

  /// Total XP. Only ever increases.
  final int xp;

  /// Current level.
  final int level;

  /// Creation time (UTC).
  final DateTime createdAt;

  /// Last modification (UTC).
  final DateTime updatedAt;

  /// Schema version of this record.
  final int schemaVersion;

  /// Copy with changes.
  Profile copyWith({
    String? displayName,
    int? xp,
    int? level,
    DateTime? updatedAt,
  }) => Profile(
    id: id,
    displayName: displayName ?? this.displayName,
    originApp: originApp,
    xp: xp ?? this.xp,
    level: level ?? this.level,
    createdAt: createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    schemaVersion: schemaVersion,
  );

  /// JSON form.
  Map<String, Object?> toJson() => {
    'id': id,
    'display_name': displayName,
    'origin_app': originApp,
    'xp': xp,
    'level': level,
    'created_at': createdAt.toIso8601String(),
    'updated_at': updatedAt.toIso8601String(),
    'schema_version': schemaVersion,
  };
}

/// One XP ledger entry. The ledger is append-only.
class XpTransaction {
  /// Creates an entry.
  const XpTransaction({
    required this.id,
    required this.profileId,
    required this.amount,
    required this.source,
    required this.balanceAfter,
    required this.createdAt,
    this.eventId,
  });

  /// Unique id.
  final String id;

  /// Owner.
  final String profileId;

  /// Non-negative XP.
  final int amount;

  /// Origin such as `xp_rule:basic` or `grant:ach:first_steps`.
  final String source;

  /// Balance after applying this entry.
  final int balanceAfter;

  /// Triggering event, if any.
  final String? eventId;

  /// Time of the entry (UTC).
  final DateTime createdAt;
}

/// Per-profile, per-activity history.
class ActivityProgress {
  /// Creates progress.
  const ActivityProgress({
    required this.profileId,
    required this.activityId,
    required this.attempts,
    required this.bestScore,
    required this.lastScore,
    required this.firstSeenAt,
    required this.lastSeenAt,
  });

  /// Owner.
  final String profileId;

  /// Activity id.
  final String activityId;

  /// Events recorded for this activity.
  final int attempts;

  /// Highest activity score.
  final int bestScore;

  /// Most recent activity score.
  final int lastScore;

  /// First event time.
  final DateTime firstSeenAt;

  /// Latest event time.
  final DateTime lastSeenAt;
}

/// Progress state of an achievement.
enum AchievementState {
  /// No progress yet.
  locked,

  /// Some progress.
  inProgress,

  /// Done.
  unlocked,
}

/// Stored progress for one achievement.
class AchievementRecord {
  /// Creates a record.
  const AchievementRecord({
    required this.profileId,
    required this.achievementId,
    required this.progress,
    required this.threshold,
    this.unlockedAt,
  });

  /// Owner.
  final String profileId;

  /// Definition id.
  final String achievementId;

  /// Current counter value (may exceed threshold).
  final int progress;

  /// Threshold at evaluation time.
  final int threshold;

  /// Unlock time, if unlocked.
  final DateTime? unlockedAt;

  /// Derived state.
  AchievementState get state => unlockedAt != null
      ? AchievementState.unlocked
      : progress > 0
      ? AchievementState.inProgress
      : AchievementState.locked;
}

/// Record of a reward that was granted. `key` is unique per profile, which
/// makes a grant happen at most once.
class GrantRecord {
  /// Creates a record.
  const GrantRecord({
    required this.profileId,
    required this.key,
    required this.kind,
    required this.createdAt,
    this.eventId,
    this.detail = const {},
  });

  /// Owner.
  final String profileId;

  /// Deterministic key, for example `rule:first_sticker` or `ach:first_steps`.
  final String key;

  /// What caused the grant: `rule`, `achievement`, `collection`.
  final String kind;

  /// Event that caused it.
  final String? eventId;

  /// Grant time (UTC).
  final DateTime createdAt;

  /// Summary of what was granted.
  final Map<String, Object?> detail;
}

/// Ownership of an item.
class InventoryEntry {
  /// Creates an entry.
  const InventoryEntry({
    required this.profileId,
    required this.itemId,
    required this.quantity,
    required this.acquiredAt,
    required this.origin,
    this.eventId,
    this.lastUsedAt,
  });

  /// Owner.
  final String profileId;

  /// Item definition id.
  final String itemId;

  /// Owned count, at least 1.
  final int quantity;

  /// First acquisition time (UTC).
  final DateTime acquiredAt;

  /// Grant key that first gave the item.
  final String origin;

  /// Event that first gave the item.
  final String? eventId;

  /// Last time the item was used (equipped, placed).
  final DateTime? lastUsedAt;

  /// Copy with changes.
  InventoryEntry copyWith({int? quantity, DateTime? lastUsedAt}) =>
      InventoryEntry(
        profileId: profileId,
        itemId: itemId,
        quantity: quantity ?? this.quantity,
        acquiredAt: acquiredAt,
        origin: origin,
        eventId: eventId,
        lastUsedAt: lastUsedAt ?? this.lastUsedAt,
      );
}

/// Outcome of one grant in an [EventResult].
class GrantOutcome {
  /// Creates an outcome.
  const GrantOutcome({
    required this.key,
    required this.type,
    this.xp = 0,
    this.itemId,
    this.quantity = 0,
    this.newItem = false,
  });

  /// Parses stored JSON.
  factory GrantOutcome.fromJson(Map<String, Object?> j) => GrantOutcome(
    key: j['key']! as String,
    type: j['type']! as String,
    xp: j['xp'] as int? ?? 0,
    itemId: j['item'] as String?,
    quantity: j['quantity'] as int? ?? 0,
    newItem: j['new_item'] as bool? ?? false,
  );

  /// Grant key (`rule:id`, `ach:id`, `collection:id`).
  final String key;

  /// `xp` or `item`.
  final String type;

  /// XP given.
  final int xp;

  /// Item given.
  final String? itemId;

  /// Quantity added (0 when the item was already owned and not stackable).
  final int quantity;

  /// True when the profile did not own the item before.
  final bool newItem;

  /// JSON form.
  Map<String, Object?> toJson() => {
    'key': key,
    'type': type,
    'xp': xp,
    'item': itemId,
    'quantity': quantity,
    'new_item': newItem,
  };
}

/// What happened when an event was processed. Stored and returned verbatim
/// when the same event is submitted again.
class EventResult {
  /// Creates a result.
  const EventResult({
    required this.eventId,
    required this.profileId,
    required this.activityScore,
    required this.xpAwarded,
    required this.totalXp,
    required this.previousLevel,
    required this.level,
    this.xpBreakdown = const {},
    this.grants = const [],
    this.unlockedAchievements = const [],
    this.completedCollections = const [],
    this.replayed = false,
  });

  /// Parses stored JSON.
  factory EventResult.fromJson(Map<String, Object?> j) => EventResult(
    eventId: j['event_id']! as String,
    profileId: j['profile_id']! as String,
    activityScore: j['activity_score']! as int,
    xpAwarded: j['xp_awarded']! as int,
    totalXp: j['total_xp']! as int,
    previousLevel: j['previous_level']! as int,
    level: j['level']! as int,
    xpBreakdown: (j['xp_breakdown']! as Map).cast<String, int>(),
    grants: [
      for (final g in j['grants']! as List)
        GrantOutcome.fromJson((g as Map).cast<String, Object?>()),
    ],
    unlockedAchievements: (j['unlocked_achievements']! as List).cast<String>(),
    completedCollections: (j['completed_collections']! as List).cast<String>(),
  );

  /// Event id.
  final String eventId;

  /// Profile id.
  final String profileId;

  /// Activity score 0..100.
  final int activityScore;

  /// All XP added by this event, including rewards.
  final int xpAwarded;

  /// Balance after the event.
  final int totalXp;

  /// Level before the event.
  final int previousLevel;

  /// Level after the event.
  final int level;

  /// XP per rule id for scoring rules.
  final Map<String, int> xpBreakdown;

  /// Rewards granted.
  final List<GrantOutcome> grants;

  /// Achievement ids unlocked by this event.
  final List<String> unlockedAchievements;

  /// Collection ids completed by this event.
  final List<String> completedCollections;

  /// True when this is a stored result returned for a repeated submission.
  final bool replayed;

  /// Whether the level increased.
  bool get leveledUp => level > previousLevel;

  /// Items newly added to the inventory.
  List<String> get newItems => [
    for (final g in grants)
      if (g.newItem) g.itemId!,
  ];

  /// Copy marked as replayed.
  EventResult asReplay() => EventResult(
    eventId: eventId,
    profileId: profileId,
    activityScore: activityScore,
    xpAwarded: xpAwarded,
    totalXp: totalXp,
    previousLevel: previousLevel,
    level: level,
    xpBreakdown: xpBreakdown,
    grants: grants,
    unlockedAchievements: unlockedAchievements,
    completedCollections: completedCollections,
    replayed: true,
  );

  /// JSON form.
  Map<String, Object?> toJson() => {
    'event_id': eventId,
    'profile_id': profileId,
    'activity_score': activityScore,
    'xp_awarded': xpAwarded,
    'total_xp': totalXp,
    'previous_level': previousLevel,
    'level': level,
    'xp_breakdown': xpBreakdown,
    'grants': [for (final g in grants) g.toJson()],
    'unlocked_achievements': unlockedAchievements,
    'completed_collections': completedCollections,
  };
}

/// Stored event with its payload hash and result.
class EventRecord {
  /// Creates a record.
  const EventRecord({
    required this.sourceApp,
    required this.eventId,
    required this.profileId,
    required this.eventType,
    required this.payloadHash,
    required this.occurredAt,
    required this.processedAt,
    required this.result,
  });

  /// Reporting app.
  final String sourceApp;

  /// Event id.
  final String eventId;

  /// Profile.
  final String profileId;

  /// Type of the event.
  final String eventType;

  /// Hash used to detect id reuse with different content.
  final String payloadHash;

  /// When the activity happened.
  final DateTime occurredAt;

  /// When the kit processed it.
  final DateTime processedAt;

  /// Stored outcome.
  final EventResult result;
}
