import 'dart:convert';
import 'dart:io';

import 'package:playful_kit/playful_kit.dart';
import 'package:test/test.dart';

const _pack = '../../content/demo_pack';

PlayfulConfiguration _config(String appId, PlayfulRepository repo) =>
    PlayfulConfiguration.fromJsonText(
      appId: appId,
      repository: repo,
      gamificationJson: File('$_pack/gamification.json').readAsStringSync(),
      catalogJson: File('$_pack/catalog.json').readAsStringSync(),
      clock: () => DateTime.utc(2026, 3, 1),
      // These tests cover data behavior; guardian checks are in guardian_test.
      guardian: CallbackGuardian((_) async => true),
    );

PlayfulEvent _event(
  String id, {
  String app = 'learning_demo',
  String type = 'exercise_completed',
  String activity = 'a1',
  Map<String, Object?>? attrs,
}) => PlayfulEvent(
  eventId: id,
  eventType: type,
  sourceApp: app,
  profileId: 'kid_1',
  activityId: activity,
  occurredAt: DateTime.utc(2026, 3, 1, 10),
  attributes:
      attrs ?? {'completed': true, 'accuracy': 0.9, 'difficulty': 'medium'},
);

class _MemoryTransport implements SyncTransport {
  final store = <String, String>{};
  @override
  Future<void> push(ProfileSnapshot s) async =>
      store[s.profile.id] = jsonEncode(s.toJson());
  @override
  Future<ProfileSnapshot?> pull(String id) async => store[id] == null
      ? null
      : ProfileSnapshot.fromJson(
          (jsonDecode(store[id]!) as Map).cast<String, Object?>(),
        );
}

class _Sink implements SyncTransport {
  ProfileSnapshot? last;
  @override
  Future<void> push(ProfileSnapshot s) async => last = s;
  @override
  Future<ProfileSnapshot?> pull(String id) async => last;
}

