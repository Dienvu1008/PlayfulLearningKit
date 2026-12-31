import 'models.dart';
import 'repository.dart';

/// Thrown when a snapshot cannot be restored without overwriting data.
class SnapshotConflictException implements Exception {
  /// Creates the exception.
  SnapshotConflictException(this.message);

  /// Explanation.
  final String message;

  @override
  String toString() => 'SnapshotConflictException: $message';
}

/// A complete, versioned copy of one profile's data.
///
/// Used for backup, moving to another device, and as the unit a future
/// [SyncTransport] would carry. Every record has a globally stable key
/// (event: source app + id, grant: key, XP entry: id, item: id), so merging
/// two snapshots later is a set union.
class ProfileSnapshot {
  /// Creates a snapshot.
  const ProfileSnapshot({
    required this.profile,
    required this.exportedAt,
    this.events = const [],
    this.xpLedger = const [],
    this.grants = const [],
    this.inventory = const [],
    this.achievements = const [],
    this.activities = const [],
    this.counters = const {},
    this.documents = const {},
    this.schemaVersion = currentSchemaVersion,
  });

  /// Parses a snapshot. Throws [FormatException] for unsupported versions.
  factory ProfileSnapshot.fromJson(Map<String, Object?> j) {
    final v = j['schema_version'];
    if (v != currentSchemaVersion) {
      throw FormatException('Unsupported snapshot version $v');
    }
    DateTime d(Object? s) => DateTime.parse(s! as String);
    DateTime? dn(Object? s) => s == null ? null : d(s);
    List<Map<String, Object?>> list(String k) => [
      for (final e in (j[k] as List? ?? const []))
        (e as Map).cast<String, Object?>(),
    ];
    final p = (j['profile']! as Map).cast<String, Object?>();
    return ProfileSnapshot(
      exportedAt: d(j['exported_at']),
      profile: Profile(
        id: p['id']! as String,
        displayName: p['display_name']! as String,
        originApp: p['origin_app'] as String?,
        xp: p['xp']! as int,
        level: p['level']! as int,
        createdAt: d(p['created_at']),
        updatedAt: d(p['updated_at']),
        schemaVersion: p['schema_version'] as int? ?? 1,
      ),
      events: [
        for (final e in list('events'))
          EventRecord(
            sourceApp: e['source_app']! as String,
            eventId: e['event_id']! as String,
            profileId: e['profile_id']! as String,
            eventType: e['event_type']! as String,
            payloadHash: e['payload_hash']! as String,
            occurredAt: d(e['occurred_at']),
            processedAt: d(e['processed_at']),
            result: EventResult.fromJson(
              (e['result']! as Map).cast<String, Object?>(),
            ),
          ),
      ],
      xpLedger: [
        for (final e in list('xp_ledger'))
          XpTransaction(
            id: e['id']! as String,
            profileId: e['profile_id']! as String,
            amount: e['amount']! as int,
            source: e['source']! as String,
            balanceAfter: e['balance_after']! as int,
            eventId: e['event_id'] as String?,
            createdAt: d(e['created_at']),
          ),
      ],
      grants: [
        for (final e in list('grants'))
          GrantRecord(
            profileId: e['profile_id']! as String,
            key: e['key']! as String,
            kind: e['kind']! as String,
            eventId: e['event_id'] as String?,
            createdAt: d(e['created_at']),
            detail: (e['detail'] as Map? ?? const {}).cast<String, Object?>(),
          ),
      ],
      inventory: [
        for (final e in list('inventory'))
          InventoryEntry(
            profileId: e['profile_id']! as String,
            itemId: e['item_id']! as String,
            quantity: e['quantity']! as int,
            acquiredAt: d(e['acquired_at']),
            origin: e['origin']! as String,
            eventId: e['event_id'] as String?,
            lastUsedAt: dn(e['last_used_at']),
          ),
      ],
      achievements: [
        for (final e in list('achievements'))
          AchievementRecord(
            profileId: e['profile_id']! as String,
            achievementId: e['achievement_id']! as String,
            progress: e['progress']! as int,
            threshold: e['threshold']! as int,
            unlockedAt: dn(e['unlocked_at']),
          ),
      ],
      activities: [
        for (final e in list('activities'))
          ActivityProgress(
            profileId: e['profile_id']! as String,
            activityId: e['activity_id']! as String,
            attempts: e['attempts']! as int,
            bestScore: e['best_score']! as int,
            lastScore: e['last_score']! as int,
            firstSeenAt: d(e['first_seen_at']),
            lastSeenAt: d(e['last_seen_at']),
          ),
      ],
      counters: (j['counters'] as Map? ?? const {}).cast<String, int>(),
      documents: {
        for (final k in (j['documents'] as Map? ?? const {}).entries)
          k.key as String: {
            for (final d in (k.value as Map).entries)
              d.key as String: (d.value as Map).cast<String, Object?>(),
          },
      },
    );
  }

  /// Latest snapshot schema version.
  static const currentSchemaVersion = 1;

  /// Document kinds that are exported.
  static const documentKinds = ['character', 'room', 'preferences'];

  /// Snapshot format version.
  final int schemaVersion;

  /// When it was taken (UTC).
  final DateTime exportedAt;

  /// The profile record.
  final Profile profile;

  /// Processed events with their stored results.
  final List<EventRecord> events;

  /// XP ledger, oldest first.
  final List<XpTransaction> xpLedger;

  /// Reward grants.
  final List<GrantRecord> grants;

  /// Inventory.
  final List<InventoryEntry> inventory;

  /// Achievement progress.
  final List<AchievementRecord> achievements;

  /// Per-activity history.
  final List<ActivityProgress> activities;

