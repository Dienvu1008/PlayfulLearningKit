import 'package:flutter/material.dart';
import 'package:playful_flutter/playful_flutter.dart';
import 'package:playful_kit/playful_kit.dart';

import 'support.dart';
import 'viewer.dart';

/// Shows items that have a GLB asset as an interactive 3D model.
///
/// Register it before [Renderer2D]:
/// `RendererRegistry([Renderer3D(), Renderer2D()])`.
/// It declines (so 2D is used) when the platform is unsupported, when 3D is
/// turned off, or after a model failed to load in this session.
class Renderer3D extends ItemRenderer {
  /// Creates the renderer. Set [enabled] to false to honor a user choice
  /// such as a "simple graphics" setting.
  Renderer3D({this.enabled = true, Viewer3DSupport? support})
    : _supported = (support ?? Viewer3DSupport.check()).supported;

  /// Master switch.
  final bool enabled;
  final bool _supported;
  final _failed = <String>{};

  /// Item ids whose model failed to load. They use 2D from then on.
  Set<String> get failedItems => Set.unmodifiable(_failed);

  @override
  String get id => '3d';

  AssetRef? _model(ItemDefinition item, ContentCatalog catalog) {
    for (final a in item.assetIds) {
      final asset = catalog.asset(a);
      if (asset != null && asset.format == 'glb') return asset;
    }
    return null;
  }

  @override
  bool canRender(ItemDefinition item, ContentCatalog catalog) =>
      enabled &&
      _supported &&
      !_failed.contains(item.id) &&
      _model(item, catalog) != null;

  @override
  Widget build(
    BuildContext context, {
    required ItemDefinition item,
    required ContentCatalog catalog,
    required AssetResolver resolver,
    double? size,
  }) {
    final asset = _model(item, catalog)!;
    return SizedBox(
      width: size,
      height: size,
      child: ModelViewer3D(
        key: ValueKey('3d:${item.id}'),
        loadBytes: () => resolver.loadBytes(asset),
        autoRotate: true,
        fallback: (context, error) {
          _failed.add(item.id);
          return const Renderer2D().build(
            context,
            item: item,
            catalog: catalog,
            resolver: resolver,
            size: size,
          );
        },
      ),
    );
  }
}
