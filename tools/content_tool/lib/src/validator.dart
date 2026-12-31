import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:playful_core/playful_core.dart';

import 'glb.dart';
import 'probe.dart';

/// Severity of a [Diagnostic].
enum Severity {
  /// The pack must not ship.
  error,

  /// Worth fixing but not blocking.
  warning,
}

/// One validation finding.
class Diagnostic {
  /// Creates a finding.
  const Diagnostic(this.severity, this.code, this.message, [this.location]);

  /// Error or warning.
  final Severity severity;

  /// Stable code such as `asset.missing_file`.
  final String code;

  /// Human readable explanation.
  final String message;

  /// File or JSON path.
  final String? location;

  @override
  String toString() =>
      '${severity == Severity.error ? 'ERROR' : 'warn '} [$code]'
      '${location == null ? '' : ' $location:'} $message';
}

/// All findings for one pack.
class ValidationReport {
  /// Creates a report.
  ValidationReport(this.diagnostics, {this.manifest, this.catalog});

  /// Findings in discovery order.
  final List<Diagnostic> diagnostics;

  /// Parsed manifest when it was readable.
  final PackManifest? manifest;

  /// Parsed catalog when it was readable.
  final ContentCatalog? catalog;

  /// Errors only.
  List<Diagnostic> get errors =>
      diagnostics.where((d) => d.severity == Severity.error).toList();

  /// Warnings only.
  List<Diagnostic> get warnings =>
      diagnostics.where((d) => d.severity == Severity.warning).toList();

  /// True when there are no errors.
  bool get isValid => errors.isEmpty;

  /// Whether a finding with [code] exists.
  bool has(String code) => diagnostics.any((d) => d.code == code);
}

/// Validates a content pack directory.
///
/// Finds problems that would otherwise appear as blank images or startup
/// failures in a consumer app. Safe to run in CI.
class PackValidator {
  /// Creates a validator.
  const PackValidator({this.requireProvenance = true});

  /// Whether every asset needs creator, source and license.
  final bool requireProvenance;

  static const _knownRarities = ['common', 'uncommon', 'rare', 'special'];
  static const _extensions = {
    'svg': ['.svg'],
    'png': ['.png'],
    'webp': ['.webp'],
    'jpg': ['.jpg', '.jpeg'],
    'glb': ['.glb'],
    'gltf': ['.gltf'],
  };

  /// Validates the pack in [dir].
  Future<ValidationReport> validate(Directory dir) async {
    final out = <Diagnostic>[];
    void err(String code, String msg, [String? loc]) =>
        out.add(Diagnostic(Severity.error, code, msg, loc));
    void warn(String code, String msg, [String? loc]) =>
        out.add(Diagnostic(Severity.warning, code, msg, loc));

    if (!dir.existsSync()) {
      err('pack.missing', 'directory does not exist', dir.path);
      return ValidationReport(out);
    }

    final manifest = _readJson<PackManifest>(
      dir,
      'manifest.json',
      PackManifest.fromJson,
      err,
      'manifest',
    );
    if (manifest == null) return ValidationReport(out);
    if (manifest.minKitApi > 1) {
      err(
        'manifest.kit_api',
        'pack needs kit API ${manifest.minKitApi}, this tool supports 1',
      );
    }

    final catalog = _readJson<ContentCatalog>(
      dir,
      manifest.catalogFile,
      ContentCatalog.fromJson,
      err,
      'catalog',
    );
    if (catalog != null) {
      if (catalog.packId != manifest.packId) {
        err(
          'catalog.pack_id',
          'catalog pack_id "${catalog.packId}" differs from manifest "${manifest.packId}"',
          manifest.catalogFile,
        );
      }
      if (catalog.version != manifest.version) {
        err(
          'catalog.version',
          'catalog version "${catalog.version}" differs from manifest "${manifest.version}"',
          manifest.catalogFile,
        );
      }
      for (final problem in catalog.validate()) {
        err('catalog.reference', problem, manifest.catalogFile);
      }
    }

    final gamification = _readJson<GamificationConfig>(
      dir,
      manifest.gamificationFile,
      GamificationConfig.fromJson,
      err,
      'rules',
    );
    if (gamification != null && catalog != null) {
      for (final problem in gamification.validate(catalog)) {
        err('rules.reference', problem, manifest.gamificationFile);
      }
    }

    if (catalog != null) {
      _checkItems(catalog, warn);
      await _checkAssets(dir, manifest, catalog, err, warn);
    }
    return ValidationReport(out, manifest: manifest, catalog: catalog);
  }

  T? _readJson<T>(
    Directory dir,
    String file,
    T Function(Map<String, Object?>) parse,
    void Function(String, String, [String?]) err,
    String what,
  ) {
    final f = File(p.join(dir.path, file));
    if (!f.existsSync()) {
      err('$what.missing_file', 'file not found', file);
      return null;
    }
    try {
      final j = jsonDecode(f.readAsStringSync());
      if (j is! Map) {
        err('$what.invalid', 'top level must be a JSON object', file);
        return null;
      }
      return parse(j.cast<String, Object?>());
    } on ConfigException catch (e) {
      err('$what.invalid', e.message, '$file ${e.path}');
    } on FormatException catch (e) {
      err('$what.invalid_json', e.message, file);
    }
    return null;
  }

  void _checkItems(
    ContentCatalog catalog,
    void Function(String, String, [String?]) warn,
  ) {
    for (final i in catalog.items) {
      if (!_knownRarities.contains(i.rarity)) {
        warn(
          'item.rarity',
          'rarity "${i.rarity}" is not one of ${_knownRarities.join(', ')}',
          i.id,
        );
      }
      if (i.thumbnailAssetId == null) {
        warn('item.no_thumbnail', 'item has no thumbnail', i.id);
      }
      if (i.description.isEmpty) {
        warn('item.no_description', 'item has no description', i.id);
      }
    }
  }

