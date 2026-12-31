import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:path/path.dart' as p;
import 'package:playful_kit/playful_kit.dart';

/// Turns an [AssetRef] from a content pack into a widget.
///
/// Widgets never build asset paths themselves; they ask a resolver. This lets
/// packs come from the Flutter bundle, a folder on disk, or a test fake.
abstract class AssetResolver {
  /// Const constructor.
  const AssetResolver();

  /// Builds an image widget for [asset]. Must never throw; on failure it
  /// returns a neutral placeholder.
  Widget image(
    BuildContext context,
    AssetRef asset, {
    double? width,
    double? height,
    BoxFit fit = BoxFit.contain,
    String? semanticLabel,
  });

  /// Reads the raw file of [asset], for renderers that need bytes (3D models).
  /// Resolvers that cannot provide bytes throw [UnsupportedError].
  Future<Uint8List> loadBytes(AssetRef asset) =>
      throw UnsupportedError('This resolver cannot load raw bytes');
}

/// Neutral placeholder shown when an asset cannot be displayed.
class MissingAssetPlaceholder extends StatelessWidget {
  /// Creates a placeholder.
  const MissingAssetPlaceholder({super.key, this.width, this.height});

  /// Optional width.
  final double? width;

  /// Optional height.
  final double? height;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    height: height,
    child: FittedBox(
      child: Icon(
        Icons.image_not_supported_outlined,
        color: Theme.of(context).colorScheme.outline,
      ),
    ),
  );
}

Widget _fallback(double? w, double? h) =>
    MissingAssetPlaceholder(width: w, height: h);

/// Loads assets declared by a Flutter package (`packages/<name>/<path>`).
class BundleAssetResolver extends AssetResolver {
  /// Creates a resolver for assets of [package].
  const BundleAssetResolver(this.package);

  /// Flutter package that declares the assets.
  final String package;

  @override
  Future<Uint8List> loadBytes(AssetRef asset) async {
    final data = await rootBundle.load('packages/$package/${asset.path}');
    return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  }

  @override
  Widget image(
    BuildContext context,
    AssetRef asset, {
    double? width,
    double? height,
    BoxFit fit = BoxFit.contain,
    String? semanticLabel,
  }) {
    if (asset.format == 'svg') {
      return SvgPicture.asset(
        asset.path,
        package: package,
        width: width,
        height: height,
        fit: fit,
        semanticsLabel: semanticLabel,
        placeholderBuilder: (_) => _fallback(width, height),
      );
    }
    return Image.asset(
      asset.path,
      package: package,
      width: width,
      height: height,
      fit: fit,
      semanticLabel: semanticLabel,
      errorBuilder: (_, _, _) => _fallback(width, height),
    );
  }
}

/// Loads assets from a content pack folder on disk.
///
/// Paths that escape [root] (for example with `..`) are rejected.
class FileAssetResolver extends AssetResolver {
  /// Creates a resolver rooted at [root].
  const FileAssetResolver(this.root);

  /// Pack directory.
  final String root;

  @override
  Future<Uint8List> loadBytes(AssetRef asset) {
    final full = p.normalize(p.join(root, asset.path));
    if (!p.isWithin(root, full)) {
      throw ArgumentError.value(asset.path, 'path', 'escapes the pack folder');
    }
    return File(full).readAsBytes();
  }

  @override
  Widget image(
    BuildContext context,
    AssetRef asset, {
    double? width,
    double? height,
    BoxFit fit = BoxFit.contain,
    String? semanticLabel,
  }) {
    final full = p.normalize(p.join(root, asset.path));
    if (!p.isWithin(root, full)) return _fallback(width, height);
    final file = File(full);
    if (asset.format == 'svg') {
      return SvgPicture.file(
        file,
        width: width,
        height: height,
        fit: fit,
        semanticsLabel: semanticLabel,
        placeholderBuilder: (_) => _fallback(width, height),
      );
    }
    return Image.file(
      file,
      width: width,
      height: height,
      fit: fit,
      semanticLabel: semanticLabel,
      errorBuilder: (_, _, _) => _fallback(width, height),
    );
  }
}
