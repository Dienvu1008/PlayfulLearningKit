import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:learning_demo/main.dart';
import 'package:path_provider/path_provider.dart';
import 'package:playful_flutter/playful_flutter.dart';
import 'package:playful_kit/playful_kit.dart';
import 'package:sqlite3/sqlite3.dart';

/// Device runtime test in two phases, each a separate app process:
///
///   flutter test integration_test/android_runtime_test.dart --dart-define=PLK_PHASE=write
///   adb shell am force-stop com.playfullearningkit.learning_demo
///   flutter test integration_test/android_runtime_test.dart --dart-define=PLK_PHASE=verify
///
/// It uses the real default database location (path_provider), not a temp file.
const _phase = String.fromEnvironment('PLK_PHASE', defaultValue: 'write');

Future<void> _pumpFor(WidgetTester t, Duration d) async {
  final end = DateTime.now().add(d);
  while (DateTime.now().isBefore(end)) {
    await t.pump(const Duration(milliseconds: 50));
  }
}

Future<void> _waitFor(WidgetTester t, Finder f, {int seconds = 30}) async {
  final end = DateTime.now().add(Duration(seconds: seconds));
  while (f.evaluate().isEmpty && DateTime.now().isBefore(end)) {
    await _pumpFor(t, const Duration(milliseconds: 200));
  }
  expect(f, findsWidgets, reason: 'waited ${seconds}s for $f');
}

/// Closes queued reward celebrations (many events produce many dialogs).
Future<int> _dismissCelebrations(WidgetTester t) async {
  // Dialogs appear one after another with a short gap, and slower devices
  // make the gap longer. Stop only after several consecutive empty checks.
  var n = 0, quiet = 0;
  for (var i = 0; i < 200 && quiet < 6; i++) {
    await _pumpFor(t, const Duration(milliseconds: 400));
    final yay = find.text('Yay!');
    if (yay.evaluate().isEmpty) {
      quiet++;
      continue;
    }
    quiet = 0;
    await t.tap(yay.first);
    n++;
  }
  return n;
}

/// Checks the gallery without assuming screen size: the always-visible
/// "N of M found" header must match the inventory, and the first sticker is
/// scrolled into view.
Future<void> _checkGallery(WidgetTester t, PlayfulLearningKit kit) async {
  await t.tap(find.text('Gallery'));
  await _pumpFor(t, const Duration(seconds: 1));
  final shown = kit.catalog.items
      .where((i) => i.category == 'sticker' || i.category == 'badge')
      .length;
  final owned = (await kit.inventory.list('local_kid'))
      .where(
        (i) =>
            i.definition.category == 'sticker' ||
            i.definition.category == 'badge',
      )
      .length;
  await _waitFor(t, find.text('$owned of $shown found'));
  await t.scrollUntilVisible(
    find.text('Happy Star'),
    200,
    scrollable: find
        .descendant(
          of: find.byType(GridView),
          matching: find.byType(Scrollable),
        )
        .first,
  );
  expect(find.text('Happy Star'), findsOneWidget);
  _log('gallery', '$owned of $shown found');
}

PlayfulLearningKit _kitOf(WidgetTester t) =>
    PlayfulScope.of(t.element(find.byType(HomeShell))).kit;

