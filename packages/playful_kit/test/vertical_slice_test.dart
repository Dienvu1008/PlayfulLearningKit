import 'dart:io';

import 'package:playful_kit/playful_kit.dart';
import 'package:test/test.dart';

const _pack = '../../content/demo_pack';

String _read(String name) => File('$_pack/$name').readAsStringSync();

PlayfulConfiguration _config(String appId, PlayfulRepository repo) =>
    PlayfulConfiguration.fromJsonText(
      appId: appId,
      repository: repo,
      gamificationJson: _read('gamification.json'),
      catalogJson: _read('catalog.json'),
      clock: () => DateTime.utc(2026, 3, 1),
    );

void main() {
  late Directory dir;
  late String dbPath;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('plk_kit_');
    dbPath = '${dir.path}${Platform.pathSeparator}kit.db';
  });
  tearDown(() {
    try {
      dir.deleteSync(recursive: true);
    } on FileSystemException {
      // temp dir only
    }
  });

  test('demo pack parses and is internally consistent', () {
    final c = _config('demo_app', InMemoryRepository());
    expect(c.catalog.validate(), isEmpty);
    expect(c.gamification.validate(c.catalog), isEmpty);
  });

  test('vertical slice: event -> XP -> sticker -> inventory -> collection -> restart', () async {
    var kit = await PlayfulLearningKit.initialize(
      configuration: _config('learning_demo', SqliteRepository.open(dbPath)),
    );
    await kit.profiles.ensure('kid_1', displayName: 'Mai');

    final seen = <EventResult>[];
    final sub = kit.results.listen(seen.add);

    final result = await kit.events.report(
      eventId: 'evt_001',
      eventType: 'exercise_completed',
      profileId: 'kid_1',
      activityId: 'spelling_1',
      completed: true,
      accuracy: 0.85,
      difficulty: 'medium',
    );
    await Future<void>.delayed(Duration.zero);
    expect(seen.map((e) => e.eventId), ['evt_001']);
    expect(result.activityScore, 79); // 40 + 34 + 5
    expect(result.xpBreakdown, {'participation': 10, 'completion': 20});
    expect(result.newItems, containsAll(['sticker_star', 'sticker_rocket']));
    expect(result.unlockedAchievements, ['first_steps']);

    var progress = (await kit.progress.of('kid_1'))!;
    expect(progress.xp, 10 + 20 + 20);
    expect(progress.level.level, 2);

    final inv = await kit.inventory.list('kid_1');
    expect(inv.map((i) => i.definition.id), ['sticker_star', 'sticker_rocket']);
    expect(inv.first.entry.origin, 'rule:first_completion');

    final space = (await kit.collections.list('kid_1')).single;
    expect(
      [space.ownedCount, space.totalCount, space.isComplete],
      [2, 6, false],
    );

    await sub.cancel();
    await kit.close();

    // Restart: everything is still there and a replay changes nothing.
    kit = await PlayfulLearningKit.initialize(
      configuration: _config('learning_demo', SqliteRepository.open(dbPath)),
    );
    progress = (await kit.progress.of('kid_1'))!;
    expect(progress.xp, 50);
    expect((await kit.inventory.list('kid_1')).length, 2);
    final replay = await kit.events.report(
      eventId: 'evt_001',
      eventType: 'exercise_completed',
      profileId: 'kid_1',
      activityId: 'spelling_1',
      completed: true,
      accuracy: 0.85,
      difficulty: 'medium',
    );
    // Same logical event but occurredAt differs from the first call (it used the
    // injected clock, which is the same instant), so this is a pure replay.
    expect(replay.replayed, isTrue);
    expect((await kit.progress.of('kid_1'))!.xp, 50);
    final ach = await kit.achievements.list('kid_1');
    expect(
      ach.firstWhere((a) => a.definition.id == 'first_steps').state,
      AchievementState.unlocked,
    );
    await kit.close();
  });

  test('completing the collection grants the badge and bonus XP', () async {
    final kit = await PlayfulLearningKit.initialize(
      configuration: _config('learning_demo', SqliteRepository.inMemory()),
    );
    await kit.profiles.ensure('kid_1', displayName: 'Mai');
    Future<EventResult> send(String id, String type, Map<String, Object?> a) =>
        kit.events.report(
          eventId: id,
          eventType: type,
          profileId: 'kid_1',
          activityId: 'act_$id',
          completed: a['completed'] as bool?,
          accuracy: a['accuracy'] as double?,
          difficulty: a['difficulty'] as String?,
        );
    await send('1', 'exercise_completed', {
      'completed': true,
      'accuracy': 0.95,
    });
    await send('2', 'exercise_completed', {
      'completed': true,
      'difficulty': 'hard',
    });
    await send('3', 'lesson_completed', {'completed': true});
    final last = await send('4', 'reading_activity_completed', {
      'completed': true,
    });
    expect(last.completedCollections, ['space']);
    expect(
      last.newItems,
      containsAll(['sticker_alien', 'badge_space_explorer']),
    );
    final space = (await kit.collections.list('kid_1')).single;
    expect(space.isComplete, isTrue);
    expect(space.completedAt, isNotNull);
    final again = await send('5', 'exercise_completed', {
      'completed': true,
      'accuracy': 0.95,
    });
    expect(again.completedCollections, isEmpty);
    expect((await kit.inventory.list('kid_1')).length, 7);
    await kit.close();
  });

  test('two apps share one profile; source is preserved', () async {
    final repo = SqliteRepository.inMemory();
    final a = await PlayfulLearningKit.initialize(
      configuration: _config('learning_demo', repo),
    );
    await a.profiles.ensure('kid_1', displayName: 'Mai');
    final b = await PlayfulLearningKit.initialize(
      configuration: _config('math_demo', repo),
    );
    await a.events.report(
      eventId: 'x1',
      eventType: 'exercise_completed',
      profileId: 'kid_1',
      activityId: 'a1',
      completed: true,
    );
    final r = await b.events.report(
      eventId: 'x1',
      eventType: 'exercise_completed',
      profileId: 'kid_1',
      activityId: 'm1',
      completed: true,
    );
    expect(
      r.replayed,
      isFalse,
      reason: 'same event id from another app is a different event',
    );
    final history = await a.events.history('kid_1');
    expect(history.map((e) => e.sourceApp).toSet(), {
      'learning_demo',
      'math_demo',
    });
    final many = (await a.achievements.list('kid_1'))
        .firstWhere((x) => x.definition.id == 'many_worlds');
    expect(many.state, AchievementState.unlocked);
  });

  test('bad inputs surface typed errors', () async {
    final kit = await PlayfulLearningKit.initialize(
      configuration: _config('learning_demo', InMemoryRepository()),
    );
    await expectLater(
      kit.events.report(
        eventId: 'e',
        eventType: 'exercise_completed',
        profileId: 'nobody',
        activityId: 'a',
      ),
      throwsA(isA<UnknownProfileException>()),
    );
    await expectLater(
      PlayfulLearningKit.initialize(
        configuration: _config('Bad App!', InMemoryRepository()),
      ),
      throwsA(isA<ArgumentError>()),
    );
  });
}
