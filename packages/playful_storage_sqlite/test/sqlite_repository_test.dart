import 'dart:io';

import 'package:playful_core/playful_core.dart';
import 'package:playful_core/testing.dart';
import 'package:playful_storage_sqlite/playful_storage_sqlite.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

void main() {
  runRepositoryContract('sqlite', () async => SqliteRepository.inMemory());

  group('file database', () {
    late Directory dir;
    late String path;

    setUp(() {
      dir = Directory.systemTemp.createTempSync('plk_');
      path = '${dir.path}${Platform.pathSeparator}kit.db';
    });
    tearDown(() {
      try {
        dir.deleteSync(recursive: true);
      } on FileSystemException {
        // Windows may keep the WAL file locked briefly; temp dir is disposable.
      }
    });

    test('data survives close and reopen', () async {
      var repo = SqliteRepository.open(path);
      await repo.saveProfile(
        Profile(
          id: 'p1',
          displayName: 'Mai',
          createdAt: DateTime.utc(2026),
          updatedAt: DateTime.utc(2026),
          xp: 7,
        ),
      );
      await repo.putDocument('p1', 'room', 'r', {'x': 1});
      await repo.close();

      repo = SqliteRepository.open(path);
      expect((await repo.getProfile('p1'))!.xp, 7);
      expect(await repo.getDocument('p1', 'room', 'r'), {'x': 1});
      await repo.close();
    });

    test(
      'refuses a database from a newer version without modifying it',
      () async {
        final db = sqlite3.open(path);
        db.execute(
          'PRAGMA user_version = ${SqliteRepository.schemaVersion + 5}',
        );
        db.close();
        expect(
          () => SqliteRepository.open(path),
          throwsA(isA<DatabaseTooNewException>()),
        );
        final check = sqlite3.open(path);
        expect(
          check.select('PRAGMA user_version').first.values.first,
          SqliteRepository.schemaVersion + 5,
        );
        check.close();
      },
    );

    test('opening an existing v1 database is idempotent', () async {
      (await Future.value(SqliteRepository.open(path))).close();
      final again = SqliteRepository.open(path);
      expect(await again.listProfiles(), isEmpty);
      await again.close();
    });

    test(
      'full event pipeline persists across restart without duplicating rewards',
      () async {
        final config = GamificationConfig.fromJson({
          'schema_version': 1,
          'xp_rules': [
            {'id': 'p', 'xp': 10},
          ],
          'reward_rules': [
            {
              'id': 'first',
              'grants': [
                {'type': 'item', 'item': 'sticker_a'},
              ],
            },
          ],
          'achievements': [
            {
              'id': 'a1',
              'title': 'One',
              'metric': 'events.total',
              'threshold': 1,
              'rewards': [
                {'type': 'xp', 'amount': 5},
              ],
            },
          ],
        });
        final catalog = ContentCatalog(
          items: const [
            ItemDefinition(id: 'sticker_a', name: 'A', category: 'sticker'),
          ],
        );
        final ev = PlayfulEvent(
          eventId: 'e1',
          eventType: 'exercise_completed',
          sourceApp: 'app_a',
          profileId: 'p1',
          activityId: 'x',
          occurredAt: DateTime.utc(2026, 1, 1),
          attributes: {'completed': true},
        );

        var repo = SqliteRepository.open(path);
        await repo.saveProfile(
          Profile(
            id: 'p1',
            displayName: 'Mai',
            createdAt: DateTime.utc(2026),
            updatedAt: DateTime.utc(2026),
          ),
        );
        var proc = EventProcessor(
          repository: repo,
          config: config,
          catalog: catalog,
        );
        final first = await proc.process(ev);
        expect(first.totalXp, 15);
        await repo.close();

        repo = SqliteRepository.open(path);
        proc = EventProcessor(
          repository: repo,
          config: config,
          catalog: catalog,
        );
        final replay = await proc.process(ev);
        expect(replay.replayed, isTrue);
        expect((await repo.getProfile('p1'))!.xp, 15);
        expect((await repo.listInventory('p1')).single.itemId, 'sticker_a');
        expect(
          (await repo.getAchievement('p1', 'a1'))!.state,
          AchievementState.unlocked,
        );
        await repo.close();
      },
    );
  });

  test('concurrent transactions are serialized and isolated', () async {
    final repo = SqliteRepository.inMemory();
    await repo.saveProfile(
      Profile(
        id: 'p',
        displayName: 'P',
        createdAt: DateTime.utc(2026),
        updatedAt: DateTime.utc(2026),
      ),
    );
    final futures = [
      for (var i = 0; i < 20; i++)
        repo.transaction(() async {
          final c = (await repo.getCounters('p'))['n'] ?? 0;
          await Future<void>.delayed(Duration.zero);
          await repo.setCounter('p', 'n', c + 1);
        }),
    ];
    await Future.wait(futures);
    expect((await repo.getCounters('p'))['n'], 20);
    await repo.close();
  });
}
