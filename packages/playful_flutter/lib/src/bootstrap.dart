import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:playful_kit/playful_kit.dart';

import 'asset_resolver.dart';
import 'renderer.dart';
import 'scope.dart';

/// A loaded content pack: rules, catalog and the resolver for its assets.
class ContentPack {
  /// Creates a pack.
  const ContentPack({
    required this.gamification,
    required this.catalog,
    required this.resolver,
  });

  /// Loads `catalog.json` and `gamification.json` from the Flutter package
  /// [package] (which must declare them as assets).
  static Future<ContentPack> fromBundle(
    String package, {
    AssetBundle? bundle,
  }) async {
    final b = bundle ?? rootBundle;
    final cat = await b.loadString('packages/$package/catalog.json');
    final gam = await b.loadString('packages/$package/gamification.json');
    return ContentPack(
      gamification: _gam(gam),
      catalog: _cat(cat),
      resolver: BundleAssetResolver(package),
    );
  }

  /// Loads a pack from a folder on disk.
  static Future<ContentPack> fromDirectory(String path) async {
    final cat = await File(p.join(path, 'catalog.json')).readAsString();
    final gam = await File(p.join(path, 'gamification.json')).readAsString();
    return ContentPack(
      gamification: _gam(gam),
      catalog: _cat(cat),
      resolver: FileAssetResolver(path),
    );
  }

  static GamificationConfig _gam(String s) => GamificationConfig.fromJson(
    (jsonDecode(s) as Map).cast<String, Object?>(),
  );

  static ContentCatalog _cat(String s) =>
      ContentCatalog.fromJson((jsonDecode(s) as Map).cast<String, Object?>());

  /// Rules.
  final GamificationConfig gamification;

  /// Items and collections.
  final ContentCatalog catalog;

  /// Asset resolver.
  final AssetResolver resolver;
}

/// Starts the kit for a consumer app and exposes it through [PlayfulScope].
///
/// The database lives in the application support directory unless
/// [repository] or [databasePath] is given.
class PlayfulBootstrap extends StatefulWidget {
  /// Creates a bootstrap widget.
  const PlayfulBootstrap({
    super.key,
    required this.appId,
    required this.loadPack,
    required this.profileId,
    required this.profileName,
    required this.builder,
    this.repository,
    this.databasePath,
    this.preferences = const PlayfulPreferences(),
    this.renderers = const RendererRegistry(),
  });

  /// Snake-case id of the consumer app.
  final String appId;

  /// Loads the content pack.
  final Future<ContentPack> Function() loadPack;

  /// Local profile id to use (created on first run).
  final String profileId;

  /// Nickname for a newly created profile.
  final String profileName;

  /// Builds the app UI once the kit is ready.
  final WidgetBuilder builder;

  /// Optional storage override (tests).
  final PlayfulRepository? repository;

  /// Optional database file path.
  final String? databasePath;

  /// Comfort settings.
  final PlayfulPreferences preferences;

  /// Renderers.
  final RendererRegistry renderers;

  @override
  State<PlayfulBootstrap> createState() => _PlayfulBootstrapState();
}

class _Ready {
  _Ready(this.kit, this.pack);
  final PlayfulLearningKit kit;
  final ContentPack pack;
}

class _PlayfulBootstrapState extends State<PlayfulBootstrap> {
  late final Future<_Ready> _ready = _start();
  PlayfulLearningKit? _kit;

  Future<_Ready> _start() async {
    final pack = await widget.loadPack();
    PlayfulRepository repo;
    if (widget.repository != null) {
      repo = widget.repository!;
    } else {
      final path =
          widget.databasePath ??
          p.join(
            (await getApplicationSupportDirectory()).path,
            'playful_kit.db',
          );
      await Directory(p.dirname(path)).create(recursive: true);
      repo = SqliteRepository.open(path);
    }
    final kit = await PlayfulLearningKit.initialize(
      configuration: PlayfulConfiguration(
        appId: widget.appId,
        repository: repo,
        gamification: pack.gamification,
        catalog: pack.catalog,
      ),
    );
    _kit = kit;
    await kit.profiles.ensure(
      widget.profileId,
      displayName: widget.profileName,
    );
    return _Ready(kit, pack);
  }

  @override
  void dispose() {
    _kit?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<_Ready>(
    future: _ready,
    builder: (context, snap) {
      if (snap.hasError) {
        return Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              'Could not start: ${snap.error}',
              textAlign: TextAlign.center,
            ),
          ),
        );
      }
      if (!snap.hasData) {
        return const Center(child: CircularProgressIndicator());
      }
      final r = snap.data!;
      return PlayfulScope(
        kit: r.kit,
        profileId: widget.profileId,
        resolver: r.pack.resolver,
        renderers: widget.renderers,
        preferences: widget.preferences,
        child: Builder(builder: widget.builder),
      );
    },
  );
}
