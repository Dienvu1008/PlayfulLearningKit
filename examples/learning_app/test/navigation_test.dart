import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learning_demo/main.dart';
import 'package:playful_kit/playful_kit.dart';

void main() {
  testWidgets('every navigation tab opens its own page', (tester) async {
    await tester.pumpWidget(LearningDemoApp(repository: InMemoryRepository()));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pump();
    final bar = tester.widget<NavigationBar>(find.byType(NavigationBar));
    final stack = tester.widget<IndexedStack>(find.byType(IndexedStack));
    final labels = [
      for (final d in bar.destinations) (d as NavigationDestination).label,
    ];
    expect(
      labels.toSet().length,
      labels.length,
      reason: 'duplicate tab: $labels',
    );
    expect(bar.destinations.length, stack.children.length);
    for (var i = 0; i < labels.length; i++) {
      await tester.tap(find.text(labels[i]).last);
      await tester.pump();
      expect(tester.widget<IndexedStack>(find.byType(IndexedStack)).index, i);
      expect(tester.takeException(), isNull);
    }
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
  });
}
