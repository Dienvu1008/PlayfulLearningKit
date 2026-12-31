import 'dart:convert';
import 'dart:typed_data';

import 'package:xml/xml.dart';

/// Result of inspecting an asset file.
class ProbeResult {
  /// Creates a result. [problems] empty means the file looks valid.
  const ProbeResult({this.width, this.height, this.problems = const []});

  /// Pixel width when known.
  final int? width;

  /// Pixel height when known.
  final int? height;

  /// Reasons the file is invalid.
  final List<String> problems;
}

/// Inspects bytes of an asset of [format]. Never throws.
ProbeResult probe(String format, Uint8List bytes) {
  try {
    return switch (format) {
      'png' => _png(bytes),
      'jpg' => _jpeg(bytes),
      'webp' => _webp(bytes),
      'svg' => _svg(bytes),
      'glb' => _glb(bytes),
      'gltf' => _gltf(bytes),
      _ => ProbeResult(problems: ['unsupported format "$format"']),
    };
  } catch (e) {
    return ProbeResult(problems: ['could not be read: $e']);
  }
}

ProbeResult _png(Uint8List b) {
  const sig = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A];
  if (b.length < 33 || !_startsWith(b, sig)) {
    return const ProbeResult(problems: ['not a PNG file (bad signature)']);
  }
  final d = ByteData.sublistView(b);
  if (String.fromCharCodes(b.sublist(12, 16)) != 'IHDR') {
    return const ProbeResult(problems: ['PNG has no IHDR header']);
  }
  final w = d.getUint32(16), h = d.getUint32(20);
  final problems = <String>[];
  if (w == 0 || h == 0) {
    problems.add('PNG has zero size');
  }
  // Walk the chunks to detect truncation: the file must end with IEND.
  var o = 8;
  var sawIend = false;
  while (o + 12 <= b.length) {
    final len = d.getUint32(o);
    final type = String.fromCharCodes(b.sublist(o + 4, o + 8));
    o += 12 + len;
    if (type == 'IEND') {
      sawIend = true;
      break;
    }
  }
  if (!sawIend || o > b.length) problems.add('PNG is truncated (no IEND)');
  return ProbeResult(width: w, height: h, problems: problems);
}

ProbeResult _jpeg(Uint8List b) {
  if (b.length < 4 || b[0] != 0xFF || b[1] != 0xD8) {
    return const ProbeResult(problems: ['not a JPEG file (bad signature)']);
  }
  var o = 2;
  while (o + 9 < b.length) {
    if (b[o] != 0xFF) {
      o++;
      continue;
    }
    final m = b[o + 1];
    if (m >= 0xC0 && m <= 0xCF && m != 0xC4 && m != 0xC8 && m != 0xCC) {
      final d = ByteData.sublistView(b);
      return ProbeResult(height: d.getUint16(o + 5), width: d.getUint16(o + 7));
    }
    if (m == 0xD8 || (m >= 0xD0 && m <= 0xD7) || m == 0x01) {
      o += 2;
    } else {
      o += 2 + ByteData.sublistView(b).getUint16(o + 2);
    }
  }
  return const ProbeResult(problems: ['JPEG has no frame header']);
}

ProbeResult _webp(Uint8List b) {
  if (b.length < 30 ||
      String.fromCharCodes(b.sublist(0, 4)) != 'RIFF' ||
      String.fromCharCodes(b.sublist(8, 12)) != 'WEBP') {
    return const ProbeResult(problems: ['not a WebP file (bad header)']);
  }
  final kind = String.fromCharCodes(b.sublist(12, 16));
  int u16(int o) => b[o] | b[o + 1] << 8;
  int u24(int o) => b[o] | b[o + 1] << 8 | b[o + 2] << 16;
  switch (kind) {
    case 'VP8X':
      return ProbeResult(width: u24(24) + 1, height: u24(27) + 1);
    case 'VP8L':
      final bits = b[21] | b[22] << 8 | b[23] << 16 | b[24] << 24;
      return ProbeResult(
        width: (bits & 0x3FFF) + 1,
        height: ((bits >> 14) & 0x3FFF) + 1,
      );
    case 'VP8 ':
      return ProbeResult(width: u16(26) & 0x3FFF, height: u16(28) & 0x3FFF);
  }
  return ProbeResult(problems: ['unknown WebP chunk "$kind"']);
}

