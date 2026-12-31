import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:playful_flutter/playful_flutter.dart';
import 'package:playful_kit/playful_kit.dart';

const _pack = '../../content/demo_pack';

class _Fake extends AssetResolver {
  const _Fake();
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
    child: const ColoredBox(color: Colors.orange),
  );
}

Future<PlayfulLearningKit> _kit(List<String> owned) async {
  final repo = InMemoryRepository();
  final kit = await PlayfulLearningKit.initialize(
    configuration: PlayfulConfiguration.fromJsonText(
      appId: 'learning_demo',
      repository: repo,
      gamificationJson: File('$_pack/gamification.json').readAsStringSync(),
      catalogJson: File('$_pack/catalog.json').readAsStringSync(),
    ),
  );
  await kit.profiles.ensure('kid_1', displayName: 'Mai');
  for (final id in owned) {
    await repo.saveInventoryEntry(
      InventoryEntry(
        profileId: 'kid_1',
        itemId: id,
        quantity: 1,
        acquiredAt: DateTime.utc(2026, 1, 1),
        origin: 'test',
      ),
    );
  }
  return kit;
}

Widget _app(PlayfulLearningKit kit) => MaterialApp(
  home: PlayfulScope(
    kit: kit,
    profileId: 'kid_1',
    resolver: const _Fake(),
    renderers: const RendererRegistry(),
    child: const Scaffold(body: RoomPage()),
  ),
);

Future<void> _settle(WidgetTester t) async {
  await t.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 30)),
  );
  await t.pump();
  await t.pump(const Duration(milliseconds: 100));
}

Future<RoomView> _view(WidgetTester t, PlayfulLearningKit kit) async => (await t
    .runAsync<RoomView?>(() => kit.rooms.view('kid_1', 'room_bedroom')))!;

const _owned = ['room_my_bedroom', 'bed_blue', 'lamp_floor', 'poster_rocket'];

