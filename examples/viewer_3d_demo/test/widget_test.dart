import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:viewer_3d_demo/main.dart';

void main() {
  testWidgets('simple graphics mode shows the 2D picture without a GPU view', (
    tester,
  ) async {
    await tester.pumpWidget(const ViewerDemoApp(startSimple: true));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 200)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Simple graphics'), findsOneWidget);
    expect(find.bySemanticsLabel('Bolt the Robot'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
}
