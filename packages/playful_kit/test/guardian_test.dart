import 'dart:io';

import 'package:playful_kit/playful_kit.dart';
import 'package:test/test.dart';

const _pack = '../../content/demo_pack';

class _Recorder implements GuardianAuthorizer {
  _Recorder(this.answer);
  bool answer;
  final requests = <GuardianRequest>[];
  @override
  Future<bool> authorize(GuardianRequest r) async {
    requests.add(r);
    return answer;
  }
}

class _Transport implements SyncTransport {
  ProfileSnapshot? stored;
  var pushes = 0, pulls = 0;
  @override
  Future<void> push(ProfileSnapshot s) async {
    pushes++;
    stored = s;
  }

  @override
  Future<ProfileSnapshot?> pull(String id) async {
    pulls++;
    return stored;
  }
}

Future<PlayfulLearningKit> _kit(
  PlayfulRepository repo, {
  GuardianAuthorizer? guardian,
}) => PlayfulLearningKit.initialize(
  configuration: PlayfulConfiguration.fromJsonText(
    appId: 'learning_demo',
    repository: repo,
    gamificationJson: File('$_pack/gamification.json').readAsStringSync(),
    catalogJson: File('$_pack/catalog.json').readAsStringSync(),
    clock: () => DateTime.utc(2026, 3, 1),
    guardian: guardian ?? const DenyAllGuardian(),
  ),
);

Future<void> _populate(PlayfulLearningKit kit, String id) async {
  await kit.profiles.ensure(id, displayName: 'Kid $id');
  for (var i = 0; i < 3; i++) {
    await kit.events.report(
      eventId: '$id-$i',
      eventType: i == 1 ? 'lesson_completed' : 'exercise_completed',
      profileId: id,
      activityId: 'a$i',
      occurredAt: DateTime.utc(2026, 2, 26 + i),
      completed: true,
      accuracy: 0.9,
    );
  }
  await kit.characters.equip(id, 'char_bolt', 'hat_party');
  await kit.rooms.place(id, 'room_bedroom', 'bed_blue', 0.4, 0.85);
}

Future<List<int>> _footprint(PlayfulLearningKit kit, String id) async => [
  (await kit.profiles.get(id)) == null ? 0 : 1,
  (await kit.events.history(id)).length,
  (await kit.progress.ledger(id)).length,
  (await kit.inventory.list(id)).length,
  (await kit.achievements.list(id))
      .where((a) => a.state != AchievementState.locked)
      .length,
  (await kit.rooms.view(id, 'room_bedroom'))?.objects.length ?? 0,
  (await kit.characters.view(id, 'char_bolt'))?.equipped.length ?? 0,
];