void main() {
  setUp(() {});

  testWidgets('a locked room shows an invitation', (tester) async {
    final kit = (await tester.runAsync<PlayfulLearningKit>(() => _kit([])))!;
    await tester.pumpWidget(_app(kit));
    await _settle(tester);
    expect(find.textContaining('Your room opens'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('tap an item in the tray to add it, and it is saved', (
    tester,
  ) async {
    final kit = (await tester.runAsync<PlayfulLearningKit>(
      () => _kit(_owned),
    ))!;
    await tester.pumpWidget(_app(kit));
    await _settle(tester);

    expect(find.byType(Draggable<String>), findsNWidgets(3));
    await tester.tap(find.bySemanticsLabel(RegExp('^Blue Bed')));
    await _settle(tester);
    final v = await _view(tester, kit);
    expect(v.objects.single.item.id, 'bed_blue');
    expect(
      find.byType(Draggable<String>),
      findsNWidgets(2),
      reason: 'the bed left the tray',
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('drag from the tray onto the room places near the drop point', (
    tester,
  ) async {
    final kit = (await tester.runAsync<PlayfulLearningKit>(
      () => _kit(_owned),
    ))!;
    await tester.pumpWidget(_app(kit));
    await _settle(tester);

    final canvas = tester.getRect(find.byType(DragTarget<String>));
    // Order in the tray follows the inventory: bed, lamp, poster (the room key is not placeable).
    final lampTile = find.byType(Draggable<String>).at(1);
    final target = Offset(
      canvas.left + canvas.width * 0.7,
      canvas.top + canvas.height * 0.85,
    );
    final from = tester.getCenter(lampTile);
    final g = await tester.startGesture(from);
    await g.moveBy(const Offset(0, -30));
    await tester.pump();
    await g.moveTo(target);
    await tester.pump();
    await g.up();
    await _settle(tester);

    final v = await _view(tester, kit);
    expect(v.objects.single.item.id, 'lamp_floor');
    final p = v.objects.single.placement;
    expect(p.x, closeTo(0.7, 0.01));
    expect(
      p.y,
      closeTo(0.85, 0.12),
      reason: 'bottom edge is kept inside the floor area',
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('dragging a placed object moves it; nudge, put away work', (
    tester,
  ) async {
    final kit = (await tester.runAsync<PlayfulLearningKit>(
      () => _kit(_owned),
    ))!;
    await tester.runAsync(
      () => kit.rooms.place('kid_1', 'room_bedroom', 'lamp_floor', 0.3, 0.8),
    );
    await tester.pumpWidget(_app(kit));
    await _settle(tester);
    final canvas = tester.getRect(find.byType(DragTarget<String>));

    final lamp = find.bySemanticsLabel('Tall Lamp');
    await tester.drag(lamp, Offset(canvas.width * 0.2, 0));
    await _settle(tester);
    var p = (await _view(tester, kit)).objects.single.placement;
    expect(
      p.x,
      closeTo(0.5, 0.05),
      reason: 'touch slop is not part of the drag',
    );
    final afterDrag = p.x;

    await tester.tap(find.byTooltip('Move left'));
    await _settle(tester);
    p = (await _view(tester, kit)).objects.single.placement;
    expect(p.x, closeTo(afterDrag - 0.03, 0.005));

    await tester.tap(find.byTooltip('Put away'));
    await _settle(tester);
    expect((await _view(tester, kit)).objects, isEmpty);
    expect(
      find.byType(Draggable<String>),
      findsNWidgets(3),
      reason: 'lamp is back in the tray',
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'the same saved layout lands at the same fractions on any screen size',
    (tester) async {
      final kit = (await tester.runAsync<PlayfulLearningKit>(
        () => _kit(_owned),
      ))!;
      await tester.runAsync(
        () =>
            kit.rooms.place('kid_1', 'room_bedroom', 'lamp_floor', 0.25, 0.78),
      );
      await tester.runAsync(
        () =>
            kit.rooms.place('kid_1', 'room_bedroom', 'poster_rocket', 0.7, 0.3),
      );
      addTearDown(tester.view.reset);

      final fractions = <Size, List<Offset>>{};
      for (final size in const [
        Size(360, 640),
        Size(1280, 720),
        Size(800, 800),
      ]) {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        await tester.pumpWidget(_app(kit));
        await _settle(tester);
        expect(tester.takeException(), isNull, reason: '$size');
        final canvas = tester.getRect(find.byType(DragTarget<String>));
        expect(canvas.width / canvas.height, closeTo(4 / 3, 0.01));
        fractions[size] = [
          for (final label in ['Tall Lamp', 'Rocket Poster'])
            () {
              final c = tester.getCenter(find.bySemanticsLabel(label));
              return Offset(
                (c.dx - canvas.left) / canvas.width,
                (c.dy - canvas.top) / canvas.height,
              );
            }(),
        ];
      }
      final all = fractions.values.toList();
      for (final f in all) {
        expect(f[0].dx, closeTo(0.25, 0.01));
        expect(f[0].dy, closeTo(all.first[0].dy, 0.01));
        expect(f[1].dx, closeTo(0.7, 0.01));
        expect(f[1].dy, closeTo(0.3, 0.01));
      }
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('a layout is restored after a restart (new kit, same storage)', (
    tester,
  ) async {
    final kit = (await tester.runAsync<PlayfulLearningKit>(
      () => _kit(_owned),
    ))!;
    await tester.runAsync(
      () => kit.rooms.place('kid_1', 'room_bedroom', 'bed_blue', 0.5, 0.9),
    );
    final repo = kit.configuration.repository;
    final again = (await tester.runAsync<PlayfulLearningKit>(
      () => PlayfulLearningKit.initialize(
        configuration: PlayfulConfiguration.fromJsonText(
          appId: 'learning_demo',
          repository: repo,
          gamificationJson: File('$_pack/gamification.json').readAsStringSync(),
          catalogJson: File('$_pack/catalog.json').readAsStringSync(),
        ),
      ),
    ))!;
    await tester.pumpWidget(_app(again));
    await _settle(tester);
    expect(find.bySemanticsLabel('Blue Bed'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  test('rejection messages are readable', () {
    for (final r in PlaceRejection.values) {
      expect(placeRejectionMessage(r), isNotEmpty);
    }
  });
}