  Future<void> _checkAssets(
    Directory dir,
    PackManifest manifest,
    ContentCatalog catalog,
    void Function(String, String, [String?]) err,
    void Function(String, String, [String?]) warn,
  ) async {
    final referenced = <String>{};
    for (final a in catalog.assets) {
      final loc = '${a.id} (${a.path})';
      final normalized = p.posix.normalize(a.path);
      if (a.path.contains('\\') ||
          p.posix.isAbsolute(a.path) ||
          normalized.startsWith('..') ||
          RegExp(r'^[A-Za-z]:').hasMatch(a.path)) {
        err(
          'asset.bad_path',
          'path must be relative and stay inside the pack',
          loc,
        );
        continue;
      }
      referenced.add(normalized);
      final ext = p.extension(a.path).toLowerCase();
      if (!(_extensions[a.format] ?? const []).contains(ext)) {
        err(
          'asset.extension',
          'extension "$ext" does not match format "${a.format}"',
          loc,
        );
      }
      final file = File(p.join(dir.path, normalized));
      if (!file.existsSync()) {
        err('asset.missing_file', 'file not found', loc);
        continue;
      }
      final bytes = Uint8List.fromList(file.readAsBytesSync());
      final limit = manifest.budgets.limitFor(a.format);
      if (bytes.length > limit) {
        err(
          'asset.too_large',
          '${bytes.length} bytes exceeds the ${a.format} budget of $limit',
          loc,
        );
      }
      if (a.sha256 != null && a.sha256 != sha256.convert(bytes).toString()) {
        err(
          'asset.hash_mismatch',
          'sha256 differs from the catalog. Run "sync" if the file change is intended',
          loc,
        );
      }
      if (a.bytes != null && a.bytes != bytes.length) {
        err(
          'asset.size_mismatch',
          'catalog says ${a.bytes} bytes, file has ${bytes.length}',
          loc,
        );
      }
      final info = probe(a.format, bytes);
      for (final prob in info.problems) {
        err('asset.corrupt', prob, loc);
      }
      if (info.problems.isEmpty) {
        if (a.width != null && info.width != null && a.width != info.width ||
            a.height != null &&
                info.height != null &&
                a.height != info.height) {
          err(
            'asset.dimension_mismatch',
            'catalog says ${a.width}x${a.height}, file is ${info.width}x${info.height}',
            loc,
          );
        }
        final isRaster = const ['png', 'webp', 'jpg'].contains(a.format);
        final max = manifest.budgets.maxRasterPixels;
        if (isRaster && ((info.width ?? 0) > max || (info.height ?? 0) > max)) {
          err(
            'asset.too_many_pixels',
            '${info.width}x${info.height} exceeds $max pixels on a side',
            loc,
          );
        }
      }
      if (info.problems.isEmpty && (a.format == 'glb' || a.format == 'gltf')) {
        final r = a.format == 'glb'
            ? GlbInspector.inspectGlb(bytes)
            : GlbInspector.inspectGltf(
                utf8.decode(bytes, allowMalformed: true),
              );
        for (final prob in r.problems) {
          err('asset.model_invalid', prob, loc);
        }
        if (r.triangles > manifest.budgets.glbTriangles) {
          err(
            'asset.model_triangles',
            '${r.triangles} triangles exceed the budget of ${manifest.budgets.glbTriangles}',
            loc,
          );
        }
        for (final side in r.textures) {
          if (side > manifest.budgets.glbTexturePixels) {
            err(
              'asset.model_texture',
              'a ${side}px texture exceeds the budget of ${manifest.budgets.glbTexturePixels}px',
              loc,
            );
          }
        }
        for (final uri in r.externalUris) {
          final ref = File(
            p.join(p.dirname(file.path), Uri.decodeComponent(uri)),
          );
          if (!ref.existsSync()) {
            err(
              'asset.model_missing_resource',
              'refers to missing file "$uri"',
              loc,
            );
          }
        }
      }
      final prov = a.provenance;
      if (prov == null) {
        if (requireProvenance) {
          err(
            'asset.no_provenance',
            'creator, source and license are required',
            loc,
          );
        }
      } else if (prov.license.toLowerCase().contains('pending')) {
        warn(
          'asset.license_pending',
          'license is "${prov.license}"; an owner decision is needed before release',
          loc,
        );
      }
    }

    final used = <String>{
      for (final i in catalog.items) ...[
        if (i.thumbnailAssetId != null) i.thumbnailAssetId!,
        ...i.assetIds,
      ],
      for (final c in catalog.collections)
        if (c.thumbnailAssetId != null) c.thumbnailAssetId!,
      for (final c in catalog.characters) ...[
        c.baseAssetId,
        if (c.previewAssetId != null) c.previewAssetId!,
      ],
    };
    for (final a in catalog.assets) {
      if (!used.contains(a.id)) {
        warn(
          'asset.unused',
          'asset is not used by any item or collection',
          a.id,
        );
      }
    }

    // Files on disk that the catalog does not know about.
    final assetsDir = Directory(p.join(dir.path, 'assets'));
    if (assetsDir.existsSync()) {
      for (final e in assetsDir.listSync(recursive: true).whereType<File>()) {
        final rel = p.posix.joinAll(
          p.split(p.relative(e.path, from: dir.path)),
        );
        if (!referenced.contains(rel)) {
          warn('asset.orphan_file', 'file is not listed in the catalog', rel);
        }
      }
    }
  }
}
