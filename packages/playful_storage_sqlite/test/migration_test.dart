import 'dart:io';

import 'package:playful_core/playful_core.dart';
import 'package:playful_storage_sqlite/playful_storage_sqlite.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

/// Tests of the migration *runner* using synthetic scripts. The real production
/// migration history is tested in schema_v2_test.dart.
void main() {
  late Directory dir;
  late String path;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('plk_mig_');
    path = '${dir.path}${Platform.pathSeparator}kit.db';
  });
  tearDown(() {
    try {
      dir.deleteSync(recursive: true);
    } on FileSystemException {
      // temp only
    }
  });

  final v1 = [migrations.first];
  const addAvatar = 'ALTER TABLE profiles ADD COLUMN avatar TEXT;';
  int version() {
    final db = sqlite3.open(path);
    final v = db.select('PRAGMA user_version').first.values.first as int;
    db.close();
    return v;
  }

  Future<void> seed() async {
    final repo = SqliteRepository.open(path, migrationScripts: v1);
    await repo.saveProfile(
      Profile(
        id: 'p1',
        displayName: 'Mai',
        xp: 42,
        createdAt: DateTime.utc(2026),
        updatedAt: DateTime.utc(2026),
      ),
    );
    await repo.setCounter('p1', 'events.total', 3);
    await repo.putDocument('p1', 'room', 'r', {'k': 1});
    await repo.close();
  }

  test(
    'a store built with only the released migration 1 is at version 1',
    () async {
      await seed();
      expect(version(), 1);
    },
  );

  test('runner: a synthetic second migration keeps every row and applies the change', () async {
    await seed();
    final up = SqliteRepository.open(
      path,
      migrationScripts: [...v1, addAvatar],
    );
    expect((await up.getProfile('p1'))!.xp, 42);
    expect((await up.getCounters('p1'))['events.total'], 3);
    expect(await up.getDocument('p1', 'room', 'r'), {'k': 1});
    await up.close();
    expect(version(), 2);
    final db = sqlite3.open(path);
    final cols = db
        .select('PRAGMA table_info(profiles)')
        .map((r) => r['name'])
        .toList();
    db.close();
    expect(cols, contains('avatar'));
  });

  test('runner: a failing migration leaves the database at its old version, untouched', () async {
    await seed();
    expect(
      () => SqliteRepository.open(
        path,
        migrationScripts: [
          ...v1,
          '$addAvatar INSERT INTO profiles(id) VALUES (NULL); ALTER TABLE does_not_exist ADD COLUMN x;',
        ],
      ),
      throwsA(isA<SqliteException>()),
    );
    expect(version(), 1);
    final db = sqlite3.open(path);
    final cols = db
        .select('PRAGMA table_info(profiles)')
        .map((r) => r['name'])
        .toList();
    final n = db.select('SELECT COUNT(*) AS n FROM profiles').first['n'];
    db.close();
    expect(
      cols,
      isNot(contains('avatar')),
      reason: 'the partial change was rolled back',
    );
    expect(n, 1);
    // And the good schema still opens afterwards.
    final ok = SqliteRepository.open(path, migrationScripts: v1);
    expect((await ok.getProfile('p1'))!.displayName, 'Mai');
    await ok.close();
  });

  test(
    'an older build refuses a newer database and does not touch it',
    () async {
      await seed();
      (SqliteRepository.open(
        path,
        migrationScripts: [...v1, addAvatar],
      )).close();
      expect(version(), 2);
      expect(
        () => SqliteRepository.open(path, migrationScripts: v1),
        throwsA(isA<DatabaseTooNewException>()),
      );
      expect(version(), 2);
    },
  );

  test('migrations run once and reopening is a no-op', () async {
    await seed();
    for (var i = 0; i < 3; i++) {
      final r = SqliteRepository.open(
        path,
        migrationScripts: [...v1, addAvatar],
      );
      await r.close();
    }
    expect(version(), 2);
  });
}
