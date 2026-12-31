import 'dart:async';
import 'dart:convert';

import 'package:playful_core/playful_core.dart';
import 'package:sqlite3/sqlite3.dart';

import 'migrations.dart';

/// Thrown when the database file was written by a newer version of the kit.
class DatabaseTooNewException implements Exception {
  /// Creates the exception.
  DatabaseTooNewException(this.found, this.supported);

  /// `user_version` found in the file.
  final int found;

  /// Highest version this build understands.
  final int supported;

  @override
  String toString() =>
      'DatabaseTooNewException: database schema $found is '
      'newer than supported $supported. Update the app; data was not touched.';
}

/// SQLite-backed [PlayfulRepository].
///
/// Transactions are serialized with an internal queue. Calls made from inside
/// a running transaction join it. Writes outside [transaction] are executed
/// immediately and are only atomic individually.
class SqliteRepository implements PlayfulRepository {
  SqliteRepository._(this._db);

  /// Opens (and migrates) the database at [path].
  ///
  /// [migrationScripts] replaces the built-in schema history and exists for
  /// migration tests only.
  factory SqliteRepository.open(
    String path, {
    List<String>? migrationScripts,
  }) => SqliteRepository._(
    _prepare(sqlite3.open(path), migrationScripts ?? migrations),
  );

  /// Opens a private in-memory database, mainly for tests.
  factory SqliteRepository.inMemory() =>
      SqliteRepository._(_prepare(sqlite3.openInMemory(), migrations));

  /// Highest schema version of this build.
  static int get schemaVersion => migrations.length;

  final Database _db;
  Future<void> _queue = Future.value();
  static final _inTx = Object();

  static Database _prepare(Database db, List<String> scripts) {
    try {
      // Check the version before anything writes to the file, so a database
      // from a newer build is never modified.
      final current =
          db.select('PRAGMA user_version').first.values.first as int;
      if (current > scripts.length) {
        throw DatabaseTooNewException(current, scripts.length);
      }
      db.execute('PRAGMA journal_mode = WAL');
      // Table rebuilds in migrations need FK enforcement off. The PRAGMA has
      // no effect inside a transaction, so it is switched here, and each
      // migration verifies integrity with foreign_key_check before commit.
      db.execute('PRAGMA foreign_keys = OFF');
      for (var v = current; v < scripts.length; v++) {
        db.execute('BEGIN IMMEDIATE');
        try {
          db.execute(scripts[v]);
          final broken = db.select('PRAGMA foreign_key_check');
          if (broken.isNotEmpty) {
            throw StateError(
              'Migration ${v + 1} left ${broken.length} rows that violate '
              'foreign keys (first: ${broken.first}); rolled back',
            );
          }
          db.execute('PRAGMA user_version = ${v + 1}');
          db.execute('COMMIT');
        } catch (_) {
          db.execute('ROLLBACK');
          rethrow;
        }
      }
      db.execute('PRAGMA foreign_keys = ON');
      return db;
    } catch (_) {
      db.close();
      rethrow;
    }
  }

  @override
  Future<T> transaction<T>(Future<T> Function() action) {
    if (Zone.current[_inTx] == this) return action();
    final completer = Completer<T>();
    final previous = _queue;
    _queue = completer.future.then((_) {}, onError: (_) {});
    previous.then((_) async {
      try {
        _db.execute('BEGIN IMMEDIATE');
        final T value;
        try {
          value = await runZoned(action, zoneValues: {_inTx: this});
          _db.execute('COMMIT');
        } catch (_) {
          _db.execute('ROLLBACK');
          rethrow;
        }
        completer.complete(value);
      } catch (e, s) {
        completer.completeError(e, s);
      }
    });
    return completer.future;
  }

  static String _t(DateTime d) => d.toUtc().toIso8601String();
  static DateTime _d(Object? s) => DateTime.parse(s! as String).toUtc();
  static DateTime? _dn(Object? s) => s == null ? null : _d(s);

