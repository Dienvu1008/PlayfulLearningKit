import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:playful_flutter/playful_flutter.dart';
import 'package:playful_render_3d/playful_render_3d.dart';
import 'package:viewer_3d_demo/main.dart';

/// The 2D path must work without the 3D renderer, on any platform.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  Future<void> pumpFor(WidgetTester t, Duration d) async {
    final end = DateTime.now().add(d);
    while (DateTime.now().isBefore(end)) {
      await t.pump(const Duration(milliseconds: 50));
    }
  }

  testWidgets('simple graphics creates no 3D viewer and shows the picture', (
    tester,
  ) async {
    final before = ViewerTracker.created;
    await tester.pumpWidget(const ViewerDemoApp(startSimple: true));
    await pumpFor(tester, const Duration(seconds: 3));
    expect(find.bySemanticsLabel('Bolt the Robot'), findsOneWidget);
    expect(ViewerTracker.created, before, reason: 'no GPU view was created');
    expect(find.byType(MissingAssetPlaceholder), findsNothing);
    // ignore: avoid_print
    print('PLK_EVIDENCE fallback_simple=ok');
  });

  testWidgets('a broken model falls back to 2D and releases the viewer', (
    tester,
  ) async {
    final live = ViewerTracker.live;
    await tester.pumpWidget(const ViewerDemoApp());
    await pumpFor(tester, const Duration(seconds: 3));
    await tester.tap(find.text('Try a broken model'));
    await pumpFor(tester, const Duration(seconds: 4));
    expect(find.byKey(const ValueKey('fallback-reason')), findsOneWidget);
    expect(find.bySemanticsLabel('Bolt the Robot'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await pumpFor(tester, const Duration(seconds: 1));
    expect(ViewerTracker.live, live);
    // ignore: avoid_print
    print('PLK_EVIDENCE fallback_broken=ok');
  });

  testWidgets('a disabled 3D renderer makes the registry pick 2D', (
    tester,
  ) async {
    final pack = (await tester.runAsync(
      () => ContentPack.fromBundle('playful_demo_pack'),
    ))!;
    final item = pack.catalog.item('character_bolt')!;
    final registry = RendererRegistry([
      Renderer3D(enabled: false),
      const Renderer2D(),
    ]);
    expect(registry.pick(item, pack.catalog)!.id, '2d');
    final enabled = RendererRegistry([Renderer3D(), const Renderer2D()]);
    // ignore: avoid_print
    print(
      'PLK_EVIDENCE renderer_when_enabled=${enabled.pick(item, pack.catalog)!.id}',
    );
  });

  Widget host(Widget child) => MaterialApp(home: Scaffold(body: child));

  testWidgets('unmounting while the model is still loading leaves no ticker', (
    tester,
  ) async {
    final pack = (await tester.runAsync(
      () => ContentPack.fromBundle('playful_demo_pack'),
    ))!;
    final model = pack.catalog.asset('asset_model_bolt')!;
    final live = ViewerTracker.live;
    for (final delayMs in [0, 50, 200]) {
      await tester.pumpWidget(
        host(
          ModelViewer3D(
            key: ValueKey('race$delayMs'),
            loadBytes: () async {
              await Future<void>.delayed(Duration(milliseconds: delayMs));
              return pack.resolver.loadBytes(model);
            },
            fallback: (_, e) => const Text('fallback'),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 16));
      await tester.pumpWidget(host(const SizedBox()));
      await pumpFor(tester, const Duration(seconds: 2));
    }
    expect(ViewerTracker.live, live);
    // ignore: avoid_print
    print('PLK_EVIDENCE unmount_during_load=ok');
  });

  testWidgets('an oversize model is refused before parsing and falls back', (
    tester,
  ) async {
    final pack = (await tester.runAsync(
      () => ContentPack.fromBundle('playful_demo_pack'),
    ))!;
    final model = pack.catalog.asset('asset_model_bolt')!;
    final c = ViewerController();
    await tester.pumpWidget(
      host(
        ModelViewer3D(
          controller: c,
          maxBytes: 100,
          loadBytes: () => pack.resolver.loadBytes(model),
          fallback: (_, e) => const Text('too big, showing picture'),
        ),
      ),
    );
    await pumpFor(tester, const Duration(seconds: 3));
    expect(c.phase, ViewerPhase.failed);
    expect(find.text('too big, showing picture'), findsOneWidget);
    await tester.pumpWidget(host(const SizedBox()));
    await pumpFor(tester, const Duration(seconds: 1));
    // ignore: avoid_print
    print('PLK_EVIDENCE oversize_fallback=ok');
  });
}
