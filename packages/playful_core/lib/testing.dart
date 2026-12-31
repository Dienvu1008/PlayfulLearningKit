/// Contract tests that every [PlayfulRepository] implementation must pass.
library;

import 'package:test/test.dart';

import 'playful_core.dart';

/// Registers the repository contract tests. [create] must return a fresh,
/// empty repository each time.
void runRepositoryContract(
  String name,
  Future<PlayfulRepository> Function() create,
) {
  group('repository contract: $name', () {
    late PlayfulRepository repo;
    final t0 = DateTime.utc(2026, 1, 1);

    setUp(() async => repo = await create());
    tearDown(() async => repo.close());

    Profile profile(String id) => Profile(
      id: id,
      displayName: 'Kid $id',
      originApp: 'app_a',
      createdAt: t0,
      updatedAt: t0,
    );

    test('profiles round trip', () async {
      await repo.saveProfile(profile('p1'));
      await repo.saveProfile(profile('p1').copyWith(xp: 40, level: 2));
      final p = (await repo.getProfile('p1'))!;
      expect(
        [p.xp, p.level, p.displayName, p.originApp],
        [40, 2, 'Kid p1', 'app_a'],
      );
      expect(p.createdAt, t0);
      expect(await repo.getProfile('nope'), isNull);
      expect((await repo.listProfiles()).length, 1);
    });

    test('counters are per profile', () async {
      await repo.setCounter('p1', 'a', 1);
      await repo.setCounter('p1', 'a', 5);
      await repo.setCounter('p2', 'a', 9);
      expect(await repo.getCounters('p1'), {'a': 5});
      expect(await repo.getCounters('none'), isEmpty);
    });

    test('grants are unique per profile and key', () async {
      GrantRecord g(String p) => GrantRecord(
        profileId: p,
        key: 'rule:x',
        kind: 'rule',
        createdAt: t0,
        detail: {'a': 1},
      );
      expect(await repo.tryAddGrant(g('p1')), isTrue);
      expect(await repo.tryAddGrant(g('p1')), isFalse);
      expect(await repo.tryAddGrant(g('p2')), isTrue);
      final list = await repo.listGrants('p1');
      expect(list.single.detail, {'a': 1});
    });

    test('inventory round trip', () async {
      await repo.saveInventoryEntry(
        InventoryEntry(
          profileId: 'p1',
          itemId: 'i',
          quantity: 1,
          acquiredAt: t0,
          origin: 'rule:x',
          eventId: 'e',
        ),
      );
      final e = (await repo.getInventoryEntry('p1', 'i'))!;
      await repo.saveInventoryEntry(e.copyWith(quantity: 3, lastUsedAt: t0));
      final again = (await repo.getInventoryEntry('p1', 'i'))!;
      expect(again.quantity, 3);
      expect(again.lastUsedAt, t0);
      expect(again.origin, 'rule:x');
      expect((await repo.listInventory('p1')).length, 1);
      expect(await repo.listInventory('p2'), isEmpty);
    });

    test('achievements, activity progress and xp ledger', () async {
      await repo.saveAchievement(
        AchievementRecord(
          profileId: 'p1',
          achievementId: 'a',
          progress: 2,
          threshold: 5,
        ),
      );
      await repo.saveAchievement(
        AchievementRecord(
          profileId: 'p1',
          achievementId: 'a',
          progress: 5,
          threshold: 5,
          unlockedAt: t0,
        ),
      );
      final a = (await repo.getAchievement('p1', 'a'))!;
      expect(a.state, AchievementState.unlocked);
      expect((await repo.listAchievements('p1')).length, 1);

      await repo.saveActivityProgress(
        ActivityProgress(
          profileId: 'p1',
          activityId: 'x',
          attempts: 2,
          bestScore: 80,
          lastScore: 60,
          firstSeenAt: t0,
          lastSeenAt: t0,
        ),
      );
      expect((await repo.getActivityProgress('p1', 'x'))!.bestScore, 80);
      expect((await repo.listActivityProgress('p1')).single.activityId, 'x');
      expect(await repo.listActivityProgress('p2'), isEmpty);

      for (var i = 1; i <= 3; i++) {
        await repo.addXpTransaction(
          XpTransaction(
            id: 't$i',
            profileId: 'p1',
            amount: i,
            source: 's',
            balanceAfter: i,
            createdAt: t0,
            eventId: 'e',
          ),
        );
      }
      expect((await repo.listXpTransactions('p1')).map((t) => t.id), [
        't3',
        't2',
        't1',
      ]);
      expect((await repo.listXpTransactions('p1', limit: 1)).length, 1);
    });

    test('event records round trip and reject duplicates', () async {
      final rec = EventRecord(
        sourceApp: 'app_a',
        eventId: 'e1',
        profileId: 'p1',
        eventType: 'x',
        payloadHash: 'h',
        occurredAt: t0,
        processedAt: t0,
        result: const EventResult(
          eventId: 'e1',
          profileId: 'p1',
          activityScore: 50,
          xpAwarded: 10,
          totalXp: 10,
          previousLevel: 1,
          level: 1,
          xpBreakdown: {'r': 10},
          grants: [
            GrantOutcome(
              key: 'k',
              type: 'item',
              itemId: 'i',
              quantity: 1,
              newItem: true,
            ),
          ],
          unlockedAchievements: ['a'],
        ),
      );
      await repo.addEventRecord(rec);
      final got = (await repo.getEventRecord('app_a', 'e1'))!;
      expect(got.payloadHash, 'h');
      expect(got.result.toJson(), rec.result.toJson());
      expect(await repo.getEventRecord('app_b', 'e1'), isNull);
      await expectLater(repo.addEventRecord(rec), throwsA(anything));
      expect((await repo.listEventRecords('p1')).length, 1);
    });

    test('documents', () async {
      await repo.putDocument('p1', 'room', 'r1', {
        'a': [1, 2],
        'b': 'x',
      });
      await repo.putDocument('p1', 'room', 'r2', {'a': []});
      await repo.putDocument('p1', 'character', 'c1', {'z': 1});
      expect(await repo.getDocument('p1', 'room', 'r1'), {
        'a': [1, 2],
        'b': 'x',
      });
      expect((await repo.listDocuments('p1', 'room')).keys.toSet(), {
        'r1',
        'r2',
      });
      await repo.deleteDocument('p1', 'room', 'r1');
      expect(await repo.getDocument('p1', 'room', 'r1'), isNull);
      expect(await repo.getDocument('p2', 'room', 'r2'), isNull);
    });

    test('transaction commits on success', () async {
      await repo.transaction(() async {
        await repo.saveProfile(profile('p1'));
        await repo.setCounter('p1', 'k', 1);
      });
      expect(await repo.getProfile('p1'), isNotNull);
    });

    test('transaction rolls back every table on failure', () async {
      await expectLater(
        repo.transaction(() async {
          await repo.saveProfile(profile('p1'));
          await repo.setCounter('p1', 'k', 1);
          await repo.tryAddGrant(
            GrantRecord(profileId: 'p1', key: 'g', kind: 'rule', createdAt: t0),
          );
          await repo.putDocument('p1', 'room', 'r', {'a': 1});
          await repo.saveInventoryEntry(
            InventoryEntry(
              profileId: 'p1',
              itemId: 'i',
              quantity: 1,
              acquiredAt: t0,
              origin: 'o',
            ),
          );
          throw StateError('boom');
        }),
        throwsA(isA<StateError>()),
      );
      expect(await repo.getProfile('p1'), isNull);
      expect(await repo.getCounters('p1'), isEmpty);
      expect(await repo.listGrants('p1'), isEmpty);
      expect(await repo.getDocument('p1', 'room', 'r'), isNull);
      expect(await repo.listInventory('p1'), isEmpty);
      // The grant key is free again after the rollback.
      expect(
        await repo.tryAddGrant(
          GrantRecord(profileId: 'p1', key: 'g', kind: 'rule', createdAt: t0),
        ),
        isTrue,
      );
    });

    test('concurrent transactions are serialized (no lost updates)', () async {
      await Future.wait([
        for (var i = 0; i < 20; i++)
          repo.transaction(() async {
            final c = (await repo.getCounters('q'))['n'] ?? 0;
            await Future<void>.delayed(Duration.zero);
            await repo.setCounter('q', 'n', c + 1);
          }),
      ]);
      expect((await repo.getCounters('q'))['n'], 20);
    });

    test('a rollback never undoes another transaction', () async {
      final failing = repo
          .transaction(() async {
            await Future<void>.delayed(const Duration(milliseconds: 10));
            await repo.setCounter('p', 'a', 1);
            throw StateError('rollback');
          })
          .then((_) {}, onError: (_) {});
      final ok = repo.transaction(() => repo.setCounter('p', 'b', 1));
      await Future.wait([failing, ok]);
      expect(await repo.getCounters('p'), {'b': 1});
    });

    test('nested transaction calls join the outer one', () async {
      await expectLater(
        repo.transaction(() async {
          await repo.transaction(() async => repo.saveProfile(profile('p1')));
          throw StateError('outer fails');
        }),
        throwsA(isA<StateError>()),
      );
      expect(await repo.getProfile('p1'), isNull);
    });
  });
}