  Profile _profile(Row r) => Profile(
    id: r['id'] as String,
    displayName: r['display_name'] as String,
    originApp: r['origin_app'] as String?,
    xp: r['xp'] as int,
    level: r['level'] as int,
    createdAt: _d(r['created_at']),
    updatedAt: _d(r['updated_at']),
    schemaVersion: r['schema_version'] as int,
  );

  @override
  Future<Profile?> getProfile(String id) async {
    final rs = _db.select('SELECT * FROM profiles WHERE id = ?', [id]);
    return rs.isEmpty ? null : _profile(rs.first);
  }

  @override
  Future<void> saveProfile(Profile p) async =>
      // UPSERT, never INSERT OR REPLACE: REPLACE deletes the old row, which
      // would fire ON DELETE CASCADE and wipe everything the profile owns.
      _db.execute(
        'INSERT INTO profiles VALUES (?,?,?,?,?,?,?,?) '
        'ON CONFLICT(id) DO UPDATE SET display_name = excluded.display_name, '
        'origin_app = excluded.origin_app, xp = excluded.xp, '
        'level = excluded.level, created_at = excluded.created_at, '
        'updated_at = excluded.updated_at, '
        'schema_version = excluded.schema_version',
        [
          p.id,
          p.displayName,
          p.originApp,
          p.xp,
          p.level,
          _t(p.createdAt),
          _t(p.updatedAt),
          p.schemaVersion,
        ],
      );

  /// Relies on ON DELETE CASCADE (schema 2), inside a transaction.
  @override
  Future<bool> deleteProfile(String id) => transaction(() async {
    _db.execute('DELETE FROM profiles WHERE id = ?', [id]);
    return _db.updatedRows == 1;
  });

  @override
  Future<List<Profile>> listProfiles() async => [
    for (final r in _db.select(
      'SELECT * FROM profiles ORDER BY created_at, id',
    ))
      _profile(r),
  ];

  EventRecord _event(Row r) => EventRecord(
    sourceApp: r['source_app'] as String,
    eventId: r['event_id'] as String,
    profileId: r['profile_id'] as String,
    eventType: r['event_type'] as String,
    payloadHash: r['payload_hash'] as String,
    occurredAt: _d(r['occurred_at']),
    processedAt: _d(r['processed_at']),
    result: EventResult.fromJson(
      (jsonDecode(r['result_json'] as String) as Map).cast<String, Object?>(),
    ),
  );

  @override
  Future<EventRecord?> getEventRecord(String app, String id) async {
    final rs = _db.select(
      'SELECT * FROM events WHERE source_app = ? AND event_id = ?',
      [app, id],
    );
    return rs.isEmpty ? null : _event(rs.first);
  }

  @override
  Future<void> addEventRecord(EventRecord r) async =>
      _db.execute('INSERT INTO events VALUES (?,?,?,?,?,?,?,?)', [
        r.sourceApp,
        r.eventId,
        r.profileId,
        r.eventType,
        r.payloadHash,
        _t(r.occurredAt),
        _t(r.processedAt),
        jsonEncode(r.result.toJson()),
      ]);

  @override
  Future<List<EventRecord>> listEventRecords(
    String profileId, {
    int limit = 100,
  }) async => [
    for (final r in _db.select(
      'SELECT * FROM events WHERE profile_id = ? ORDER BY processed_at DESC, rowid DESC LIMIT ?',
      [profileId, limit],
    ))
      _event(r),
  ];

  @override
  Future<void> addXpTransaction(XpTransaction t) async => _db.execute(
    'INSERT INTO xp_ledger (id, profile_id, amount, source, balance_after, event_id, created_at) VALUES (?,?,?,?,?,?,?)',
    [
      t.id,
      t.profileId,
      t.amount,
      t.source,
      t.balanceAfter,
      t.eventId,
      _t(t.createdAt),
    ],
  );