void _log(String key, Object value) =>
    // ignore: avoid_print
    print('PLK_EVIDENCE $key=${jsonEncode(value)}');

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('android runtime: $_phase', (tester) async {
    final dir = await getApplicationSupportDirectory();
    final dbFile = File('${dir.path}${Platform.pathSeparator}playful_kit.db');
    final evidence = File(
      '${dir.path}${Platform.pathSeparator}plk_evidence.json',
    );
    _log(
      'platform',
      '${Platform.operatingSystem} ${Platform.operatingSystemVersion}',
    );
    _log('db_path', dbFile.path);

    if (_phase == 'write') {
      _log('db_existed_before_launch', dbFile.existsSync());
      await tester.pumpWidget(const LearningDemoApp());
      await _waitFor(tester, find.text('Lesson: Greetings'));
      expect(
        dbFile.existsSync(),
        isTrue,
        reason: 'database created on first launch',
      );
      final kit = _kitOf(tester);
      expect(
        (await kit.progress.of('local_kid'))!.xp,
        0,
        reason: 'fresh install',
      );

      // A real tap through the UI.
      await tester.tap(find.text('Lesson: Greetings'));
      await _waitFor(tester, find.text('Yay!'));
      await tester.tap(find.text('Yay!'));
      await _pumpFor(tester, const Duration(milliseconds: 500));

      // Repeated operations: 40 events across 4 activities.
      final today = PlayfulEvent.localDateOf(DateTime.now());
      for (var i = 0; i < 40; i++) {
        await kit.events.report(
          eventId: 'rt_$i',
          eventType: i.isEven
              ? 'exercise_completed'
              : 'reading_activity_completed',
          profileId: 'local_kid',
          activityId: 'act_${i % 4}',
          completed: i % 3 != 0,
          accuracy: (i % 5) / 4,
          difficulty: const ['easy', 'medium', 'hard'][i % 3],
          localDate: today,
        );
      }
      // Replays change nothing.
      final before = (await kit.progress.of('local_kid'))!.xp;
      await expectLater(
        kit.events.report(
          eventId: 'rt_0',
          eventType: 'exercise_completed',
          profileId: 'local_kid',
          activityId: 'act_0',
          completed: false,
          accuracy: 0.0,
          difficulty: 'easy',
          localDate: today,
        ),
        throwsA(isA<EventConflictException>()),
        reason: 'reused id with different content (time differs) is a conflict',
      );
      expect((await kit.progress.of('local_kid'))!.xp, before);

      expect(
        (await kit.characters.equip(
          'local_kid',
          'char_bolt',
          'hat_party',
        )).isOk,
        isTrue,
      );
      expect(
        (await kit.rooms.place(
          'local_kid',
          'room_bedroom',
          'bed_blue',
          0.3,
          0.85,
        )).isOk,
        isTrue,
      );

      // Background and foreground.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      // No frames are scheduled while paused, so wait instead of pumping.
      // Storage must keep working in the background.
      await Future<void>.delayed(const Duration(milliseconds: 500));
      await kit.events.report(
        eventId: 'rt_bg',
        eventType: 'goal_completed',
        profileId: 'local_kid',
        activityId: 'goal',
        completed: true,
        localDate: today,
      );
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await _pumpFor(tester, const Duration(milliseconds: 500));
      _log('celebrations_shown', await _dismissCelebrations(tester));
      await _checkGallery(tester, kit);

      final p = (await kit.progress.of('local_kid'))!;
      final inv = (await kit.inventory.list(
        'local_kid',
      )).map((i) => i.definition.id).toList()..sort();
      final snapshot = {
        'xp': p.xp,
        'level': p.level.level,
        'items': inv,
        'events': (await kit.events.history('local_kid', limit: 1000)).length,
        'hat': (await kit.characters.view(
          'local_kid',
          'char_bolt',
        ))!.equipped['head']?.id,
        'room': [
          for (final o in (await kit.rooms.view(
            'local_kid',
            'room_bedroom',
          ))!.objects)
            [o.item.id, o.placement.x, o.placement.y],
        ],
      };
      evidence.writeAsStringSync(jsonEncode(snapshot));
      _log('written', snapshot);
      _log('db_bytes', dbFile.lengthSync());
    } else {
      expect(
        dbFile.existsSync(),
        isTrue,
        reason: 'database survived the process restart',
      );
      expect(
        evidence.existsSync(),
        isTrue,
        reason: 'run the write phase first',
      );
      final expected =
          jsonDecode(evidence.readAsStringSync()) as Map<String, Object?>;

      await tester.pumpWidget(const LearningDemoApp());
      await _waitFor(tester, find.text('Lesson: Greetings'));
      final kit = _kitOf(tester);
      final p = (await kit.progress.of('local_kid'))!;
      final inv = (await kit.inventory.list(
        'local_kid',
      )).map((i) => i.definition.id).toList()..sort();
      final actual = {
        'xp': p.xp,
        'level': p.level.level,
        'items': inv,
        'events': (await kit.events.history('local_kid', limit: 1000)).length,
        'hat': (await kit.characters.view(
          'local_kid',
          'char_bolt',
        ))!.equipped['head']?.id,
        'room': [
          for (final o in (await kit.rooms.view(
            'local_kid',
            'room_bedroom',
          ))!.objects)
            [o.item.id, o.placement.x, o.placement.y],
        ],
      };
      _log('restored', actual);
      expect(jsonEncode(actual), jsonEncode(expected));

      // UI shows the restored state.
      await _checkGallery(tester, kit);
      await tester.tap(find.text('Friends'));
      await _waitFor(
        tester,
        find.bySemanticsLabel(RegExp('wearing Party Hat')),
      );
      await tester.tap(find.byIcon(Icons.bed).first);
      await _waitFor(tester, find.bySemanticsLabel('Blue Bed'));

      // Database integrity, checked with a second connection.
      final db = sqlite3.open(dbFile.path);
      final integrity = db.select('PRAGMA integrity_check').first.values.first;
      final fk = db.select('PRAGMA foreign_key_check').length;
      final version = db.select('PRAGMA user_version').first.values.first;
      final mode = db.select('PRAGMA journal_mode').first.values.first;
      db.close();
      _log('integrity', {
        'integrity_check': integrity,
        'fk_violations': fk,
        'user_version': version,
        'journal_mode': mode,
      });
      expect(integrity, 'ok');
      expect(fk, 0);
      expect(version, 2);
    }
  });
}
