import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:math_demo/math.dart';
import 'package:math_demo/main.dart';
import 'package:playful_kit/playful_kit.dart';

Future<void> _wait(WidgetTester t) async {
  await t.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 80)),
  );
  await t.pump();
  await t.pump(const Duration(milliseconds: 400));
}

void main() {
  test('questions are deterministic and always contain the answer once', () {
    for (final level in MathLevel.values) {
      final a = buildQuestions(level, seed: 7);
      final b = buildQuestions(level, seed: 7);
      expect([for (final q in a) q.prompt], [for (final q in b) q.prompt]);
      for (final q in a) {
        expect(q.options.where((o) => o == q.answer).length, 1);
        expect(q.options.toSet().length, 4);
        expect(q.options.every((o) => o >= 0), isTrue);
      }
    }
    expect(
      buildQuestions(MathLevel.easy, seed: 1).map((q) => q.prompt).toList(),
      isNot(
        equals(
          buildQuestions(MathLevel.easy, seed: 2).map((q) => q.prompt).toList(),
        ),
      ),
    );
  });

  testWidgets('a quiz reports an event from math_demo and earns rewards', (
    tester,
  ) async {
    final repo = InMemoryRepository();
    await tester.pumpWidget(MathDemoApp(repository: repo));
    await _wait(tester);

    await tester.tap(find.text('Add up to 10'));
    await tester.pumpAndSettle();
    final qs = buildQuestions(MathLevel.easy, seed: 1);
    for (var i = 0; i < qs.length; i++) {
      await tester.tap(find.text('${qs[i].answer}'));
      await tester.pump();
      await tester.tap(find.text(i == qs.length - 1 ? 'Finish' : 'Next'));
      await tester.pumpAndSettle();
    }
    await _wait(tester);

    final events = (await tester.runAsync(
      () => repo.listEventRecords('local_kid'),
    ))!;
    expect(events.single.sourceApp, 'math_demo');
    expect(events.single.eventType, 'exercise_completed');
    expect(
      events.single.result.activityScore,
      80,
      reason: 'completion 40 + accuracy 40, easy adds 0, first attempt adds no effort bonus',
    );
    expect(find.text('Yay!'), findsOneWidget);
    await tester.tap(find.text('Yay!'));
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
  });
}
