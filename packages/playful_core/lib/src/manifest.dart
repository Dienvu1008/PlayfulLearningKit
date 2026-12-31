import 'json_reader.dart';

/// Size limits per asset format, in bytes. Packs may override them.
class AssetBudgets {
  /// Creates budgets.
  const AssetBudgets({
    this.svgBytes = 100 * 1024,
    this.rasterBytes = 512 * 1024,
    this.glbBytes = 5 * 1024 * 1024,
    this.maxRasterPixels = 2048,
    this.glbTriangles = 20000,
    this.glbTexturePixels = 1024,
  });

  /// Parses budgets; absent keys keep defaults.
  factory AssetBudgets.fromJson(JsonReader r) => AssetBudgets(
    svgBytes: r.optInt('svg_bytes', 100 * 1024),
    rasterBytes: r.optInt('raster_bytes', 512 * 1024),
    glbBytes: r.optInt('glb_bytes', 5 * 1024 * 1024),
    maxRasterPixels: r.optInt('max_raster_pixels', 2048),
    glbTriangles: r.optInt('glb_triangles', 20000),
    glbTexturePixels: r.optInt('glb_texture_pixels', 1024),
  );

  /// Maximum SVG file size.
  final int svgBytes;

  /// Maximum PNG, WebP or JPEG file size.
  final int rasterBytes;

  /// Maximum GLB or glTF file size.
  final int glbBytes;

  /// Maximum width or height of raster images.
  final int maxRasterPixels;

  /// Maximum triangles in a 3D model's default scene.
  final int glbTriangles;

  /// Maximum side length of a texture inside a 3D model.
  final int glbTexturePixels;

  /// Limit for a given asset [format].
  int limitFor(String format) => switch (format) {
    'svg' => svgBytes,
    'glb' || 'gltf' => glbBytes,
    _ => rasterBytes,
  };

  /// JSON form.
  Map<String, Object?> toJson() => {
    'svg_bytes': svgBytes,
    'raster_bytes': rasterBytes,
    'glb_bytes': glbBytes,
    'max_raster_pixels': maxRasterPixels,
    'glb_triangles': glbTriangles,
    'glb_texture_pixels': glbTexturePixels,
  };
}

/// `manifest.json` at the root of a content pack folder.
class PackManifest {
  /// Creates a manifest.
  const PackManifest({
    required this.packId,
    required this.version,
    required this.name,
    this.description = '',
    this.catalogFile = 'catalog.json',
    this.gamificationFile = 'gamification.json',
    this.minKitApi = 1,
    this.budgets = const AssetBudgets(),
    this.schemaVersion = currentSchemaVersion,
  });

  /// Parses a manifest. Throws [ConfigException] with the field path.
  factory PackManifest.fromJson(Map<String, Object?> json) {
    final r = JsonReader(json, 'manifest');
    final v = r.integer('schema_version');
    if (v != currentSchemaVersion) {
      throw ConfigException(
        'manifest.schema_version',
        'unsupported version $v',
      );
    }
    final version = r.string('version');
    if (!_semver.hasMatch(version)) {
      throw ConfigException(
        'manifest.version',
        'must be a semantic version like 1.2.3',
      );
    }
    final packId = r.string('pack_id');
    if (!_idPattern.hasMatch(packId)) {
      throw ConfigException(
        'manifest.pack_id',
        'must be snake_case, 2-64 chars',
      );
    }
    String file(String key, String fallback) {
      final f = r.optString(key) ?? fallback;
      if (f.contains('..') || f.startsWith('/') || f.contains('\\')) {
        throw ConfigException('manifest.$key', 'must be a relative path');
      }
      return f;
    }

    final b = r.object('budgets');
    return PackManifest(
      schemaVersion: v,
      packId: packId,
      version: version,
      name: r.string('name'),
      description: r.optString('description') ?? '',
      catalogFile: file('catalog', 'catalog.json'),
      gamificationFile: file('gamification', 'gamification.json'),
      minKitApi: r.optInt('min_kit_api', 1),
      budgets: b == null ? const AssetBudgets() : AssetBudgets.fromJson(b),
    );
  }

  /// Latest manifest schema version.
  static const currentSchemaVersion = 1;

  static final _semver = RegExp(r'^\d+\.\d+\.\d+(-[0-9A-Za-z.-]+)?$');
  static final _idPattern = RegExp(r'^[a-z][a-z0-9_]{1,63}$');

  /// Schema version.
  final int schemaVersion;

  /// Pack identifier. Must match the catalog's `pack_id`.
  final String packId;

  /// Semantic version. Must match the catalog's `version`.
  final String version;

  /// Display name.
  final String name;

  /// Description.
  final String description;

  /// Catalog file, relative to the pack root.
  final String catalogFile;

  /// Gamification rules file, relative to the pack root.
  final String gamificationFile;

  /// Lowest `PlayfulLearningKit.apiVersion` the pack needs.
  final int minKitApi;

  /// Size limits.
  final AssetBudgets budgets;

  /// JSON form.
  Map<String, Object?> toJson() => {
    'schema_version': schemaVersion,
    'pack_id': packId,
    'version': version,
    'name': name,
    'description': description,
    'catalog': catalogFile,
    'gamification': gamificationFile,
    'min_kit_api': minKitApi,
    'budgets': budgets.toJson(),
  };
}
