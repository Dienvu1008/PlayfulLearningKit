import 'package:playful_core/playful_core.dart';
import 'package:test/test.dart';

import 'fixtures.dart';

void main() {
  late EventProcessor proc;
  late InMemoryRepository repo;

  setUp(() async {
    (proc, repo) = await makeProcessor();
  });

  test('grants XP from rules, deterministically', () async {
    final r = await proc.process(
      event(
        'e1',
        attributes: {
          'completed': true,
          'accuracy': 0.8,
          'difficulty': 'medium',
        },
      ),
    );
    // score = 40 + 32 + 5 = 77; participation 10; completion 5 + floor(77*0.2)=15 -> 20
    expect(r.activityScore, 77);
    expect(r.xpBreakdown, {'participation': 10, 'completion': 20});
    // grants: reward rule item, achievements (first_steps +20 xp, rocket)
    expect(r.xpAwarded, greaterThanOrEqualTo(30));
    final profile = (await repo.getProfile('p1'))!;
    expect(profile.xp, r.totalXp);
  });

  test(
    'same event twice does not duplicate XP, items or achievements',
    () async {
      final first = await proc.process(event('e1'));
      final xpAfterFirst = (await repo.getProfile('p1'))!.xp;
      final inv = (await repo.listInventory('p1')).length;
      final second = await proc.process(event('e1'));
      expect(second.replayed, isTrue);
      expect(second.totalXp, first.totalXp);
      expect((await repo.getProfile('p1'))!.xp, xpAfterFirst);
      expect((await repo.listInventory('p1')).length, inv);
      expect(
        (await repo.listXpTransactions('p1'))
            .fold<int>(0, (s, t) => s + t.amount),
        xpAfterFirst,
      );
    },
  );

  test('reusing an id with different content is a conflict', () async {
    await proc.process(event('e1'));
    await expectLater(
      proc.process(event('e1', attributes: {'completed': false})),
      throwsA(isA<EventConflictException>()),
    );
  });

  test('same event id from different apps are independent', () async {
    await proc.process(event('e1', app: 'app_a'));
    final r = await proc.process(event('e1', app: 'app_b', activity: 'other'));
    expect(r.replayed, isFalse);
  });

  test('invalid event is rejected and nothing is stored', () async {
    await expectLater(
      proc.process(event('e1', attributes: {'accuracy': 5})),
      throwsA(isA<InvalidEventException>()),
    );
    expect(await repo.getEventRecord('app_a', 'e1'), isNull);
    expect((await repo.getProfile('p1'))!.xp, 0);
  });

  test('unknown profile is rejected', () async {
    await expectLater(
      proc.process(event('e1', profile: 'ghost')),
      throwsA(isA<UnknownProfileException>()),
    );
  });

  test('vertical slice: sticker, achievement, collection reward', () async {
    final r = await proc.process(event('e1'));
    final owned = (await repo.listInventory('p1')).map((e) => e.itemId).toSet();
    // reward rule gives star; achievement first_steps gives rocket;
    // collection "space" (star + rocket) completes and gives moon.
    expect(owned, {'sticker_star', 'sticker_rocket', 'sticker_moon'});
    expect(r.unlockedAchievements, containsAll(['first_steps', 'sticker_fan']));
    expect(r.completedCollections, ['space']);
    expect(
      r.newItems,
      containsAll(['sticker_star', 'sticker_rocket', 'sticker_moon']),
    );
    // 10+20 (scoring) + 20 (first_steps) + 25 (collection) = 75 -> level 2 (>=50)
    expect(r.totalXp, 75);
    expect(r.level, 2);
    expect(r.leveledUp, isTrue);
  });

  test('inventory grants are not duplicated by later events', () async {
    await proc.process(event('e1'));
    final r2 = await proc.process(event('e2', activity: 'act2'));
    final items = await repo.listInventory('p1');
    expect(items.length, 3);
    expect(r2.newItems, isEmpty);
    expect(r2.completedCollections, isEmpty);
    expect(r2.unlockedAchievements, isEmpty);
  });

  test('repeatable reward rule fires once per event', () async {
    final hi = {'completed': true, 'accuracy': 0.95};
    final a = await proc.process(event('e1', attributes: hi));
    final b = await proc.process(event('e2', attributes: hi));
    int greatWork(EventResult r) => r.grants
        .where((g) => g.key.startsWith('rule:great_work'))
        .fold(0, (s, g) => s + g.xp);
    expect(greatWork(a), 3);
    expect(greatWork(b), 3);
  });

  test(
    'improvement is rewarded, repeating a worse score still earns XP',
    () async {
      await proc.process(
        event('e1', attributes: {'completed': true, 'accuracy': 0.5}),
      );
      final better = await proc.process(
        event('e2', attributes: {'completed': true, 'accuracy': 1.0}),
      );
      expect(better.xpBreakdown.containsKey('improvement'), isTrue);
      final worse = await proc.process(
        event('e3', attributes: {'completed': true, 'accuracy': 0.2}),
      );
      expect(worse.xpBreakdown.containsKey('improvement'), isFalse);
      expect(worse.xpBreakdown['participation'], 10);
    },
  );

  test('incomplete, inaccurate attempt still earns participation XP', () async {
    final r = await proc.process(
      event('e1', attributes: {'completed': false, 'accuracy': 0.0}),
    );
    expect(r.xpBreakdown, {'participation': 10});
    expect(r.totalXp, 10);
  });

  test('exploration achievement counts distinct event types', () async {
    await proc.process(
      event('e1', type: 'lesson_completed', attributes: {'completed': false}),
    );
    final r = await proc.process(
      event('e2', type: 'goal_completed', attributes: {}),
    );
    expect(r.unlockedAchievements, contains('explorer'));
  });

  test('achievement progress is stored before unlock', () async {
    await proc.process(event('e1', attributes: {'completed': false}));
    expect(await repo.getAchievement('p1', 'first_steps'), isNull);
    final partial = (await repo.getAchievement('p1', 'explorer'))!;
    expect(partial.state, AchievementState.inProgress);
    expect(partial.progress, 1);
    final unlocked = await proc.process(
      event('e2', attributes: {'completed': true}),
    );
    expect(unlocked.unlockedAchievements, contains('first_steps'));
    final after = (await repo.getAchievement('p1', 'first_steps'))!;
    expect(after.state, AchievementState.unlocked);
    expect(after.unlockedAt, fixedNow);
  });

  test('days.active counts distinct UTC days and never decreases', () async {
    await proc.process(event('e1', at: DateTime.utc(2026, 1, 1)));
    await proc.process(event('e2', at: DateTime.utc(2026, 1, 1, 20)));
    await proc.process(event('e3', at: DateTime.utc(2026, 1, 5)));
    expect((await repo.getCounters('p1'))[Metrics.daysActive], 2);
  });

  test('a failure rolls back every change of the event', () async {
    final failing = _FailingOnRecord(repo);
    final p = EventProcessor(
      repository: failing,
      config: GamificationConfig.fromJson(sampleConfigJson()),
      catalog: ContentCatalog.fromJson(sampleCatalogJson()),
      clock: () => fixedNow,
    );
    await expectLater(p.process(event('e1')), throwsA(isA<StateError>()));
    expect((await repo.getProfile('p1'))!.xp, 0);
    expect(await repo.listInventory('p1'), isEmpty);
    expect(await repo.listXpTransactions('p1'), isEmpty);
    expect(await repo.listGrants('p1'), isEmpty);
    expect(await repo.getCounters('p1'), isEmpty);
    // The event can be resubmitted after the fault is gone.
    final ok = await proc.process(event('e1'));
    expect(ok.replayed, isFalse);
  });

  test('concurrent submissions of the same event grant once', () async {
    final results = await Future.wait([
      for (var i = 0; i < 5; i++) proc.process(event('e1')),
    ]);
    expect(results.where((r) => !r.replayed).length, 1);
    expect((await repo.getProfile('p1'))!.xp, results.first.totalXp);
  });

  test('stored result survives and equals the original', () async {
    final r = await proc.process(event('e1'));
    final stored = (await repo.getEventRecord('app_a', 'e1'))!.result;
    expect(stored.toJson(), r.toJson());
    expect(EventResult.fromJson(r.toJson()).toJson(), r.toJson());
  });

  test('incompatible config and catalog fail fast', () {
    expect(
      () => EventProcessor(
        repository: InMemoryRepository(),
        config: GamificationConfig.fromJson(sampleConfigJson()),
      ),
      throwsA(isA<ConfigurationProblem>()),
    );
  });

  test('stackable items increase quantity, others stay unique', () async {
    final cat = ContentCatalog(
      items: const [
        ItemDefinition(
          id: 'gem',
          name: 'Gem',
          category: 'token',
          stackable: true,
        ),
        ItemDefinition(id: 'card', name: 'Card', category: 'card'),
      ],
    );
    final cfg = GamificationConfig(
      rewardRules: const [
        RewardRule(
          id: 'g',
          once: false,
          grants: [RewardGrantSpec.item('gem'), RewardGrantSpec.item('card')],
        ),
      ],
    );
    final p = EventProcessor(
      repository: repo,
      config: cfg,
      catalog: cat,
      clock: () => fixedNow,
    );
    await p.process(event('e1'));
    await p.process(event('e2'));
    final inv = {
      for (final e in await repo.listInventory('p1')) e.itemId: e.quantity,
    };
    expect(inv, {'gem': 2, 'card': 1});
  });
}

