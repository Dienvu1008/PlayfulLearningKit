import 'dart:io';
import 'dart:math' as math;

import 'package:playful_kit/playful_kit.dart';
import 'package:test/test.dart';

/// Responsible-design invariants, checked against the real demo rules.
/// These are regression tests for the Phase 09 scoring audit
/// (docs/SCORING.md). They say nothing about learning effectiveness.
const _pack = '../../content/demo_pack';
final _now = DateTime.utc(2026, 3, 10, 12);

Future<PlayfulLearningKit> _kit() async {
  final kit = await PlayfulLearningKit.initialize(
    configuration: PlayfulConfiguration.fromJsonText(
      appId: 'learning_demo',
      repository: InMemoryRepository(),
      gamificationJson: File('$_pack/gamification.json').readAsStringSync(),
      catalogJson: File('$_pack/catalog.json').readAsStringSync(),
      clock: () => _now,
    ),
  );
  await kit.profiles.ensure('kid', displayName: 'Mai');
  return kit;
}

var _n = 0;
Future<EventResult> _send(
  PlayfulLearningKit kit, {
  String activity = 'spelling',
  bool? completed = true,
  double? accuracy,
  int? attempts,
  String? difficulty,
  DateTime? at,
  String? localDate,
  Map<String, Object?> extra = const {},
}) => kit.events.report(
  eventId: 'e${_n++}',
  eventType: 'exercise_completed',
  profileId: 'kid',
  activityId: activity,
  occurredAt: at ?? _now,
  completed: completed,
  accuracy: accuracy,
  attempts: attempts,
  difficulty: difficulty,
  extra: {...extra, 'local_date': ?localDate},
);

int _scoringXp(EventResult r) => r.xpBreakdown.values.fold(0, (s, v) => s + v);

