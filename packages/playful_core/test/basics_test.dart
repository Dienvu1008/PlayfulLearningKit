import 'package:playful_core/playful_core.dart';
import 'package:test/test.dart';

import 'fixtures.dart';

void main() {
  group('event validation', () {
    const v = EventValidator();
    final now = DateTime.utc(2026, 6, 1);

    test('accepts a well formed event', () {
      expect(v.validate(event('e1'), now: now), isEmpty);
    });

    test('reports every problem', () {
      final bad = PlayfulEvent(
        eventId: 'bad id!',
        eventType: 'Exercise',
        sourceApp: 'a',
        profileId: '',
        activityId: 'x',
        occurredAt: DateTime.utc(2030),
        schemaVersion: 9,
        attributes: {'accuracy': 2, 'attempts': 0, 'completed': 'yes'},
      );
      final fields = v.validate(bad, now: now).map((e) => e.field).toSet();
      expect(
        fields,
        containsAll([
          'schema_version',
          'event_type',
          'source_app',
          'event_id',
          'profile_id',
          'occurred_at',
          'attributes.accuracy',
          'attributes.attempts',
          'attributes.completed',
        ]),
      );
    });

    test('JSON round trip keeps the payload hash', () {
      final e = event('e1');
      final back = PlayfulEvent.fromJson(e.toJson());
      expect(back.payloadHash, e.payloadHash);
      expect(
        event('e1', attributes: {'a': 1, 'b': 2}).payloadHash,
        event('e1', attributes: {'b': 2, 'a': 1}).payloadHash,
      );
    });

    test('fromJson reports a bad timestamp with its path', () {
      final j = event('e1').toJson()..['occurred_at'] = 'yesterday';
      expect(
        () => PlayfulEvent.fromJson(j),
        throwsA(
          isA<ConfigException>().having(
            (e) => e.path,
            'path',
            'event.occurred_at',
          ),
        ),
      );
    });
  });

  group('scoring', () {
    const engine = ScoringEngine(ScoringConfig());

    test('default score ignores attempts (no effort part)', () {
      final s = engine.score(
        event(
          'e',
          attributes: {
            'completed': true,
            'accuracy': 0.5,
            'difficulty': 'hard',
            'attempts': 3,
          },
        ),
      );
      expect(s.parts, {'completion': 40, 'accuracy': 20, 'difficulty': 10});
      expect(s.value, 70);
    });

    test('an explicitly configured effort bonus still works', () {
      final s = const ScoringEngine(ScoringConfig(effortPoints: 10)).score(
        event(
          'e',
          attributes: {
            'completed': true,
            'accuracy': 0.5,
            'difficulty': 'hard',
            'attempts': 3,
          },
        ),
      );
      expect(s.parts, {
        'completion': 40,
        'accuracy': 20,
        'difficulty': 10,
        'effort': 10,
      });
      expect(s.value, 80);
    });

    test('incomplete activity still earns accuracy points', () {
      final s = engine.score(
        event('e', attributes: {'completed': false, 'accuracy': 1.0}),
      );
      expect(s.value, 40);
    });

    test('speed attributes are ignored', () {
      final a = engine.score(
        event('e', attributes: {'completed': true, 'duration_ms': 100}),
      );
      final b = engine.score(
        event('e', attributes: {'completed': true, 'duration_ms': 999999}),
      );
      expect(a.value, b.value);
    });

    test('negative points are rejected in config', () {
      expect(
        () => ScoringConfig.fromJson(JsonReader({'completion_points': -1})),
        throwsA(isA<ConfigException>()),
      );
    });
  });

  group('levels', () {
    test('threshold curve', () {
      final c = ThresholdLevelCurve([0, 50, 150]);
      expect(c.levelForXp(0), 1);
      expect(c.levelForXp(49), 1);
      expect(c.levelForXp(50), 2);
      expect(c.levelForXp(10000), 3);
      final p = c.progress(100);
      expect(p.level, 2);
      expect(p.xpIntoLevel, 50);
      expect(p.xpToNext, 50);
      expect(p.fraction, 0.5);
      expect(c.progress(150).isMax, isTrue);
    });

    test('polynomial curve is monotonic and honors max level', () {
      final c = PolynomialLevelCurve(base: 100, exponent: 1.5, maxLevel: 10);
      var prev = -1;
      for (var l = 1; l <= 10; l++) {
        expect(c.xpForLevel(l), greaterThan(prev));
        prev = c.xpForLevel(l);
      }
      expect(c.levelForXp(1 << 30), 10);
    });

    test('invalid thresholds are rejected', () {
      expect(
        () => ThresholdLevelCurve([5, 10]),
        throwsA(isA<ConfigException>()),
      );
      expect(
        () => ThresholdLevelCurve([0, 10, 10]),
        throwsA(isA<ConfigException>()),
      );
    });

    test('curve JSON round trip', () {
      final c = LevelCurve.fromJson(
        JsonReader(PolynomialLevelCurve(maxLevel: 5).toJson()),
      );
      expect(c.maxLevel, 5);
    });
  });

  group('conditions', () {
    test('operators', () {
      final ctx = {'a': 5, 'b': 'x', 'c': true};
      expect(const Condition('a', 'gte', 5).test(ctx), isTrue);
      expect(const Condition('a', 'lt', 5).test(ctx), isFalse);
      expect(const Condition('b', 'in', ['x', 'y']).test(ctx), isTrue);
      expect(const Condition('missing', 'eq', 1).test(ctx), isFalse);
      expect(const Condition('missing', 'neq', 1).test(ctx), isTrue);
      expect(const Condition('missing', 'exists').test(ctx), isFalse);
      expect(const Condition('c', 'eq', true).test(ctx), isTrue);
      expect(const Condition('b', 'gt', 1).test(ctx), isFalse);
    });
  });

  group('config', () {
    test('sample parses and validates against catalog', () {
      final cfg = GamificationConfig.fromJson(sampleConfigJson());
      expect(
        cfg.validate(ContentCatalog.fromJson(sampleCatalogJson())),
        isEmpty,
      );
    });

    test('negative XP in a reward is rejected', () {
      final j = sampleConfigJson();
      (j['reward_rules']! as List)[1] = {
        'id': 'x',
        'grants': [
          {'type': 'xp', 'amount': -5},
        ],
      };
      expect(
        () => GamificationConfig.fromJson(j),
        throwsA(isA<ConfigException>()),
      );
    });

    test('unknown item reference is reported', () {
      final cfg = GamificationConfig.fromJson(sampleConfigJson());
      expect(cfg.validate(ContentCatalog.empty()), isNotEmpty);
    });

    test('config JSON round trip preserves rules', () {
      final cfg = GamificationConfig.fromJson(sampleConfigJson());
      final again = GamificationConfig.fromJson(cfg.toJson());
      expect(again.toJson(), cfg.toJson());
    });

    test('catalog reports duplicates and dangling references', () {
      final cat = ContentCatalog(
        items: const [
          ItemDefinition(
            id: 'a',
            name: 'A',
            category: 'c',
            thumbnailAssetId: 'nope',
          ),
          ItemDefinition(id: 'a', name: 'A2', category: 'c'),
        ],
        collections: const [
          CollectionDefinition(id: 'c', name: 'C', itemIds: ['zzz']),
        ],
      );
      final problems = cat.validate().join('\n');
      expect(problems, contains('duplicate item id "a"'));
      expect(problems, contains('missing asset "nope"'));
      expect(problems, contains('missing item "zzz"'));
    });

    test('catalog JSON round trip', () {
      final cat = ContentCatalog.fromJson(sampleCatalogJson());
      expect(ContentCatalog.fromJson(cat.toJson()).toJson(), cat.toJson());
    });
  });
}
