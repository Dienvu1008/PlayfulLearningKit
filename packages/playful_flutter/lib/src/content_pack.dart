import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:playful_kit/playful_kit.dart';

import 'asset_resolver.dart';

/// Thrown when a content pack cannot be loaded. [problems] lists every
/// finding so a pack author can fix them in one pass.
class ContentPackException implements Exception {
  /// Creates the exception.
  ContentPackException(this.source, this.problems);

  /// Where the pack came from.
  final String source;

  /// Human readable findings.
  final List<String> problems;

  @override
  String toString() =>
      'ContentPackException: cannot load pack from $source:\n - ${problems.join('\n - ')}';
}

/// A loaded content pack: manifest, rules, catalog and an asset resolver.
///
/// Loading checks structure and references (not file contents). Use the
/// `playful_content` tool in CI to validate files, hashes and licenses.
class ContentPack {
  /// Creates a pack.
  const ContentPack({
    required this.manifest,
    required this.gamification,
    required this.catalog,
    required this.resolver,
  });

  /// Loads a pack declared as assets by the Flutter package [package].
  /// The package must list `manifest.json`, the catalog and the rules file.
  static Future<ContentPack> fromBundle(
    String package, {
    AssetBundle? bundle,
  }) async {
    final b = bundle ?? rootBundle;
    return _load(
      source: 'package:$package',
      read: (name) => b.loadString('packages/$package/$name'),
      resolver: BundleAssetResolver(package),
    );
  }

  /// Loads a pack from a folder on disk (downloaded or user supplied).
  static Future<ContentPack> fromDirectory(String path) => _load(
    source: path,
    read: (name) => File(p.join(path, name)).readAsString(),
    resolver: FileAssetResolver(path),
  );

  static Future<ContentPack> _load({
    required String source,
    required Future<String> Function(String name) read,
    required AssetResolver resolver,
  }) async {
    Future<Map<String, Object?>> json(
      String name,
      List<String> problems,
    ) async {
      try {
        final j = jsonDecode(await read(name));
        if (j is Map) return j.cast<String, Object?>();
        problems.add('$name: top level must be a JSON object');
      } on FormatException catch (e) {
        problems.add('$name: invalid JSON (${e.message})');
      } on Object catch (e) {
        problems.add('$name: cannot be read ($e)');
      }
      return const {};
    }

    final problems = <String>[];
    final manifestJson = await json('manifest.json', problems);
    if (problems.isNotEmpty) throw ContentPackException(source, problems);

    PackManifest manifest;
    try {
      manifest = PackManifest.fromJson(manifestJson);
    } on ConfigException catch (e) {
      throw ContentPackException(source, [
        'manifest.json: ${e.path} ${e.message}',
      ]);
    }
    if (manifest.minKitApi > PlayfulLearningKit.apiVersion) {
      throw ContentPackException(source, [
        'pack needs kit API ${manifest.minKitApi}, this app has ${PlayfulLearningKit.apiVersion}',
      ]);
    }

    final catalogJson = await json(manifest.catalogFile, problems);
    final rulesJson = await json(manifest.gamificationFile, problems);
    if (problems.isNotEmpty) throw ContentPackException(source, problems);

    ContentCatalog? catalog;
    GamificationConfig? rules;
    try {
      catalog = ContentCatalog.fromJson(catalogJson);
    } on ConfigException catch (e) {
      problems.add('${manifest.catalogFile}: ${e.path} ${e.message}');
    }
    try {
      rules = GamificationConfig.fromJson(rulesJson);
    } on ConfigException catch (e) {
      problems.add('${manifest.gamificationFile}: ${e.path} ${e.message}');
    }
    if (catalog != null) {
      if (catalog.packId != manifest.packId) {
        problems.add(
          'catalog pack_id "${catalog.packId}" differs from manifest "${manifest.packId}"',
        );
      }
      problems.addAll(catalog.validate());
      if (rules != null) problems.addAll(rules.validate(catalog));
    }
    if (problems.isNotEmpty || catalog == null || rules == null) {
      throw ContentPackException(source, problems);
    }
    return ContentPack(
      manifest: manifest,
      gamification: rules,
      catalog: catalog,
      resolver: resolver,
    );
  }

  /// Pack metadata.
  final PackManifest manifest;

  /// Rules.
  final GamificationConfig gamification;

  /// Items and collections.
  final ContentCatalog catalog;

  /// Asset resolver.
  final AssetResolver resolver;
}