/// Fails after all writes, just before the event record is stored.
class _FailingOnRecord extends InMemoryRepository {
  _FailingOnRecord(InMemoryRepository inner) : _inner = inner;
  final InMemoryRepository _inner;

  @override
  Future<T> transaction<T>(Future<T> Function() action) =>
      _inner.transaction(action);
  @override
  Future<Profile?> getProfile(String id) => _inner.getProfile(id);
  @override
  Future<void> saveProfile(Profile p) => _inner.saveProfile(p);
  @override
  Future<EventRecord?> getEventRecord(String a, String b) =>
      _inner.getEventRecord(a, b);
  @override
  Future<void> addEventRecord(EventRecord r) => throw StateError('disk full');
  @override
  Future<void> addXpTransaction(XpTransaction t) => _inner.addXpTransaction(t);
  @override
  Future<Map<String, int>> getCounters(String p) => _inner.getCounters(p);
  @override
  Future<void> setCounter(String p, String k, int v) =>
      _inner.setCounter(p, k, v);
  @override
  Future<ActivityProgress?> getActivityProgress(String p, String a) =>
      _inner.getActivityProgress(p, a);
  @override
  Future<void> saveActivityProgress(ActivityProgress p) =>
      _inner.saveActivityProgress(p);
  @override
  Future<AchievementRecord?> getAchievement(String p, String a) =>
      _inner.getAchievement(p, a);
  @override
  Future<void> saveAchievement(AchievementRecord r) =>
      _inner.saveAchievement(r);
  @override
  Future<bool> tryAddGrant(GrantRecord g) => _inner.tryAddGrant(g);
  @override
  Future<InventoryEntry?> getInventoryEntry(String p, String i) =>
      _inner.getInventoryEntry(p, i);
  @override
  Future<void> saveInventoryEntry(InventoryEntry e) =>
      _inner.saveInventoryEntry(e);
  @override
  Future<List<InventoryEntry>> listInventory(String p) =>
      _inner.listInventory(p);
}
