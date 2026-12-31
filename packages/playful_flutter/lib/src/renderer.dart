import 'package:flutter/material.dart';
import 'package:playful_kit/playful_kit.dart';

import 'asset_resolver.dart';

/// Presents an item. Domain code never depends on a concrete renderer.
///
/// A 3D renderer can later implement this and register itself; when it
/// reports `canRender == false` (unsupported platform, failed asset) the
/// registry falls through to the 2D renderer.
abstract class ItemRenderer {
  /// Const constructor.
  const ItemRenderer();

  /// Short name for diagnostics.
  String get id;

  /// Whether this renderer can show [item] in [catalog] right now.
  bool canRender(ItemDefinition item, ContentCatalog catalog);

  /// Builds the presentation.
  Widget build(
    BuildContext context, {
    required ItemDefinition item,
    required ContentCatalog catalog,
    required AssetResolver resolver,
    double? size,
  });
}

/// Renders the thumbnail (or first asset) of an item as an image.
class Renderer2D extends ItemRenderer {
  /// Creates the 2D renderer.
  const Renderer2D();

  static const _imageFormats = {'svg', 'png', 'webp', 'jpg'};

  AssetRef? _pick(ItemDefinition item, ContentCatalog catalog) {
    for (final id in [
      if (item.thumbnailAssetId != null) item.thumbnailAssetId!,
      ...item.assetIds,
    ]) {
      final a = catalog.asset(id);
      if (a != null && _imageFormats.contains(a.format)) return a;
    }
    return null;
  }

  @override
  String get id => '2d';

  @override
  bool canRender(ItemDefinition item, ContentCatalog catalog) =>
      _pick(item, catalog) != null;

  @override
  Widget build(
    BuildContext context, {
    required ItemDefinition item,
    required ContentCatalog catalog,
    required AssetResolver resolver,
    double? size,
  }) {
    final asset = _pick(item, catalog);
    if (asset == null) {
      return MissingAssetPlaceholder(width: size, height: size);
    }
    return resolver.image(
      context,
      asset,
      width: size,
      height: size,
      semanticLabel: item.name,
    );
  }
}

/// Ordered list of renderers; the first that can render wins.
class RendererRegistry {
  /// Creates a registry. [renderers] are tried in order.
  const RendererRegistry([this.renderers = const [Renderer2D()]]);

  /// Renderers in priority order.
  final List<ItemRenderer> renderers;

  /// Renderer for [item], or null if none can.
  ItemRenderer? pick(ItemDefinition item, ContentCatalog catalog) {
    for (final r in renderers) {
      if (r.canRender(item, catalog)) return r;
    }
    return null;
  }
}