void main() {
  test('activity score never increases with the number of attempts', () async {
    final config = GamificationConfig.fromJson(
      (await _kit()).configuration.gamification.toJson(),
    );
    final engine = ScoringEngine(config.scoring);
    for (final completed in [true, false]) {
      for (final acc in [0.0, 0.3, 0.6, 1.0]) {
        for (final diff in ['easy', 'medium', 'hard']) {
          int score(int attempts) => engine
              .score(
                PlayfulEvent(
                  eventId: 'x',
                  eventType: 'exercise_completed',
                  sourceApp: 'a_app',
                  profileId: 'kid',
                  activityId: 'a',
                  occurredAt: _now,
                  attributes: {
                    'completed': completed,
                    'accuracy': acc,
                    'difficulty': diff,
                    'attempts': attempts,
                  },
                ),
              )
              .value;
          final first = score(1);
          for (final a in [2, 3, 10]) {
            expect(
              score(a),
              first,
              reason: 'completed=$completed acc=$acc $diff attempts=$a',
            );
          }
        }
      }
    }
  });

  test('wrong answers still earn participation XP', () async {
    final kit = await _kit();
    final r = await _send(kit, completed: false, accuracy: 0.0);
    expect(r.xpBreakdown['participation'], 10);
    expect(r.totalXp, greaterThan(0));
  });

  test(
    'a higher accuracy never earns less scoring XP for the same activity',
    () async {
      for (final diff in ['easy', 'medium', 'hard']) {
        var previous = -1;
        for (final acc in [0.0, 0.25, 0.5, 0.75, 1.0]) {
          final kit = await _kit();
          final xp = _scoringXp(
            await _send(kit, accuracy: acc, difficulty: diff),
          );
          expect(xp, greaterThanOrEqualTo(previous), reason: '$diff $acc');
          previous = xp;
        }
      }
    },
  );

  test('repeating an activity cannot farm participation XP', () async {
    final kit = await _kit();
    var participation = 0;
    for (var i = 0; i < 12; i++) {
      final r = await _send(kit, completed: false, accuracy: 0.0);
      participation += r.xpBreakdown['participation'] ?? 0;
    }
    expect(
      participation,
      30,
      reason: 'capped at 3 awards per activity per day',
    );
    // Another activity on the same day, or the same one the next day, earns again.
    expect(
      (await _send(
        kit,
        activity: 'reading',
        completed: false,
      )).xpBreakdown['participation'],
      10,
    );
    final tomorrow = await _send(
      kit,
      completed: false,
      at: _now.add(const Duration(hours: 24)),
    );
    expect(tomorrow.xpBreakdown['participation'], 10);
  });

  test(
    'persistence is rewarded once a day, and never beats a first-try success',
    () async {
      final kit = await _kit();
      final firstTry = _scoringXp(
        await _send(kit, activity: 'a1', accuracy: 1.0, attempts: 1),
      );
      final kit2 = await _kit();
      final retry = await _send(
        kit2,
        activity: 'a1',
        accuracy: 1.0,
        attempts: 2,
      );
      expect(retry.xpBreakdown['persistence'], 3);
      expect(
        _scoringXp(retry) - firstTry,
        3,
        reason: 'only the small persistence bonus differs',
      );
      final again = await _send(
        kit2,
        activity: 'a1',
        accuracy: 1.0,
        attempts: 3,
      );
      expect(again.xpBreakdown.containsKey('persistence'), isFalse);
    },
  );

  test('a replayed event does not consume a daily slot', () async {
    final kit = await _kit();
    final e = PlayfulEvent(
      eventId: 'fixed',
      eventType: 'exercise_completed',
      sourceApp: 'learning_demo',
      profileId: 'kid',
      activityId: 'spelling',
      occurredAt: _now,
      attributes: {'completed': false},
    );
    await kit.events.submit(e);
    for (var i = 0; i < 5; i++) {
      expect((await kit.events.submit(e)).replayed, isTrue);
    }
    expect(
      (await _send(kit, completed: false)).xpBreakdown['participation'],
      10,
    );
    expect(
      (await _send(kit, completed: false)).xpBreakdown['participation'],
      10,
    );
    expect(
      (await _send(
        kit,
        completed: false,
      )).xpBreakdown.containsKey('participation'),
      isFalse,
    );
  });

  test('speed attributes change nothing', () async {
    final a = await _send(
      await _kit(),
      accuracy: 0.8,
      extra: {'duration_ms': 1000},
    );
    final b = await _send(
      await _kit(),
      accuracy: 0.8,
      extra: {'duration_ms': 900000},
    );
    expect([b.activityScore, b.totalXp], [a.activityScore, a.totalXp]);
  });

  test('XP never decreases over any sequence of events', () async {
    final rng = math.Random(42);
    final kit = await _kit();
    var last = 0;
    for (var i = 0; i < 150; i++) {
      final r = await _send(
        kit,
        activity: 'a${rng.nextInt(4)}',
        completed: rng.nextBool(),
        accuracy: rng.nextInt(5) / 4,
        attempts: rng.nextInt(4) + 1,
        difficulty: ['easy', 'medium', 'hard'][rng.nextInt(3)],
        at: _now.subtract(Duration(hours: rng.nextInt(20))),
      );
      expect(r.xpAwarded, greaterThanOrEqualTo(0));
      expect(r.totalXp, greaterThanOrEqualTo(last));
      last = r.totalXp;
    }
    final ledger = await kit.progress.ledger('kid', limit: 10000);
    expect(ledger.every((t) => t.amount >= 0), isTrue);
    expect(ledger.fold<int>(0, (s, t) => s + t.amount), last);
    final grants = await kit.configuration.repository.listGrants('kid');
    expect(
      grants.map((g) => g.key).toSet().length,
      grants.length,
      reason: 'no grant twice',
    );
  });

  group('active days', () {
    test(
      'local_date decides the day, so a morning in UTC+7 is not "yesterday"',
      () async {
        final kit = await _kit();
        // 2026-03-09 23:30 UTC is 06:30 on 2026-03-10 in Vietnam.
        await _send(
          kit,
          at: DateTime.utc(2026, 3, 9, 23, 30),
          localDate: '2026-03-10',
        );
        await _send(
          kit,
          at: DateTime.utc(2026, 3, 10, 9),
          localDate: '2026-03-10',
        );
        final counters = await kit.configuration.repository.getCounters('kid');
        expect(counters[Metrics.daysActive], 1);
      },
    );

    test('without local_date the UTC date is used', () async {
      final kit = await _kit();
      await _send(kit, at: DateTime.utc(2026, 3, 9, 23, 30));
      await _send(kit, at: DateTime.utc(2026, 3, 10, 9));
      expect(
        (await kit.configuration.repository.getCounters(
          'kid',
        ))[Metrics.daysActive],
        2,
      );
    });

    test('missing a day never lowers the count', () async {
      final kit = await _kit();
      await _send(kit, at: DateTime.utc(2026, 3, 1));
      await _send(kit, at: DateTime.utc(2026, 3, 2));
      await _send(kit, at: DateTime.utc(2026, 3, 9));
      expect(
        (await kit.configuration.repository.getCounters(
          'kid',
        ))[Metrics.daysActive],
        3,
      );
      final regular = (await kit.achievements.list('kid'))
          .firstWhere((a) => a.definition.id == 'regular');
      expect(
        regular.state,
        AchievementState.unlocked,
        reason: '3 days, not 3 consecutive days',
      );
    });

    test('an impossible or far-off local_date is rejected', () async {
      final kit = await _kit();
      await expectLater(
        _send(kit, localDate: '2026-02-30'),
        throwsA(isA<InvalidEventException>()),
      );
      await expectLater(
        _send(kit, localDate: '2026-03-20'),
        throwsA(isA<InvalidEventException>()),
      );
      await expectLater(
        _send(kit, localDate: '10/03/2026'),
        throwsA(isA<InvalidEventException>()),
      );
    });
  });

  test(
    'achievements unlock exactly once and their rewards are not repeated',
    () async {
      final kit = await _kit();
      final first = await _send(kit, accuracy: 1.0);
      expect(first.unlockedAchievements, contains('first_steps'));
      for (var i = 0; i < 5; i++) {
        final r = await _send(kit, activity: 'x$i', accuracy: 1.0);
        expect(r.unlockedAchievements, isNot(contains('first_steps')));
        expect(r.grants.where((g) => g.key == 'ach:first_steps'), isEmpty);
      }
    },
  );

  test('config rejects a zero daily cap', () {
    expect(
      () => GamificationConfig.fromJson({
        'schema_version': 1,
        'xp_rules': [
          {'id': 'p', 'xp': 1, 'max_per_activity_per_day': 0},
        ],
      }),
      throwsA(isA<ConfigException>()),
    );
  });
}