  /// Counters used by achievements.
  final Map<String, int> counters;

  /// Documents by kind then id (characters, rooms, preferences).
  final Map<String, Map<String, Map<String, Object?>>> documents;

  String _t(DateTime d) => d.toUtc().toIso8601String();

  /// JSON form.
  Map<String, Object?> toJson() => {
    'schema_version': schemaVersion,
    'exported_at': _t(exportedAt),
    'profile': profile.toJson(),
    'events': [
      for (final e in events)
        {
          'source_app': e.sourceApp,
          'event_id': e.eventId,
          'profile_id': e.profileId,
          'event_type': e.eventType,
          'payload_hash': e.payloadHash,
          'occurred_at': _t(e.occurredAt),
          'processed_at': _t(e.processedAt),
          'result': e.result.toJson(),
        },
    ],
    'xp_ledger': [
      for (final e in xpLedger)
        {
          'id': e.id,
          'profile_id': e.profileId,
          'amount': e.amount,
          'source': e.source,
          'balance_after': e.balanceAfter,
          'event_id': e.eventId,
          'created_at': _t(e.createdAt),
        },
    ],
    'grants': [
      for (final e in grants)
        {
          'profile_id': e.profileId,
          'key': e.key,
          'kind': e.kind,
          'event_id': e.eventId,
          'created_at': _t(e.createdAt),
          'detail': e.detail,
        },
    ],
    'inventory': [
      for (final e in inventory)
        {
          'profile_id': e.profileId,
          'item_id': e.itemId,
          'quantity': e.quantity,
          'acquired_at': _t(e.acquiredAt),
          'origin': e.origin,
          'event_id': e.eventId,
          'last_used_at': e.lastUsedAt == null ? null : _t(e.lastUsedAt!),
        },
    ],
    'achievements': [
      for (final e in achievements)
        {
          'profile_id': e.profileId,
          'achievement_id': e.achievementId,
          'progress': e.progress,
          'threshold': e.threshold,
          'unlocked_at': e.unlockedAt == null ? null : _t(e.unlockedAt!),
        },
    ],
    'activities': [
      for (final e in activities)
        {
          'profile_id': e.profileId,
          'activity_id': e.activityId,
          'attempts': e.attempts,
          'best_score': e.bestScore,
          'last_score': e.lastScore,
          'first_seen_at': _t(e.firstSeenAt),
          'last_seen_at': _t(e.lastSeenAt),
        },
    ],
    'counters': counters,
    'documents': documents,
  };

  /// Reads everything about [profileId] from [repo]. Returns null for an
  /// unknown profile. Runs in one transaction so the copy is consistent.
  static Future<ProfileSnapshot?> export(
    PlayfulRepository repo,
    String profileId, {
    DateTime? now,
  }) => repo.transaction(() async {
    final p = await repo.getProfile(profileId);
    if (p == null) return null;
    final ledger = await repo.listXpTransactions(profileId, limit: 1 << 30);
    final events = await repo.listEventRecords(profileId, limit: 1 << 30);
    return ProfileSnapshot(
      exportedAt: (now ?? DateTime.now()).toUtc(),
      profile: p,
      events: events.reversed.toList(),
      xpLedger: ledger.reversed.toList(),
      grants: await repo.listGrants(profileId),
      inventory: await repo.listInventory(profileId),
      achievements: await repo.listAchievements(profileId),
      activities: await repo.listActivityProgress(profileId),
      counters: await repo.getCounters(profileId),
      documents: {
        for (final k in documentKinds)
          k: await repo.listDocuments(profileId, k),
      },
    );
  });

  /// Writes this snapshot into [repo] as a new profile.
  ///
  /// Refuses (throws [SnapshotConflictException], changing nothing) if the
  /// profile already exists, so a restore can never overwrite or silently
  /// merge into existing progress.
  Future<void> restore(PlayfulRepository repo) => repo.transaction(() async {
    if (await repo.getProfile(profile.id) != null) {
      throw SnapshotConflictException(
        'Profile "${profile.id}" already exists in this store. '
        'Restore into an empty store or choose another profile id.',
      );
    }
    await repo.saveProfile(profile);
    for (final e in events) {
      await repo.addEventRecord(e);
    }
    for (final x in xpLedger) {
      await repo.addXpTransaction(x);
    }
    for (final g in grants) {
      await repo.tryAddGrant(g);
    }
    for (final i in inventory) {
      await repo.saveInventoryEntry(i);
    }
    for (final a in achievements) {
      await repo.saveAchievement(a);
    }
    for (final a in activities) {
      await repo.saveActivityProgress(a);
    }
    for (final c in counters.entries) {
      await repo.setCounter(profile.id, c.key, c.value);
    }
    for (final k in documents.entries) {
      for (final d in k.value.entries) {
        await repo.putDocument(profile.id, k.key, d.key, d.value);
      }
    }
  });
}

/// Moves snapshots to and from somewhere else (a server, a file share, another
/// device). The kit ships no implementation: it is offline-first and sends
/// nothing anywhere unless an app adds a transport and the guardian agrees.
///
/// Consistency model for implementers: records are keyed by globally stable
/// ids and are append-only or monotonic (XP never decreases, grants happen
/// once, achievements stay unlocked), so merging two snapshots is a set union
/// and needs no conflict resolution beyond "keep the earliest timestamp".
abstract class SyncTransport {
  /// Uploads [snapshot], replacing the remote copy for its profile.
  Future<void> push(ProfileSnapshot snapshot);

  /// Downloads the latest snapshot of [profileId], or null if none exists.
  Future<ProfileSnapshot?> pull(String profileId);
}