void main() {
  group('default: no guardian configured', () {
    test('export, restore, delete and sync are all refused', () async {
      final repo = SqliteRepository.inMemory();
      final kit = await _kit(repo);
      await _populate(kit, 'kid_1');
      final before = await _footprint(kit, 'kid_1');
      final wire = _Transport();

      await expectLater(
        kit.backup.export('kid_1'),
        throwsA(isA<GuardianDeniedException>()),
      );
      await expectLater(
        kit.profiles.delete('kid_1'),
        throwsA(isA<GuardianDeniedException>()),
      );
      await expectLater(
        kit.backup.pushTo(wire, 'kid_1'),
        throwsA(isA<GuardianDeniedException>()),
      );
      await expectLater(
        kit.backup.restoreFrom(wire, 'kid_1'),
        throwsA(isA<GuardianDeniedException>()),
      );
      expect(
        [wire.pushes, wire.pulls],
        [0, 0],
        reason: 'the transport is never touched',
      );
      expect(await _footprint(kit, 'kid_1'), before, reason: 'nothing changed');
      await kit.close();
    });

    test('restore is refused before anything is written', () async {
      final source = await _kit(
        SqliteRepository.inMemory(),
        guardian: CallbackGuardian((_) async => true),
      );
      await _populate(source, 'kid_1');
      final snap = (await source.backup.export('kid_1'))!;
      final target = await _kit(SqliteRepository.inMemory());
      await expectLater(
        target.backup.restore(snap),
        throwsA(isA<GuardianDeniedException>()),
      );
      expect(await target.profiles.list(), isEmpty);
      await source.close();
      await target.close();
    });

    test('ordinary play needs no guardian', () async {
      final kit = await _kit(SqliteRepository.inMemory());
      await _populate(kit, 'kid_1');
      expect((await kit.progress.of('kid_1'))!.xp, greaterThan(0));
      await kit.close();
    });
  });

  group('with a guardian', () {
    test('each protected call asks once, with useful context', () async {
      final g = _Recorder(true);
      final kit = await _kit(SqliteRepository.inMemory(), guardian: g);
      await _populate(kit, 'kid_1');
      expect(g.requests, isEmpty, reason: 'play does not ask');

      await kit.backup.export('kid_1');
      await kit.backup.export('kid_1');
      expect(
        g.requests.length,
        2,
        reason: 'approvals are not cached by the kit',
      );
      expect(g.requests.first.operation, ProtectedOperation.exportProfile);
      expect(g.requests.first.profileId, 'kid_1');
      expect(g.requests.first.appId, 'learning_demo');

      await kit.profiles.delete('kid_1');
      expect(g.requests.last.operation, ProtectedOperation.deleteProfile);
      expect(g.requests.last.profileName, 'Kid kid_1');
      await kit.close();
    });

    test('a refusal at the prompt changes nothing', () async {
      final g = _Recorder(true);
      final kit = await _kit(SqliteRepository.inMemory(), guardian: g);
      await _populate(kit, 'kid_1');
      final before = await _footprint(kit, 'kid_1');
      g.answer = false;
      await expectLater(
        kit.profiles.delete('kid_1'),
        throwsA(isA<GuardianDeniedException>()),
      );
      expect(await _footprint(kit, 'kid_1'), before);
      await kit.close();
    });

    test('an authorizer that throws is treated as a denial', () async {
      final kit = await _kit(
        SqliteRepository.inMemory(),
        guardian: CallbackGuardian(
          (_) async => throw StateError('PIN service down'),
        ),
      );
      await _populate(kit, 'kid_1');
      try {
        await kit.profiles.delete('kid_1');
        fail('should have been denied');
      } on GuardianDeniedException catch (e) {
        expect(e.cause, isA<StateError>());
      }
      expect((await kit.profiles.get('kid_1')), isNotNull);
      await kit.close();
    });

    test('approved deletion removes everything of one profile only', () async {
      final kit = await _kit(
        SqliteRepository.inMemory(),
        guardian: CallbackGuardian((_) async => true),
      );
      await _populate(kit, 'kid_1');
      await _populate(kit, 'kid_2');
      final other = await _footprint(kit, 'kid_2');
      expect(await kit.profiles.delete('kid_1'), isTrue);
      expect(await _footprint(kit, 'kid_1'), List.filled(7, 0));
      expect(await _footprint(kit, 'kid_2'), other);
      expect(
        await kit.profiles.delete('kid_1'),
        isFalse,
        reason: 'already gone',
      );
      // A new profile with the same id starts from zero and earns rewards again.
      await kit.profiles.ensure('kid_1', displayName: 'New');
      final r = await kit.events.report(
        eventId: 'kid_1-0',
        eventType: 'exercise_completed',
        profileId: 'kid_1',
        activityId: 'a0',
        occurredAt: DateTime.utc(2026, 3, 1),
        completed: true,
      );
      expect(
        r.replayed,
        isFalse,
        reason: 'old event records were deleted with the profile',
      );
      expect(r.newItems, contains('sticker_star'));
      await kit.close();
    });

    test('sync uses one approval and reaches the transport', () async {
      final g = _Recorder(true);
      final a = await _kit(SqliteRepository.inMemory(), guardian: g);
      await _populate(a, 'kid_1');
      final wire = _Transport();
      await a.backup.pushTo(wire, 'kid_1');
      expect(g.requests.map((r) => r.operation), [ProtectedOperation.sync]);
      final b = await _kit(SqliteRepository.inMemory(), guardian: g);
      expect(await b.backup.restoreFrom(wire, 'kid_1'), isTrue);
      expect(g.requests.map((r) => r.operation), [
        ProtectedOperation.sync,
        ProtectedOperation.sync,
      ]);
      expect(await _footprint(b, 'kid_1'), await _footprint(a, 'kid_1'));
      await a.close();
      await b.close();
    });
  });

  test(
    'the public SDK library does not expose unguarded export or restore',
    () {
      final lib = File('lib/playful_kit.dart').readAsStringSync();
      expect(lib, isNot(contains('storage_admin')));
      final src = File('lib/src/playful_learning_kit.dart').readAsStringSync();
      expect(
        RegExp(r'exportProfileSnapshot\(').allMatches(src).length,
        2,
        reason:
            'only BackupApi.export and pushTo call it, both after _authorize',
      );
    },
  );
}
