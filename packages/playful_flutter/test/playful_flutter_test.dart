import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:playful_flutter/playful_flutter.dart';
import 'package:playful_kit/playful_kit.dart';

const _pack = '../../content/demo_pack';

class FakeResolver extends AssetResolver {
  const FakeResolver();
  @override
  Widget image(
    BuildContext context,
    AssetRef asset, {
    double? width,
    double? height,
    BoxFit fit = BoxFit.contain,
    String? semanticLabel,
  }) => SizedBox(
    key: ValueKey('asset:${asset.id}'),
    width: width,
    height: height,
    child: const ColoredBox(color: Colors.blue),
  );
}

Future<PlayfulLearningKit> _kit() async {
  final kit = await PlayfulLearningKit.initialize(
    configuration: PlayfulConfiguration.fromJsonText(
      appId: 'learning_demo',
      repository: InMemoryRepository(),
      gamificationJson: File('$_pack/gamification.json').readAsStringSync(),
      catalogJson: File('$_pack/catalog.json').readAsStringSync(),
    ),
  );
  await kit.profiles.ensure('kid_1', displayName: 'Mai');
  return kit;
}

Widget _app(
  PlayfulLearningKit kit,
  Widget child, {
  AssetResolver resolver = const FakeResolver(),
  RendererRegistry renderers = const RendererRegistry(),
}) => MaterialApp(
  home: PlayfulScope(
    kit: kit,
    profileId: 'kid_1',
    resolver: resolver,
    renderers: renderers,
    child: Scaffold(body: RewardListener(child: child)),
  ),
);

Future<void> _complete(PlayfulLearningKit kit, String id) => kit.events
    .report(
      eventId: id,
      eventType: 'exercise_completed',
      profileId: 'kid_1',
      activityId: 'act_$id',
      completed: true,
      accuracy: 0.8,
      difficulty: 'medium',
      occurredAt: DateTime.utc(2026, 1, 1),
    )
    .then((_) {});

void main() {
  testWidgets('LevelBar shows level and XP and updates after an event', (
    tester,
  ) async {
    final kit = await tester.runAsync(_kit) as PlayfulLearningKit;
    await tester.pumpWidget(_app(kit, const LevelBar()));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump();
    expect(find.text('0 XP'), findsOneWidget);
    expect(
      find.bySemanticsLabel(RegExp('Level 1, 50 XP to next level')),
      findsOneWidget,
    );

    await tester.runAsync(() => _complete(kit, 'e1'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('50 XP'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(kit.close);
  });

  testWidgets('Gallery hides unowned names, shows owned stickers and detail', (
    tester,
  ) async {
    final kit = await tester.runAsync(_kit) as PlayfulLearningKit;
    await tester.runAsync(() => _complete(kit, 'e1'));
    await tester.pumpWidget(
      _app(kit, const GalleryPage(categories: {'sticker', 'badge'})),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump();

    expect(find.text('Happy Star'), findsOneWidget);
    expect(find.text('Little Rocket'), findsOneWidget);
    expect(find.text('Friendly Alien'), findsNothing);
    expect(find.text('???'), findsWidgets);
    expect(find.text('2 of 7 found'), findsOneWidget);

    await tester.tap(find.text('Happy Star'));
    await tester.pumpAndSettle();
    expect(
      find.text('A cheerful star for your first activity.'),
      findsOneWidget,
    );
    expect(find.text('Earned by learning'), findsOneWidget);
    expect(find.text('Part of: Space Adventure'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Collections'));
    await tester.pumpAndSettle();
    expect(find.text('2 of 6 found'), findsWidgets);
    await tester.tap(find.text('Achievements'));
    await tester.pumpAndSettle();
    expect(find.text('First steps'), findsOneWidget);
    expect(find.text('Done!'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(kit.close);
  });

  testWidgets('RewardListener shows a celebration and the dialog closes', (
    tester,
  ) async {
    final kit = await tester.runAsync(_kit) as PlayfulLearningKit;
    await tester.pumpWidget(_app(kit, const SizedBox()));
    await tester.runAsync(() => _complete(kit, 'e1'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Level 2!'), findsOneWidget);
    expect(find.text('First steps'), findsOneWidget);
    expect(find.text('Happy Star'), findsOneWidget);
    await tester.tap(find.text('Yay!'));
    await tester.pumpAndSettle();
    expect(find.text('Level 2!'), findsNothing);

    // A replayed event celebrates nothing.
    await tester.runAsync(() => _complete(kit, 'e1'));
    await tester.pumpAndSettle();
    expect(find.text('Yay!'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(kit.close);
  });

  testWidgets('Gallery lays out on phone and desktop sizes without overflow', (
    tester,
  ) async {
    final kit = await tester.runAsync(_kit) as PlayfulLearningKit;
    await tester.runAsync(() => _complete(kit, 'e1'));
    for (final size in const [Size(320, 568), Size(1280, 800)]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      await tester.pumpWidget(
        _app(kit, const GalleryPage(categories: {'sticker', 'badge'})),
      );
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
      expect(tester.takeException(), isNull, reason: 'size $size');
      expect(find.text('Happy Star'), findsOneWidget);
    }
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(kit.close);
  });

  testWidgets('Renderer registry falls back to 2D and placeholder', (
    tester,
  ) async {
    final kit = await tester.runAsync(_kit) as PlayfulLearningKit;
    final star = kit.catalog.item('sticker_star')!;
    const refuses = _RefusingRenderer();
    await tester.pumpWidget(
      _app(
        kit,
        Center(child: ItemImage(item: star, size: 50)),
        renderers: const RendererRegistry([refuses, Renderer2D()]),
      ),
    );
    expect(
      find.byKey(const ValueKey('asset:asset_sticker_star')),
      findsOneWidget,
    );

    const bare = ItemDefinition(id: 'x', name: 'X', category: 'c');
    await tester.pumpWidget(
      _app(kit, const Center(child: ItemImage(item: bare, size: 50))),
    );
    expect(find.byIcon(Icons.image_not_supported_outlined), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(kit.close);
  });

  testWidgets('FileAssetResolver rejects paths that escape the pack folder', (
    tester,
  ) async {
    final dir = Directory.systemTemp.createTempSync('plk_pack_');
    addTearDown(() {
      try {
        dir.deleteSync(recursive: true);
      } on FileSystemException {
        // temp only
      }
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => FileAssetResolver(dir.path).image(
            context,
            const AssetRef(id: 'a', path: '../secret.png', format: 'png'),
          ),
        ),
      ),
    );
    expect(find.byType(MissingAssetPlaceholder), findsOneWidget);
  });
}

class _RefusingRenderer extends ItemRenderer {
  const _RefusingRenderer();
  @override
  String get id => 'refuses';
  @override
  bool canRender(ItemDefinition item, ContentCatalog catalog) => false;
  @override
  Widget build(
    BuildContext context, {
    required ItemDefinition item,
    required ContentCatalog catalog,
    required AssetResolver resolver,
    double? size,
  }) => const Text('should not be used');
}
