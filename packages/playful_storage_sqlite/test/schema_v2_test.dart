import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:playful_core/playful_core.dart';
import 'package:playful_storage_sqlite/playful_storage_sqlite.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

/// Tests the real production migration history (not synthetic scripts).
void main() {
  late Directory dir;
  late String path;
  final t0 = DateTime.utc(2026, 1, 1);

  setUp(() {
    dir = Directory.systemTemp.createTempSync('plk_v2_');
    path = '${dir.path}${Platform.pathSeparator}kit.db';
  });
  tearDown(() {
    try {
      dir.deleteSync(recursive: true);
    } on FileSystemException {
      // temp only
    }
  });

  Profile profile(String id, {int xp = 0}) => Profile(
    id: id,
    displayName: 'Kid $id',
    xp: xp,
    createdAt: t0,
    updatedAt: t0,
  );

  T raw<T>(T Function(Database db) f) {
    final db = sqlite3.open(path);
    try {
      return f(db);
    } finally {
      db.close();
    }
  }

  int version() =>
      raw((db) => db.select('PRAGMA user_version').first.values.first as int);

  test('released migration 1 is frozen (byte-for-byte)', () {
    // Never edit a released migration. If this fails, revert the edit and
    // append a new migration instead.
    expect(
      sha256
          .convert(utf8.encode(migrations[0].replaceAll('\r\n', '\n')))
          .toString(),
      _migration1Sha256,
    );
    expect(SqliteRepository.schemaVersion, 2);
  });

  test(
    'a fresh database is created at schema 2 with foreign keys on',
    () async {
      final repo = SqliteRepository.open(path);
      await repo.close();
      expect(version(), 2);
      final fks = raw(
        (db) => db
            .select(
              "SELECT m.name AS t FROM sqlite_master m, pragma_foreign_key_list(m.name) f "
              "WHERE m.type = 'table' AND f.\"table\" = 'profiles' AND f.on_delete = 'CASCADE'",
            )
            .map((r) => r['t'] as String)
            .toSet(),
      );
      expect(fks, {
        'events',
        'xp_ledger',
        'counters',
        'activity_progress',
        'achievements',
        'grants',
        'inventory',
        'documents',
      });
    },
  );

  test('records for an unknown profile are refused at schema 2', () async {
    final repo = SqliteRepository.open(path);
    await expectLater(
      repo.setCounter('ghost', 'k', 1),
      throwsA(isA<SqliteException>()),
    );
    await expectLater(
      repo.saveInventoryEntry(
        InventoryEntry(
          profileId: 'ghost',
          itemId: 'i',
          quantity: 1,
          acquiredAt: t0,
          origin: 'o',
        ),
      ),
      throwsA(isA<SqliteException>()),
    );
    await repo.close();
  });

  test('upgrading a real v1 database built by the full kit keeps all data', () async {
    // Build with the released v1 schema exactly as a v1 app would.
    var repo = SqliteRepository.open(path, migrationScripts: [migrations[0]]);
    final config = GamificationConfig.fromJson({
      'schema_version': 1,
      'xp_rules': [
        {'id': 'p', 'xp': 10},
      ],
      'reward_rules': [
        {
          'id': 'r',
          'grants': [
            {'type': 'item', 'item': 'i1'},
          ],
        },
      ],
      'achievements': [
        {'id': 'a1', 'title': 'A', 'metric': 'events.total', 'threshold': 1},
      ],
    });
    final catalog = ContentCatalog(
      items: const [ItemDefinition(id: 'i1', name: 'I', category: 'sticker')],
    );
    for (final p in ['kid_1', 'kid_2']) {
      await repo.saveProfile(profile(p));
    }
    var proc = EventProcessor(
      repository: repo,
      config: config,
      catalog: catalog,
    );
    for (final p in ['kid_1', 'kid_2']) {
      for (var i = 0; i < 3; i++) {
        await proc.process(
          PlayfulEvent(
            eventId: '$p-$i',
            eventType: 'exercise_completed',
            sourceApp: 'app_a',
            profileId: p,
            activityId: 'a$i',
            occurredAt: t0.add(Duration(days: i)),
            attributes: {'completed': true},
          ),
        );
      }
    }
    await repo.putDocument('kid_1', 'room', 'room_bedroom', {
      'placements': [1, 2],
    });
    await repo.putDocument('kid_1', 'character', 'char_bolt', {
      'equipped': {'head': 'hat'},
    });
    await repo.close();
    expect(version(), 1);

    // A row whose profile does not exist (possible in v1, which had no FKs).
    raw(
      (db) => db.execute(
        "INSERT INTO counters VALUES ('ghost', 'events.total', 7)",
      ),
    );

    String dump(Database db) => [
      for (final t in [
        'profiles',
        'events',
        'xp_ledger',
        'counters',
        'activity_progress',
        'achievements',
        'grants',
        'inventory',
        'documents',
      ])
        jsonEncode(
          db
              .select(
                "SELECT * FROM $t WHERE ${t == 'profiles' ? 'id' : 'profile_id'} != 'ghost' ORDER BY 1, 2",
              )
              .map((r) => r.values)
              .toList(),
        ),
    ].join('\n');
    final before = raw(dump);

    // Upgrade with the current build.
    repo = SqliteRepository.open(path);
    expect(version(), 2);
    expect(
      raw(dump),
      before,
      reason: 'every row of every real profile is preserved',
    );

    final orphans = raw(
      (db) => db.select(
        'SELECT table_name, profile_id, row_json FROM orphan_records',
      ),
    );
    expect(orphans.length, 1);
    expect(orphans.single['table_name'], 'counters');
    expect(jsonDecode(orphans.single['row_json'] as String), {
      'profile_id': 'ghost',
      'key': 'events.total',
      'value': 7,
    });
    expect(raw((db) => db.select('PRAGMA foreign_key_check')), isEmpty);

    // The upgraded store keeps working: idempotency and ledger order.
    proc = EventProcessor(repository: repo, config: config, catalog: catalog);
    final replay = await proc.process(
      PlayfulEvent(
        eventId: 'kid_1-0',
        eventType: 'exercise_completed',
        sourceApp: 'app_a',
        profileId: 'kid_1',
        activityId: 'a0',
        occurredAt: t0,
        attributes: {'completed': true},
      ),
    );
    expect(replay.replayed, isTrue);
    await proc.process(
      PlayfulEvent(
        eventId: 'kid_1-new',
        eventType: 'exercise_completed',
        sourceApp: 'app_a',
        profileId: 'kid_1',
        activityId: 'a9',
        occurredAt: t0,
        attributes: {'completed': true},
      ),
    );
    final ledger = await repo.listXpTransactions('kid_1');
    expect(
      ledger.first.id,
      startsWith('app_a:kid_1-new'),
      reason: 'new entries sort after migrated ones',
    );
    expect(ledger.first.balanceAfter, 40);
    expect((await repo.getProfile('kid_1'))!.xp, 40);

    // And deletion now cascades.
    expect(await repo.deleteProfile('kid_1'), isTrue);
    final left = raw(
      (db) => [
        for (final t in [
          'events',
          'xp_ledger',
          'counters',
          'activity_progress',
          'achievements',
          'grants',
          'inventory',
          'documents',
        ])
          db
                  .select(
                    "SELECT COUNT(*) AS n FROM $t WHERE profile_id = 'kid_1'",
                  )
                  .first['n']
              as int,
      ],
    );
    expect(left, List.filled(8, 0));
    expect((await repo.getProfile('kid_2'))!.xp, 30);
    expect((await repo.listInventory('kid_2')).single.itemId, 'i1');
    await repo.close();
  });

  test(
    'a failure in the middle of a cascade rolls the whole deletion back',
    () async {
      final repo = SqliteRepository.open(path);
      await repo.saveProfile(profile('p1', xp: 5));
      await repo.setCounter('p1', 'k', 1);
      await repo.saveInventoryEntry(
        InventoryEntry(
          profileId: 'p1',
          itemId: 'i',
          quantity: 1,
          acquiredAt: t0,
          origin: 'o',
        ),
      );
      await repo.putDocument('p1', 'room', 'r', {'a': 1});
      await repo.close();
      // Simulate a storage fault during the cascade.
      raw(
        (db) => db.execute(
          "CREATE TRIGGER fail_inv BEFORE DELETE ON inventory BEGIN SELECT RAISE(ABORT, 'disk fault'); END",
        ),
      );
      final again = SqliteRepository.open(path);
      await expectLater(
        again.deleteProfile('p1'),
        throwsA(isA<SqliteException>()),
      );
      expect((await again.getProfile('p1'))!.xp, 5);
      expect(await again.getCounters('p1'), {'k': 1});
      expect(await again.getDocument('p1', 'room', 'r'), {'a': 1});
      expect((await again.listInventory('p1')).length, 1);
      await again.close();
    },
  );

  test(
    'a database from a newer build is refused and left byte-identical',
    () async {
      (SqliteRepository.open(path)).close();
      raw((db) => db.execute('PRAGMA user_version = 9'));
      // Flush WAL into the main file so the file alone is the full state.
      raw((db) => db.execute('PRAGMA wal_checkpoint(TRUNCATE)'));
      final before = sha256.convert(File(path).readAsBytesSync()).toString();
      expect(
        () => SqliteRepository.open(path),
        throwsA(isA<DatabaseTooNewException>()),
      );
      expect(sha256.convert(File(path).readAsBytesSync()).toString(), before);
      expect(version(), 9);
    },
  );

  test(
    'a migration that would leave broken references is rolled back',
    () async {
      (SqliteRepository.open(path, migrationScripts: [migrations[0]])).close();
      raw(
        (db) => db.execute(
          "INSERT INTO inventory VALUES ('ghost','i',1,'2026','o',NULL,NULL)",
        ),
      );
      // A faulty migration that adds an FK table but forgets to move orphans.
      const faulty = '''
CREATE TABLE inv2 (profile_id TEXT NOT NULL REFERENCES profiles(id), item_id TEXT NOT NULL);
INSERT INTO inv2 SELECT profile_id, item_id FROM inventory;
''';
      expect(
        () => SqliteRepository.open(
          path,
          migrationScripts: [migrations[0], faulty],
        ),
        throwsA(isA<StateError>()),
      );
      expect(version(), 1);
      expect(
        raw(
          (db) =>
              db.select("SELECT name FROM sqlite_master WHERE name = 'inv2'"),
        ),
        isEmpty,
      );
    },
  );
}

/// SHA-256 of migration 1 as released in 9da1861 (line endings normalized).
const _migration1Sha256 =
    '251666738a71b5d072915631eec29a1ffdf089167ddc08e250c0ce6f2f04d4c5';
