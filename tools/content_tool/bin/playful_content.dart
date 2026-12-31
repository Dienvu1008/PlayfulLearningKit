import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:playful_content_tool/playful_content_tool.dart';

const _usage = '''
playful_content: tooling for PlayfulLearningKit content packs

Usage:
  dart run playful_content validate <pack_dir> [--strict]
  dart run playful_content sync <pack_dir>
  dart run playful_content preview <pack_dir> [--out <file.html>]
  dart run playful_content inspect <model.glb>

validate   Check manifest, catalog, rules, asset files and provenance.
           Exit code 1 on errors. With --strict, warnings also fail.
sync       Rewrite sha256, bytes, width, height of every catalog asset.
preview    Write an HTML contact sheet (default: <pack_dir>/preview.html).
''';

Future<int> main(List<String> args) async {
  if (args.length < 2) {
    stderr.write(_usage);
    return 64;
  }
  final dir = Directory(args[1]);
  switch (args[0]) {
    case 'validate':
      final report = await const PackValidator().validate(dir);
      for (final d in report.diagnostics) {
        stdout.writeln(d);
      }
      final strict = args.contains('--strict');
      stdout.writeln(
        '${report.errors.length} error(s), '
        '${report.warnings.length} warning(s) in ${dir.path}',
      );
      return report.isValid && !(strict && report.warnings.isNotEmpty) ? 0 : 1;
    case 'inspect':
      final bytes = File(args[1]).readAsBytesSync();
      final report = args[1].toLowerCase().endsWith('.gltf')
          ? GlbInspector.inspectGltf(String.fromCharCodes(bytes))
          : GlbInspector.inspectGlb(bytes);
      stdout.writeln(report.summary());
      for (final p in report.problems) {
        stdout.writeln('ERROR $p');
      }
      return report.problems.isEmpty ? 0 : 1;
    case 'sync':
      final r = syncAssetMetadata(dir);
      stdout.writeln(
        'updated: ${r.updated.isEmpty ? 'none' : r.updated.join(', ')}',
      );
      if (r.missing.isNotEmpty) {
        stderr.writeln('missing files for: ${r.missing.join(', ')}');
        return 1;
      }
      return 0;
    case 'preview':
      final report = await const PackValidator().validate(dir);
      final catalog = report.catalog;
      if (catalog == null) {
        stderr.writeln('catalog could not be read; run validate');
        return 1;
      }
      final i = args.indexOf('--out');
      final out = i >= 0 && i + 1 < args.length
          ? args[i + 1]
          : p.join(dir.path, 'preview.html');
      final base = p.equals(p.dirname(p.absolute(out)), p.absolute(dir.path))
          ? ''
          : '${p.toUri(p.relative(dir.path, from: p.dirname(p.absolute(out)))).path}/';
      File(out).writeAsStringSync(buildPreviewHtml(catalog, imageBase: base));
      stdout.writeln('wrote $out');
      return 0;
    default:
      stderr.write(_usage);
      return 64;
  }
}