  @override
  Future<List<XpTransaction>> listXpTransactions(
    String profileId, {
    int limit = 100,
  }) async => [
    for (final r in _db.select(
      'SELECT * FROM xp_ledger WHERE profile_id = ? ORDER BY seq DESC LIMIT ?',
      [profileId, limit],
    ))
      XpTransaction(
        id: r['id'] as String,
        profileId: r['profile_id'] as String,
        amount: r['amount'] as int,
        source: r['source'] as String,
        balanceAfter: r['balance_after'] as int,
        eventId: r['event_id'] as String?,
        createdAt: _d(r['created_at']),
      ),
  ];

  @override
  Future<Map<String, int>> getCounters(String profileId) async => {
    for (final r in _db.select(
      'SELECT key, value FROM counters WHERE profile_id = ?',
      [profileId],
    ))
      r['key'] as String: r['value'] as int,
  };

  @override
  Future<void> setCounter(String profileId, String key, int value) async =>
      _db.execute('INSERT OR REPLACE INTO counters VALUES (?,?,?)', [
        profileId,
        key,
        value,
      ]);

  @override
  Future<ActivityProgress?> getActivityProgress(String p, String a) async {
    final rs = _db.select(
      'SELECT * FROM activity_progress WHERE profile_id = ? AND activity_id = ?',
      [p, a],
    );
    if (rs.isEmpty) return null;
    final r = rs.first;
    return ActivityProgress(
      profileId: p,
      activityId: a,
      attempts: r['attempts'] as int,
      bestScore: r['best_score'] as int,
      lastScore: r['last_score'] as int,
      firstSeenAt: _d(r['first_seen_at']),
      lastSeenAt: _d(r['last_seen_at']),
    );
  }

  @override
  Future<List<ActivityProgress>> listActivityProgress(String profileId) async =>
      [
        for (final r in _db.select(
          'SELECT * FROM activity_progress WHERE profile_id = ? ORDER BY activity_id',
          [profileId],
        ))
          ActivityProgress(
            profileId: profileId,
            activityId: r['activity_id'] as String,
            attempts: r['attempts'] as int,
            bestScore: r['best_score'] as int,
            lastScore: r['last_score'] as int,
            firstSeenAt: _d(r['first_seen_at']),
            lastSeenAt: _d(r['last_seen_at']),
          ),
      ];

  @override
  Future<void> saveActivityProgress(ActivityProgress p) async => _db.execute(
    'INSERT OR REPLACE INTO activity_progress VALUES (?,?,?,?,?,?,?)',
    [
      p.profileId,
      p.activityId,
      p.attempts,
      p.bestScore,
      p.lastScore,
      _t(p.firstSeenAt),
      _t(p.lastSeenAt),
    ],
  );

  AchievementRecord _ach(Row r) => AchievementRecord(
    profileId: r['profile_id'] as String,
    achievementId: r['achievement_id'] as String,
    progress: r['progress'] as int,
    threshold: r['threshold'] as int,
    unlockedAt: _dn(r['unlocked_at']),
  );

  @override
  Future<AchievementRecord?> getAchievement(String p, String a) async {
    final rs = _db.select(
      'SELECT * FROM achievements WHERE profile_id = ? AND achievement_id = ?',
      [p, a],
    );
    return rs.isEmpty ? null : _ach(rs.first);
  }

  @override
  Future<void> saveAchievement(AchievementRecord r) async =>
      _db.execute('INSERT OR REPLACE INTO achievements VALUES (?,?,?,?,?)', [
        r.profileId,
        r.achievementId,
        r.progress,
        r.threshold,
        r.unlockedAt == null ? null : _t(r.unlockedAt!),
      ]);

  @override
  Future<List<AchievementRecord>> listAchievements(String profileId) async => [
    for (final r in _db.select(
      'SELECT * FROM achievements WHERE profile_id = ? ORDER BY achievement_id',
      [profileId],
    ))
      _ach(r),
  ];

