import 'package:flutter_test/flutter_test.dart';
import 'package:playful_flutter/playful_flutter.dart';
import 'package:playful_render_3d/playful_render_3d.dart';
import 'package:playful_kit/playful_kit.dart';

ContentCatalog _catalog() => ContentCatalog(
  assets: const [
    AssetRef(id: 'img', path: 'a.svg', format: 'svg'),
    AssetRef(id: 'model', path: 'm.glb', format: 'glb'),
  ],
  items: const [
    ItemDefinition(
      id: 'both',
      name: 'B',
      category: 'c',
      assetIds: ['img', 'model'],
    ),
    ItemDefinition(id: 'flat', name: 'F', category: 'c', assetIds: ['img']),
  ],
);

void main() {
  final catalog = _catalog();

  test('claims items that have a GLB asset when 3D is available', () {
    final r = Renderer3D();
    final supported = Viewer3DSupport.check().supported;
    expect(r.canRender(catalog.item('both')!, catalog), supported);
    expect(r.canRender(catalog.item('flat')!, catalog), isFalse);
  });

  test('can be switched off by the app or user', () {
    final r = Renderer3D(enabled: false);
    expect(r.canRender(catalog.item('both')!, catalog), isFalse);
  });

  test('the registry falls through to 2D when 3D declines', () {
    final reg = RendererRegistry([
      Renderer3D(enabled: false),
      const Renderer2D(),
    ]);
    expect(reg.pick(catalog.item('both')!, catalog)!.id, '2d');
    expect(reg.pick(catalog.item('flat')!, catalog)!.id, '2d');
  });

  test('platform support is explicit', () {
    final s = Viewer3DSupport.check();
    expect(s.reason, isNotEmpty);
  });

  test('viewer tracker starts balanced', () {
    expect(ViewerTracker.live, ViewerTracker.created - ViewerTracker.disposed);
  });
}
