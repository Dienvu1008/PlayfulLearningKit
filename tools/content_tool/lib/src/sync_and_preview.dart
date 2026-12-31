import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:playful_core/playful_core.dart';

import 'probe.dart';

/// Result of [syncAssetMetadata].
class SyncResult {
  /// Creates a result.
  const SyncResult(this.updated, this.missing);

  /// Asset ids whose metadata changed.
  final List<String> updated;

  /// Asset ids whose files are missing.
  final List<String> missing;
}

/// Rewrites sha256, bytes, width and height of every asset in the catalog from
/// the files on disk. Existing provenance and other fields are preserved.
SyncResult syncAssetMetadata(Directory dir) {
  final manifest = PackManifest.fromJson(
    (jsonDecode(
      File(p.join(dir.path, 'manifest.json')).readAsStringSync(),
    ) as Map).cast<String, Object?>(),
  );
  final file = File(p.join(dir.path, manifest.catalogFile));
  final json = (jsonDecode(file.readAsStringSync()) as Map)
      .cast<String, Object?>();
  final updated = <String>[];
  final missing = <String>[];
  for (final raw in (json['assets'] as List? ?? const [])) {
    final a = (raw as Map).cast<String, Object?>();
    final path = p.posix.normalize(a['path']! as String);
    if (path.startsWith('..') || p.posix.isAbsolute(path)) continue;
    final f = File(p.join(dir.path, path));
    if (!f.existsSync()) {
      missing.add(a['id']! as String);
      continue;
    }
    final bytes = Uint8List.fromList(f.readAsBytesSync());
    final info = probe(a['format']! as String, bytes);
    final next = <String, Object?>{
      'sha256': sha256.convert(bytes).toString(),
      'bytes': bytes.length,
      if (info.width != null) 'width': info.width,
      if (info.height != null) 'height': info.height,
    };
    var changed = false;
    for (final e in next.entries) {
      if (a[e.key] != e.value) {
        a[e.key] = e.value;
        changed = true;
      }
    }
    if (changed) updated.add(a['id']! as String);
  }
  if (updated.isNotEmpty) {
    file.writeAsStringSync(
      '${const JsonEncoder.withIndent('  ').convert(json)}\n',
    );
  }
  return SyncResult(updated, missing);
}

String _esc(String s) => const HtmlEscape(HtmlEscapeMode.attribute).convert(s);

/// Builds a static HTML contact sheet of the pack for visual review.
///
/// Images are referenced relative to the output file, so write it into the
/// pack directory or adjust [imageBase].
String buildPreviewHtml(ContentCatalog catalog, {String imageBase = ''}) {
  final b = StringBuffer()
    ..writeln('<!doctype html><meta charset="utf-8">')
    ..writeln('<title>${_esc(catalog.packId)} ${_esc(catalog.version)}</title>')
    ..writeln(
      '<style>body{font:14px system-ui;margin:24px;background:#f6f6fb}'
      'h2{margin-top:32px}.g{display:grid;grid-template-columns:repeat(auto-fill,minmax(150px,1fr));gap:12px}'
      '.c{background:#fff;border-radius:12px;padding:8px;text-align:center;box-shadow:0 1px 3px #0002}'
      '.c img{width:96px;height:96px;object-fit:contain}.m{color:#666;font-size:12px}</style>',
    )
    ..writeln(
      '<h1>${_esc(catalog.packId)} <small>${_esc(catalog.version)}</small></h1>',
    );
  String img(ItemDefinition i) {
    final a = catalog.asset(i.thumbnailAssetId ?? '');
    if (a == null || !['svg', 'png', 'webp', 'jpg'].contains(a.format)) {
      return '<div class="m">no 2D preview</div>';
    }
    return '<img src="${_esc('$imageBase${a.path}')}" alt="${_esc(i.name)}">';
  }

  for (final c in catalog.collections) {
    b.writeln('<h2>${_esc(c.name)}</h2><div class="g">');
    for (final id in c.itemIds) {
      final i = catalog.item(id);
      if (i == null) continue;
      b.writeln(
        '<div class="c">${img(i)}<div><b>${_esc(i.name)}</b></div>'
        '<div class="m">${_esc(i.id)}<br>${_esc(i.category)} / ${_esc(i.rarity)}</div></div>',
      );
    }
    b.writeln('</div>');
  }
  final inCollection = {for (final c in catalog.collections) ...c.itemIds};
  final rest = catalog.items
      .where((i) => !inCollection.contains(i.id))
      .toList();
  if (rest.isNotEmpty) {
    b.writeln('<h2>Other items</h2><div class="g">');
    for (final i in rest) {
      b.writeln(
        '<div class="c">${img(i)}<div><b>${_esc(i.name)}</b></div>'
        '<div class="m">${_esc(i.id)}</div></div>',
      );
    }
    b.writeln('</div>');
  }
  return b.toString();
}
