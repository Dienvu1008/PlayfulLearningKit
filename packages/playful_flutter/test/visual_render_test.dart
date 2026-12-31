import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:playful_flutter/playful_flutter.dart';
import 'package:playful_kit/playful_kit.dart';

const _pack = '../../content/demo_pack';
const _size = 256.0;

/// Renders characters with the real SVG files and checks that each wearable
/// changes pixels where it should. Set PLK_WRITE_PNG=1 to write the images to
/// build/visual/ for manual inspection.
void main() {
  late PlayfulLearningKit kit;
  final key = GlobalKey();

  Future<PlayfulLearningKit> makeKit(WidgetTester tester) async {
    final repo = InMemoryRepository();
    final k = await PlayfulLearningKit.initialize(
      configuration: PlayfulConfiguration.fromJsonText(
        appId: 'learning_demo',
        repository: repo,
        gamificationJson: File('$_pack/gamification.json').readAsStringSync(),
        catalogJson: File('$_pack/catalog.json').readAsStringSync(),
      ),
    );
    await k.profiles.ensure('kid_1', displayName: 'Mai');
    for (final i in k.catalog.items) {
      await repo.saveInventoryEntry(
        InventoryEntry(
          profileId: 'kid_1',
          itemId: i.id,
          quantity: 1,
          acquiredAt: DateTime.utc(2026),
          origin: 'test',
        ),
      );
    }
    return k;
  }

  Future<ui.Image> render(
    WidgetTester tester,
    String characterId,
    List<String> wear, {
    String? label,
  }) async {
    final view = (await tester.runAsync<CharacterView?>(() async {
      for (final s in kit.catalog.character(characterId)!.slots) {
        await kit.characters.unequip('kid_1', characterId, s);
      }
      for (final w in wear) {
        final r = await kit.characters.equip('kid_1', characterId, w);
        expect(r.isOk, isTrue, reason: '$w on $characterId: ${r.rejection}');
      }
      return kit.characters.view('kid_1', characterId);
    }))!;
    await tester.pumpWidget(
      MaterialApp(
        home: PlayfulScope(
          kit: kit,
          profileId: 'kid_1',
          resolver: const FileAssetResolver(_pack),
          renderers: const RendererRegistry(),
          child: Scaffold(
            backgroundColor: Colors.white,
            body: Center(
              child: RepaintBoundary(
                key: key,
                child: ColoredBox(
                  color: Colors.white,
                  child: CharacterAvatar(character: view, size: _size),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = (await tester.runAsync(() => boundary.toImage()))!;
    if (Platform.environment['PLK_WRITE_PNG'] == '1' && label != null) {
      final data = (await tester.runAsync(
        () => image.toByteData(format: ui.ImageByteFormat.png),
      ))!;
      File('build/visual/$label.png')
        ..createSync(recursive: true)
        ..writeAsBytesSync(data.buffer.asUint8List());
    }
    return image;
  }

  Future<Uint8List> pixels(WidgetTester tester, ui.Image img) async =>
      (await tester.runAsync(() => img.toByteData()))!.buffer.asUint8List();

  /// Number of differing pixels between [a] and [b] inside the rectangle.
  int diff(Uint8List a, Uint8List b, ui.Image img, Rect r) {
    var n = 0;
    final w = img.width;
    for (var y = r.top.floor(); y < r.bottom.ceil(); y++) {
      for (var x = r.left.floor(); x < r.right.ceil(); x++) {
        final o = (y * w + x) * 4;
        if (a[o] != b[o] || a[o + 1] != b[o + 1] || a[o + 2] != b[o + 2]) n++;
      }
    }
    return n;
  }

  testWidgets('wearables draw in the expected regions on each character', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    kit = (await tester.runAsync<PlayfulLearningKit>(() => makeKit(tester)))!;

    // Regions in the 256x256 canvas where each wearable must show up.
    final regions = <String, Rect>{
      'hat_party': const Rect.fromLTRB(80, 0, 176, 56),
      'glasses_round': const Rect.fromLTRB(80, 60, 176, 110),
      'scarf_red': const Rect.fromLTRB(80, 116, 176, 190),
      'antenna_spark': const Rect.fromLTRB(110, 0, 146, 44),
      'jetpack_small': const Rect.fromLTRB(60, 140, 100, 230),
      'boots_blue': const Rect.fromLTRB(80, 215, 176, 256),
    };
    for (final c in ['char_bolt', 'char_pip']) {
      final def = kit.catalog.character(c)!;
      final base = await render(tester, c, const [], label: '${c}_plain');
      final basePx = await pixels(tester, base);
      var painted = 0;
      for (final p in basePx.indexed) {
        if (p.$1 % 4 == 0 &&
            (basePx[p.$1] != 255 ||
                basePx[p.$1 + 1] != 255 ||
                basePx[p.$1 + 2] != 255)) {
          painted++;
        }
      }
      expect(
        painted,
        greaterThan(4000),
        reason: '$c base art should fill a good part of the canvas',
      );

      for (final entry in regions.entries) {
        final spec = EquipSpec.of(kit.catalog.item(entry.key)!)!;
        if (!def.slots.contains(spec.slot)) continue;
        if (spec.characterIds.isNotEmpty && !spec.characterIds.contains(c)) {
          continue;
        }
        final img = await render(tester, c, [
          entry.key,
        ], label: '${c}_${entry.key}');
        final px = await pixels(tester, img);
        expect(
          diff(basePx, px, base, entry.value),
          greaterThan(150),
          reason: '${entry.key} should be visible on $c in ${entry.value}',
        );
      }
      await render(tester, c, [
        for (final e in regions.keys)
          if (def.slots.contains(EquipSpec.of(kit.catalog.item(e)!)!.slot) &&
              (EquipSpec.of(kit.catalog.item(e)!)!.characterIds.isEmpty ||
                  EquipSpec.of(kit.catalog.item(e)!)!.characterIds.contains(c)))
            e,
      ], label: '${c}_all');
    }
    await tester.pumpWidget(const SizedBox());
  });
}