  @override
  Future<bool> tryAddGrant(GrantRecord g) async {
    _db.execute('INSERT OR IGNORE INTO grants VALUES (?,?,?,?,?,?)', [
      g.profileId,
      g.key,
      g.kind,
      g.eventId,
      _t(g.createdAt),
      jsonEncode(g.detail),
    ]);
    return _db.updatedRows == 1;
  }

  @override
  Future<List<GrantRecord>> listGrants(String profileId) async => [
    for (final r in _db.select(
      'SELECT * FROM grants WHERE profile_id = ? ORDER BY created_at, rowid',
      [profileId],
    ))
      GrantRecord(
        profileId: profileId,
        key: r['key'] as String,
        kind: r['kind'] as String,
        eventId: r['event_id'] as String?,
        createdAt: _d(r['created_at']),
        detail: (jsonDecode(r['detail_json'] as String) as Map)
            .cast<String, Object?>(),
      ),
  ];

  InventoryEntry _inv(Row r) => InventoryEntry(
    profileId: r['profile_id'] as String,
    itemId: r['item_id'] as String,
    quantity: r['quantity'] as int,
    acquiredAt: _d(r['acquired_at']),
    origin: r['origin'] as String,
    eventId: r['event_id'] as String?,
    lastUsedAt: _dn(r['last_used_at']),
  );

  @override
  Future<InventoryEntry?> getInventoryEntry(String p, String i) async {
    final rs = _db.select(
      'SELECT * FROM inventory WHERE profile_id = ? AND item_id = ?',
      [p, i],
    );
    return rs.isEmpty ? null : _inv(rs.first);
  }

  @override
  Future<void> saveInventoryEntry(InventoryEntry e) async =>
      _db.execute('INSERT OR REPLACE INTO inventory VALUES (?,?,?,?,?,?,?)', [
        e.profileId,
        e.itemId,
        e.quantity,
        _t(e.acquiredAt),
        e.origin,
        e.eventId,
        e.lastUsedAt == null ? null : _t(e.lastUsedAt!),
      ]);

  @override
  Future<List<InventoryEntry>> listInventory(String profileId) async => [
    for (final r in _db.select(
      'SELECT * FROM inventory WHERE profile_id = ? ORDER BY acquired_at, rowid',
      [profileId],
    ))
      _inv(r),
  ];

  @override
  Future<void> putDocument(
    String profileId,
    String kind,
    String id,
    Map<String, Object?> json,
  ) async => _db.execute('INSERT OR REPLACE INTO documents VALUES (?,?,?,?)', [
    profileId,
    kind,
    id,
    jsonEncode(json),
  ]);

  @override
  Future<Map<String, Object?>?> getDocument(
    String profileId,
    String kind,
    String id,
  ) async {
    final rs = _db.select(
      'SELECT json FROM documents WHERE profile_id = ? AND kind = ? AND id = ?',
      [profileId, kind, id],
    );
    return rs.isEmpty
        ? null
        : (jsonDecode(rs.first['json'] as String) as Map)
              .cast<String, Object?>();
  }

  @override
  Future<Map<String, Map<String, Object?>>> listDocuments(
    String profileId,
    String kind,
  ) async => {
    for (final r in _db.select(
      'SELECT id, json FROM documents WHERE profile_id = ? AND kind = ?',
      [profileId, kind],
    ))
      r['id'] as String: (jsonDecode(r['json'] as String) as Map)
          .cast<String, Object?>(),
  };

  @override
  Future<void> deleteDocument(String profileId, String kind, String id) async =>
      _db.execute(
        'DELETE FROM documents WHERE profile_id = ? AND kind = ? AND id = ?',
        [profileId, kind, id],
      );

  @override
  Future<void> close() async {
    await _queue;
    _db.close();
  }
}