ProbeResult _svg(Uint8List b) {
  final XmlDocument doc;
  try {
    doc = XmlDocument.parse(utf8.decode(b));
  } on XmlException catch (e) {
    return ProbeResult(problems: ['invalid XML: ${e.message}']);
  } on FormatException {
    return const ProbeResult(problems: ['not valid UTF-8']);
  }
  final root = doc.rootElement;
  final problems = <String>[];
  if (root.name.local != 'svg') {
    problems.add('root element is <${root.name.local}>, expected <svg>');
  }
  for (final e in doc.descendantElements) {
    final n = e.name.local.toLowerCase();
    if (n == 'script' || n == 'foreignobject') {
      problems.add('contains forbidden <${e.name.local}>');
    }
    for (final a in e.attributes) {
      final an = a.name.local.toLowerCase();
      if (an.startsWith('on')) {
        problems.add('contains event handler "${a.name.local}"');
      }
      if (an == 'href' &&
          !a.value.startsWith('#') &&
          !a.value.startsWith('data:image/')) {
        problems.add('references external resource "${a.value}"');
      }
    }
  }
  double? num(String? s) => s == null
      ? null
      : double.tryParse(
          RegExp(r'^[0-9.]+').firstMatch(s.trim())?.group(0) ?? '',
        );
  var w = num(root.getAttribute('width'));
  var h = num(root.getAttribute('height'));
  final vb = root.getAttribute('viewBox')?.split(RegExp(r'[\s,]+'));
  if (vb != null && vb.length == 4) {
    w ??= double.tryParse(vb[2]);
    h ??= double.tryParse(vb[3]);
  } else if (w == null || h == null) {
    problems.add('has neither viewBox nor width and height');
  }
  return ProbeResult(width: w?.round(), height: h?.round(), problems: problems);
}

ProbeResult _glb(Uint8List b) {
  if (b.length < 20) return const ProbeResult(problems: ['too short for GLB']);
  final d = ByteData.sublistView(b);
  if (d.getUint32(0, Endian.little) != 0x46546C67) {
    return const ProbeResult(problems: ['not a GLB file (bad magic)']);
  }
  if (d.getUint32(4, Endian.little) != 2) {
    return const ProbeResult(problems: ['unsupported GLB version (need 2)']);
  }
  if (d.getUint32(8, Endian.little) != b.length) {
    return const ProbeResult(
      problems: ['GLB length header does not match file size'],
    );
  }
  final jsonLen = d.getUint32(12, Endian.little);
  if (d.getUint32(16, Endian.little) != 0x4E4F534A || 20 + jsonLen > b.length) {
    return const ProbeResult(problems: ['GLB first chunk is not valid JSON']);
  }
  return _gltfJson(utf8.decode(b.sublist(20, 20 + jsonLen)), embedded: true);
}

ProbeResult _gltf(Uint8List b) => _gltfJson(utf8.decode(b), embedded: false);

ProbeResult _gltfJson(String text, {required bool embedded}) {
  final Object? j;
  try {
    j = jsonDecode(text);
  } on FormatException catch (e) {
    return ProbeResult(problems: ['glTF JSON is invalid: ${e.message}']);
  }
  if (j is! Map || (j['asset'] as Map?)?['version'] != '2.0') {
    return const ProbeResult(problems: ['glTF asset.version must be "2.0"']);
  }
  final problems = <String>[];
  if (((j['meshes'] as List?) ?? const []).isEmpty) {
    problems.add('glTF has no meshes');
  }
  return ProbeResult(problems: problems);
}

bool _startsWith(Uint8List b, List<int> sig) {
  for (var i = 0; i < sig.length; i++) {
    if (b[i] != sig[i]) return false;
  }
  return true;
}