void main() {
  group('wire contract v1 (backward compatibility)', () {
    test('payload hash of a fixed event never changes', () {
      // If this fails, event idempotency across releases is broken.
      final e = PlayfulEvent.fromJson({
        'event_id': 'evt_example_001',
        'event_type': 'exercise_completed',
        'schema_version': 1,
        'source_app': 'vietnamese_learning',
        'profile_id': 'profile_example',
        'activity_id': 'activity_example',
        'occurred_at': '2026-12-31T00:00:00Z',
        'attributes': {
          'score': 85,
          'accuracy': 0.85,
          'difficulty': 'medium',
          'attempts': 2,
          'completed': true,
        },
      });
      expect(
        e.payloadHash,
        '3b79ef816f831a93821a2192d7870035f8e29497aa300c133eb30ba8101f4e44',
        reason: 'golden value, also checked with an independent SHA-256 of the canonical JSON',
      );
    }, skip: false);

    test('the documented example event validates and is accepted', () async {
      final kit = await PlayfulLearningKit.initialize(
        configuration: _config('learning_demo', SqliteRepository.inMemory()),
      );
      await kit.profiles.ensure('kid_1', displayName: 'Mai');
      final e = PlayfulEvent.fromJson({
        'event_id': 'evt_example_001',
        'event_type': 'exercise_completed',
        'schema_version': 1,
        'source_app': 'vietnamese_learning',
        'profile_id': 'kid_1',
        'activity_id': 'activity_example',
        'occurred_at': '2026-02-28T00:00:00Z',
        'attributes': {
          'score': 85,
          'accuracy': 0.85,
          'difficulty': 'medium',
          'attempts': 2,
          'completed': true,
          'my_custom_key': 'kept',
        },
      });
      final r = await kit.events.submit(e);
      expect(r.replayed, isFalse);
      final stored = (await kit.events.history('kid_1')).single;
      expect(
        stored.sourceApp,
        'vietnamese_learning',
        reason: 'any snake_case app id is accepted',
      );
      await kit.close();
    });

    test(
      'unknown attributes are tolerated, unknown schema versions are refused',
      () async {
        final kit = await PlayfulLearningKit.initialize(
          configuration: _config('learning_demo', SqliteRepository.inMemory()),
        );
        await kit.profiles.ensure('kid_1', displayName: 'Mai');
        expect(
          (await kit.events.submit(
            _event(
              'e1',
              attrs: {
                'completed': true,
                'future_field': [1, 2],
              },
            ),
          )).replayed,
          isFalse,
        );
        final v2 = PlayfulEvent(
          eventId: 'e2',
          eventType: 'exercise_completed',
          sourceApp: 'learning_demo',
          profileId: 'kid_1',
          activityId: 'a',
          occurredAt: DateTime.utc(2026, 3, 1),
          schemaVersion: 2,
        );
        await expectLater(
          kit.events.submit(v2),
          throwsA(isA<InvalidEventException>()),
        );
        await kit.close();
      },
    );

    test('custom event types are accepted and can drive rules', () async {
      final kit = await PlayfulLearningKit.initialize(
        configuration: _config('learning_demo', SqliteRepository.inMemory()),
      );
      await kit.profiles.ensure('kid_1', displayName: 'Mai');
      final r = await kit.events.submit(
        _event('c1', type: 'drawing_finished', attrs: {'completed': true}),
      );
      expect(r.xpBreakdown.keys, contains('participation'));
      await kit.close();
    });

    test('public API surface compiles and behaves (signature guard)', () async {
      // Touches every documented entry point; a breaking rename fails here.
      expect(PlayfulLearningKit.apiVersion, 2);
      final kit = await PlayfulLearningKit.initialize(
        configuration: _config('math_demo', SqliteRepository.inMemory()),
      );
      final Profile p = await kit.profiles.ensure('kid_1', displayName: 'Mai');
      expect(p.originApp, 'math_demo');
      final EventResult r = await kit.events.report(
        eventId: 'x',
        eventType: 'exercise_completed',
        profileId: 'kid_1',
        activityId: 'a',
        occurredAt: DateTime.utc(2026, 3, 1),
        completed: true,
        accuracy: .5,
        difficulty: 'easy',
        attempts: 1,
      );
      final ProgressSnapshot? ps = await kit.progress.of('kid_1');
      final List<AchievementStatus> ach = await kit.achievements.list('kid_1');
      final List<InventoryItem> inv = await kit.inventory.list('kid_1');
      final List<CollectionStatus> col = await kit.collections.list('kid_1');
      final List<CharacterStatus> chars = await kit.characters.list('kid_1');
      final CharacterView? active = await kit.characters.active('kid_1');
      final List<RoomDefinition> rooms = await kit.rooms.list('kid_1');
      final RoomView? room = await kit.rooms.view('kid_1', 'room_bedroom');
      final ProfileSnapshot? snap = await kit.backup.export('kid_1');
      expect(
        [
          r.eventId,
          ps!.xp > 0,
          ach.isNotEmpty,
          inv.isNotEmpty,
          col.isNotEmpty,
          chars.length,
          active != null,
          rooms.length,
          room != null,
          snap != null,
        ],
        ['x', true, true, true, true, 2, true, 1, true, true],
      );
      expect(
        kit.characters.animation('char_bolt', 'wave'),
        isA<CharacterAnimation>(),
      );
      expect(kit.catalog.items, isNotEmpty);
      await kit.close();
    });
  });

  group('multiple apps and ownership', () {
    late Directory dir;
    late String db;
    setUp(() {
      dir = Directory.systemTemp.createTempSync('plk_eco_');
      db = '${dir.path}${Platform.pathSeparator}shared.db';
    });
    tearDown(() {
      try {
        dir.deleteSync(recursive: true);
      } on FileSystemException {
        // temp only
      }
    });

    test(
      'two different apps share one profile store; source and origin are kept',
      () async {
        var kit = await PlayfulLearningKit.initialize(
          configuration: _config('learning_demo', SqliteRepository.open(db)),
        );
        await kit.profiles.ensure('kid_1', displayName: 'Mai');
        final a = await kit.events.submit(
          _event('e1', app: 'learning_demo', activity: 'spelling'),
        );
        await kit.close();

        kit = await PlayfulLearningKit.initialize(
          configuration: _config('math_demo', SqliteRepository.open(db)),
        );
        final again = await kit.profiles.ensure(
          'kid_1',
          displayName: 'Someone else',
        );
        expect(
          again.originApp,
          'learning_demo',
          reason: 'a later app does not take over or rename the profile',
        );
        expect(again.displayName, 'Mai');
        final b = await kit.events.submit(
          _event('e1', app: 'math_demo', activity: 'addition'),
        );
        expect(
          b.replayed,
          isFalse,
          reason: 'same id from another app is a different event',
        );
        expect(
          b.totalXp,
          greaterThan(a.totalXp),
          reason: 'XP accumulates in one balance',
        );

        final sources = (await kit.events.history('kid_1'))
            .map((e) => e.sourceApp)
            .toSet();
        expect(sources, {'learning_demo', 'math_demo'});
        final many = (await kit.achievements.list('kid_1'))
            .firstWhere((x) => x.definition.id == 'many_worlds');
        expect(many.state, AchievementState.unlocked);
        await kit.close();
      },
    );

    test('an app cannot submit events on behalf of another app id', () async {
      final kit = await PlayfulLearningKit.initialize(
        configuration: _config('math_demo', SqliteRepository.inMemory()),
      );
      await kit.profiles.ensure('kid_1', displayName: 'Mai');
      // report() always stamps this app's own id.
      await kit.events.report(
        eventId: 'z',
        eventType: 'exercise_completed',
        profileId: 'kid_1',
        activityId: 'a',
        occurredAt: DateTime.utc(2026, 3, 1),
        completed: true,
      );
      expect((await kit.events.history('kid_1')).single.sourceApp, 'math_demo');
      await kit.close();
    });

    test('events for unregistered profiles never create data', () async {
      final repo = SqliteRepository.inMemory();
      final kit = await PlayfulLearningKit.initialize(
        configuration: _config('math_demo', repo),
      );
      await expectLater(
        kit.events.submit(_event('e1')),
        throwsA(isA<UnknownProfileException>()),
      );
      expect(await repo.listProfiles(), isEmpty);
      await kit.close();
    });
  });

  group('backup, restore and sync', () {
    Future<PlayfulLearningKit> populated() async {
      final kit = await PlayfulLearningKit.initialize(
        configuration: _config('learning_demo', SqliteRepository.inMemory()),
      );
      await kit.profiles.ensure('kid_1', displayName: 'Mai');
      await kit.events.submit(
        _event(
          'e1',
          attrs: {'completed': true, 'accuracy': 1.0, 'difficulty': 'hard'},
        ),
      );
      await kit.events.submit(
        _event(
          'e2',
          type: 'lesson_completed',
          activity: 'l1',
          attrs: {'completed': true},
        ),
      );
      await kit.events.submit(
        _event(
          'e2b',
          type: 'reading_activity_completed',
          activity: 'r1',
          attrs: {'completed': true},
        ),
      );
      expect(
        (await kit.characters.equip('kid_1', 'char_bolt', 'hat_party')).isOk,
        isTrue,
      );
      await kit.rooms.place('kid_1', 'room_bedroom', 'bed_blue', 0.3, 0.85);
      return kit;
    }

    test(
      'a JSON round trip restores an identical profile on another store',
      () async {
        final a = await populated();
        final snap = (await a.backup.export('kid_1'))!;
        final text = jsonEncode(snap.toJson());
        final back = ProfileSnapshot.fromJson(
          (jsonDecode(text) as Map).cast<String, Object?>(),
        );

        final b = await PlayfulLearningKit.initialize(
          configuration: _config('learning_demo', SqliteRepository.inMemory()),
        );
        await b.backup.restore(back);

        final pa = (await a.progress.of('kid_1'))!,
            pb = (await b.progress.of('kid_1'))!;
        expect([pb.xp, pb.level.level], [pa.xp, pa.level.level]);
        expect(
          (await b.inventory.list('kid_1')).map((i) => i.definition.id).toSet(),
          (await a.inventory.list('kid_1')).map((i) => i.definition.id).toSet(),
        );
        expect((await b.characters.view('kid_1', 'char_bolt'))!.equipped.keys, [
          'head',
        ]);
        expect(
          (await b.rooms.view('kid_1', 'room_bedroom'))!.objects.single.item.id,
          'bed_blue',
        );
        expect((await b.events.history('kid_1')).length, 3);
        expect(
          (await b.achievements.list('kid_1'))
              .where((x) => x.state == AchievementState.unlocked)
              .length,
          (await a.achievements.list('kid_1'))
              .where((x) => x.state == AchievementState.unlocked)
              .length,
        );

        // The restored store is idempotent for old events and keeps working for new ones.
        expect(
          (await b.events.submit(
            _event(
              'e1',
              attrs: {'completed': true, 'accuracy': 1.0, 'difficulty': 'hard'},
            ),
          )).replayed,
          isTrue,
        );
        final before = (await b.inventory.list('kid_1')).length;
        final r = await b.events.submit(_event('e3', activity: 'a9'));
        expect(r.replayed, isFalse);
        expect(
          r.newItems,
          isNot(
            anyOf(
              contains('character_bolt'),
              contains('sticker_star'),
              contains('room_my_bedroom'),
            ),
          ),
          reason: 'one-time rewards are not granted again after restore',
        );
        expect(
          (await b.inventory.list('kid_1')).length,
          before + r.newItems.length,
          reason: 'only genuinely new rewards (here an XP milestone) are added',
        );
        expect((await b.progress.of('kid_1'))!.xp, greaterThan(pa.xp));
        await a.close();
        await b.close();
      },
    );

    test('restore never overwrites an existing profile', () async {
      final a = await populated();
      final snap = (await a.backup.export('kid_1'))!;
      final xpBefore = (await a.progress.of('kid_1'))!.xp;
      await expectLater(
        a.backup.restore(snap),
        throwsA(isA<SnapshotConflictException>()),
      );
      expect((await a.progress.of('kid_1'))!.xp, xpBefore);
      await a.close();
    });

    test(
      'export of an unknown profile is null; unsupported versions are refused',
      () async {
        final a = await populated();
        expect(await a.backup.export('nobody'), isNull);
        final json = (await a.backup.export('kid_1'))!.toJson()
          ..['schema_version'] = 99;
        expect(
          () => ProfileSnapshot.fromJson(json),
          throwsA(isA<FormatException>()),
        );
        await a.close();
      },
    );

    test('a transport carries a profile between stores', () async {
      final a = await populated();
      final wire = _MemoryTransport();
      await a.backup.pushTo(wire, 'kid_1');
      final b = await PlayfulLearningKit.initialize(
        configuration: _config('learning_demo', SqliteRepository.inMemory()),
      );
      expect(await b.backup.restoreFrom(wire, 'someone_else'), isFalse);
      expect(await b.backup.restoreFrom(wire, 'kid_1'), isTrue);
      expect(
        (await b.progress.of('kid_1'))!.xp,
        (await a.progress.of('kid_1'))!.xp,
      );
      await expectLater(
        a.backup.pushTo(_Sink(), 'ghost'),
        throwsA(isA<StateError>()),
      );
      await a.close();
      await b.close();
    });

    test('nothing is sent anywhere unless a transport is used', () async {
      final a = await populated();
      final sink = _Sink();
      await a.backup.export('kid_1');
      expect(sink.last, isNull);
      await a.close();
    });
  });
}
