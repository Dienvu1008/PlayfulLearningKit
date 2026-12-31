import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:learning_demo/main.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('rewards persist in a real SQLite file across an app restart', (
    tester,
  ) async {
    final dir = Directory.systemTemp.createTempSync('plk_it_');
    final db = '${dir.path}${Platform.pathSeparator}kit.db';
    addTearDown(() {
      try {
        dir.deleteSync(recursive: true);
      } on FileSystemException {
        // temp only
      }
    });

    await tester.pumpWidget(LearningDemoApp(databasePath: db));
    await tester.pumpAndSettle(const Duration(seconds: 2));
    await tester.tap(find.text('Lesson: Greetings'));
    await tester.pumpAndSettle(const Duration(seconds: 2));
    expect(find.text('Yay!'), findsOneWidget);
    await tester.tap(find.text('Yay!'));
    await tester.pumpAndSettle();

    // Decorate: add the bed from the tray.
    await tester.tap(find.byIcon(Icons.bed).first);
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel(RegExp('^Blue Bed')));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Put away'), findsOneWidget);

    // Simulated app restart: tear the whole app down and start it again on
    // the same database file.
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    await tester.pumpWidget(LearningDemoApp(databasePath: db));
    await tester.pumpAndSettle(const Duration(seconds: 2));
    expect(find.text('44 XP'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.bed).first);
    await tester.pumpAndSettle();
    expect(
      find.bySemanticsLabel('Blue Bed'),
      findsOneWidget,
      reason: 'room layout restored',
    );
    expect(find.byTooltip('Put away'), findsNothing);

    await tester.tap(find.text('Gallery'));
    await tester.pumpAndSettle();
    expect(find.text('3 of 7 found'), findsOneWidget);
    expect(find.text('Happy Star'), findsOneWidget);
    expect(
      find.text('Yay!'),
      findsNothing,
      reason: 'old rewards must not be celebrated again after restart',
    );
  });
}
