import 'dart:io';

import 'package:playful_kit/playful_kit.dart';
import 'package:test/test.dart';

PlayfulEvent _ev(String id, String type, String act, Map<String, Object?> a) =>
    PlayfulEvent(
      eventId: id,
      eventType: type,
      sourceApp: 'learning_demo',
      profileId: 'kid_1',
      activityId: act,
      occurredAt: DateTime.utc(2026, 3, 1, 10),
      attributes: a,
    );

void main() {
  test(
    'an XP milestone grants its reward once, at the crossing event',
    () async {
      final kit = await PlayfulLearningKit.initialize(
        configuration: PlayfulConfiguration.fromJsonText(
          appId: 'learning_demo',
          repository: SqliteRepository.inMemory(),
          gamificationJson: File('../../content/demo_pack/gamification.json')
              .readAsStringSync(),
          catalogJson: File('../../content/demo_pack/catalog.json')
              .readAsStringSync(),
          clock: () => DateTime.utc(2026, 3, 1),
        ),
      );
      await kit.profiles.ensure('kid_1', displayName: 'Mai');
      final hard = {'completed': true, 'accuracy': 1.0, 'difficulty': 'hard'};
      await kit.events.submit(_ev('e1', 'exercise_completed', 'a1', hard));
      await kit.events.submit(
        _ev('e2', 'lesson_completed', 'l1', {'completed': true}),
      );
      await kit.events.submit(
        _ev('e3', 'reading_activity_completed', 'r1', {'completed': true}),
      );
      final before = (await kit.progress.of('kid_1'))!.xp;
      expect(before, lessThan(200));

      final cross = await kit.events.submit(
        _ev('e4', 'exercise_completed', 'a9', {
          'completed': true,
          'accuracy': 0.9,
          'difficulty': 'medium',
        }),
      );
      expect(cross.totalXp, greaterThanOrEqualTo(200));
      expect(cross.unlockedAchievements, contains('xp_200'));
      expect(cross.newItems, ['glasses_round']);

      final next = await kit.events.submit(
        _ev('e5', 'exercise_completed', 'a10', hard),
      );
      expect(next.unlockedAchievements, isNot(contains('xp_200')));
      expect(next.grants.where((g) => g.key == 'ach:xp_200'), isEmpty);
      final glasses = (await kit.inventory.list('kid_1'))
          .where((i) => i.definition.id == 'glasses_round');
      expect(glasses.length, 1);
      await kit.close();
    },
  );
}
