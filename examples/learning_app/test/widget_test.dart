import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learning_demo/main.dart';
import 'package:playful_kit/playful_kit.dart';

void main() {
  testWidgets('complete a lesson, celebrate, find the sticker in the gallery', (
    tester,
  ) async {
    final repo = InMemoryRepository();
    await tester.pumpWidget(LearningDemoApp(repository: repo));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('Lesson: Greetings'), findsOneWidget);
    await tester.tap(find.text('Lesson: Greetings'));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    // lesson_completed with completed=true: first_completion (star),
    // lesson_done (moon), first_steps (rocket).
    expect(find.text('Great job!'), findsOneWidget);
    expect(find.text('First steps'), findsOneWidget);
    await tester.tap(find.text('Yay!'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Gallery'));
    await tester.pumpAndSettle();
    expect(find.text('Happy Star'), findsOneWidget);
    expect(find.text('Sleepy Moon'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.bed).first);
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel(RegExp('^Blue Bed')), findsOneWidget);
    await tester.tap(find.bySemanticsLabel(RegExp('^Blue Bed')));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pumpAndSettle();
    expect(find.byTooltip('Put away'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
  });
}
