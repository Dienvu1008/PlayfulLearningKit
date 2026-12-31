import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

/// What a GLB or glTF file contains, for budgets and previews.
class GlbReport {
  /// Creates a report.
  GlbReport({
    this.meshes = 0,
    this.nodes = 0,
    this.materials = 0,
    this.triangles = 0,
    this.vertices = 0,
    this.textures = const [],
    this.animations = const [],
    this.min,
    this.max,
    this.problems = const [],
    this.externalUris = const [],
  });

  /// Number of meshes.
  final int meshes;

  /// Number of nodes.
  final int nodes;

  /// Number of materials.
  final int materials;

  /// Triangles drawn by one instance of the default scene (instanced nodes
  /// count each time).
  final int triangles;

  /// Vertices of the meshes in the default scene, counted per instance.
  final int vertices;

  /// Largest side in pixels of each embedded texture (0 when unreadable).
  final List<int> textures;

  /// Animation clips with their length in seconds.
  final List<({String name, double seconds})> animations;

  /// Bounding box minimum of the default scene in model units.
  final List<double>? min;

  /// Bounding box maximum.
  final List<double>? max;

  /// Reasons the file is broken.
  final List<String> problems;

  /// External resources the file refers to (relative URIs).
  final List<String> externalUris;

  /// Size along each axis, or null when unknown.
  List<double>? get size =>
      min == null ? null : [for (var i = 0; i < 3; i++) max![i] - min![i]];

  /// Multi-line summary for the command line.
  String summary() {
    final s = size;
    return [
      'meshes: $meshes, nodes: $nodes, materials: $materials',
      'triangles: $triangles, vertices: $vertices',
      'textures: ${textures.isEmpty ? 'none' : textures.map((t) => '${t}px').join(', ')}',
      'animations: ${animations.isEmpty ? 'none' : animations.map((a) => '${a.name} (${a.seconds.toStringAsFixed(2)}s)').join(', ')}',
      if (s != null) 'size: ${s.map((v) => v.toStringAsFixed(2)).join(' x ')}',
      if (externalUris.isNotEmpty) 'external files: ${externalUris.join(', ')}',
    ].join('\n');
  }
}

/// Inspects glTF 2.0 data. Never throws; broken input yields problems.
class GlbInspector {
  /// Inspects a binary `.glb`.
  static GlbReport inspectGlb(Uint8List bytes) {
    if (bytes.length < 20) return GlbReport(problems: ['too short for GLB']);
    final d = ByteData.sublistView(bytes);
    if (d.getUint32(0, Endian.little) != 0x46546C67) {
      return GlbReport(problems: ['bad GLB magic']);
    }
    if (d.getUint32(4, Endian.little) != 2) {
      return GlbReport(problems: ['GLB version must be 2']);
    }
    if (d.getUint32(8, Endian.little) != bytes.length) {
      return GlbReport(
        problems: ['GLB length header does not match the file size'],
      );
    }
    String? jsonText;
    Uint8List? bin;
    var o = 12;
    while (o + 8 <= bytes.length) {
      final len = d.getUint32(o, Endian.little);
      final type = d.getUint32(o + 4, Endian.little);
      final start = o + 8;
      if (start + len > bytes.length) {
        return GlbReport(
          problems: ['GLB chunk at byte $o runs past the end of the file'],
        );
      }
      if (type == 0x4E4F534A) {
        jsonText = utf8.decode(
          bytes.sublist(start, start + len),
          allowMalformed: true,
        );
      } else if (type == 0x004E4942 && bin == null) {
        bin = Uint8List.sublistView(bytes, start, start + len);
      }
      o = start + len;
    }
    if (jsonText == null) return GlbReport(problems: ['GLB has no JSON chunk']);
    return _inspect(jsonText, bin);
  }

  /// Inspects a `.gltf` JSON file. Buffers given by URI cannot be read, so
  /// geometry statistics need an embedded or data-URI buffer.
  static GlbReport inspectGltf(String json) => _inspect(json, null);

  static GlbReport _inspect(String text, Uint8List? bin) {
    final Object? root;
    try {
      root = jsonDecode(text);
    } on FormatException catch (e) {
      return GlbReport(problems: ['glTF JSON is invalid: ${e.message}']);
    }
    if (root is! Map) {
      return GlbReport(problems: ['glTF root must be an object']);
    }
    final doc = root.cast<String, Object?>();
    final problems = <String>[];
    if ((doc['asset'] as Map?)?['version'] != '2.0') {
      problems.add('asset.version must be "2.0"');
    }
    List<Map<String, Object?>> list(String k) => [
      for (final e in (doc[k] as List? ?? const []))
        if (e is Map) e.cast<String, Object?>() else <String, Object?>{},
    ];
    final nodes = list('nodes');
    final meshes = list('meshes');
    final accessors = list('accessors');
    final views = list('bufferViews');
    final buffers = list('buffers');
    final images = list('images');
    final textures = list('textures');
    final materials = list('materials');
    final animations = list('animations');
    final external = <String>[];

    // Buffers and images that point to files.
    for (var i = 0; i < buffers.length; i++) {
      final uri = buffers[i]['uri'];
      if (uri is String && !uri.startsWith('data:')) external.add(uri);
      if (uri == null && bin == null && i == 0) {
        problems.add('buffer 0 has no data (GLB without BIN chunk)');
      }
    }
    for (final im in images) {
      final uri = im['uri'];
      if (uri is String && !uri.startsWith('data:')) external.add(uri);
    }

    // References.
    for (var i = 0; i < textures.length; i++) {
      final s = textures[i]['source'];
      if (s is int && (s < 0 || s >= images.length)) {
        problems.add('texture $i refers to missing image $s');
      }
    }
    void checkTex(Map<String, Object?>? t, String where) {
      final idx = t?['index'];
      if (idx is int && (idx < 0 || idx >= textures.length)) {
        problems.add('$where refers to missing texture $idx');
      }
    }

    for (var i = 0; i < materials.length; i++) {
      final m = materials[i];
      final pbr = m['pbrMetallicRoughness'] as Map?;
      checkTex(
        pbr?['baseColorTexture'] as Map<String, Object?>?,
        'material $i base color',
      );
      checkTex(
        m['normalTexture'] as Map<String, Object?>?,
        'material $i normal map',
      );
    }
    for (var i = 0; i < views.length; i++) {
      final b = views[i]['buffer'];
      final off = (views[i]['byteOffset'] as int?) ?? 0;
      final len = views[i]['byteLength'];
      if (b is! int || b < 0 || b >= buffers.length) {
        problems.add('bufferView $i refers to missing buffer');
      } else if (len is int &&
          buffers[b]['byteLength'] is int &&
          off + len > (buffers[b]['byteLength']! as int)) {
        problems.add('bufferView $i runs past the end of buffer $b');
      }
    }
    for (var i = 0; i < accessors.length; i++) {
      final v = accessors[i]['bufferView'];
      if (v is int && (v < 0 || v >= views.length)) {
        problems.add('accessor $i refers to missing bufferView $v');
      }
    }
    for (var m = 0; m < meshes.length; m++) {
      for (final p in (meshes[m]['primitives'] as List? ?? const [])) {
        final prim = (p as Map).cast<String, Object?>();
        final pos = (prim['attributes'] as Map?)?['POSITION'];
        if (pos is! int || pos < 0 || pos >= accessors.length) {
          problems.add(
            'mesh $m has a primitive without a valid POSITION accessor',
          );
        }
        final mat = prim['material'];
        if (mat is int && (mat < 0 || mat >= materials.length)) {
          problems.add('mesh $m refers to missing material $mat');
        }
      }
    }
    final clips = <({String name, double seconds})>[];
    for (var a = 0; a < animations.length; a++) {
      final name = (animations[a]['name'] as String?) ?? 'animation_$a';
      final samplers = (animations[a]['samplers'] as List? ?? const []);
      var seconds = 0.0;
      for (final c in (animations[a]['channels'] as List? ?? const [])) {
        final ch = (c as Map).cast<String, Object?>();
        final node = (ch['target'] as Map?)?['node'];
        if (node is! int || node < 0 || node >= nodes.length) {
          problems.add('animation "$name" targets missing node $node');
        }
        final si = ch['sampler'];
        if (si is! int || si < 0 || si >= samplers.length) {
          problems.add('animation "$name" uses missing sampler $si');
          continue;
        }
        final s = (samplers[si] as Map).cast<String, Object?>();
        for (final k in ['input', 'output']) {
          final ai = s[k];
          if (ai is! int || ai < 0 || ai >= accessors.length) {
            problems.add(
              'animation "$name" sampler $si has no valid $k accessor',
            );
          }
        }
        final inp = s['input'];
        if (inp is int && inp >= 0 && inp < accessors.length) {
          final mx = accessors[inp]['max'];
          if (mx is List && mx.isNotEmpty && mx.first is num) {
            seconds = math.max(seconds, (mx.first as num).toDouble());
          }
        }
      }
      clips.add((name: name, seconds: seconds));
    }

    // Texture sizes from embedded PNG/JPEG data.
    final sizes = <int>[];
    for (final im in images) {
      var side = 0;
      final v = im['bufferView'];
      if (bin != null && v is int && v >= 0 && v < views.length) {
        final off = (views[v]['byteOffset'] as int?) ?? 0;
        final len = (views[v]['byteLength'] as int?) ?? 0;
        if (off + len <= bin.length) {
          side = _imageSide(Uint8List.sublistView(bin, off, off + len));
        }
      }
      sizes.add(side);
    }

    // Default scene: triangles, vertices and world bounds.
    var triangles = 0, vertices = 0;
    List<double>? mn, mx;
    final scenes = list('scenes');
    final sceneIdx = (doc['scene'] as int?) ?? 0;
    final roots = <int>[
      if (scenes.isNotEmpty && sceneIdx < scenes.length)
        for (final n in (scenes[sceneIdx]['nodes'] as List? ?? const []))
          n as int
      else
        for (var i = 0; i < nodes.length; i++) i,
    ];
    final visiting = <int>{};
    void walk(int n, List<double> parent) {
      if (n < 0 || n >= nodes.length || !visiting.add(n)) {
        if (n >= 0 && n < nodes.length) {
          problems.add('node $n is part of a cycle');
        }
        return;
      }
      final node = nodes[n];
      final m = _mul(parent, _local(node));
      final mi = node['mesh'];
      if (mi is int && mi >= 0 && mi < meshes.length) {
        for (final p in (meshes[mi]['primitives'] as List? ?? const [])) {
          final prim = (p as Map).cast<String, Object?>();
          final pos = (prim['attributes'] as Map?)?['POSITION'];
          if (pos is! int || pos < 0 || pos >= accessors.length) continue;
          final cnt = (accessors[pos]['count'] as int?) ?? 0;
          vertices += cnt;
          final ind = prim['indices'];
          final mode = (prim['mode'] as int?) ?? 4;
          final n = ind is int && ind >= 0 && ind < accessors.length
              ? (accessors[ind]['count'] as int?) ?? 0
              : cnt;
          triangles += switch (mode) {
            4 => n ~/ 3,
            5 || 6 => math.max(0, n - 2),
            _ => 0,
          };
          final amin = accessors[pos]['min'], amax = accessors[pos]['max'];
          if (amin is List &&
              amax is List &&
              amin.length == 3 &&
              amax.length == 3) {
            for (var c = 0; c < 8; c++) {
              final p3 = [
                (c & 1 == 0 ? amin[0] : amax[0]) as num,
                (c & 2 == 0 ? amin[1] : amax[1]) as num,
                (c & 4 == 0 ? amin[2] : amax[2]) as num,
              ];
              final w = _apply(m, p3.map((e) => e.toDouble()).toList());
              mn = mn == null
                  ? w
                  : [for (var i = 0; i < 3; i++) math.min(mn![i], w[i])];
              mx = mx == null
                  ? w
                  : [for (var i = 0; i < 3; i++) math.max(mx![i], w[i])];
            }
          }
        }
      }
      for (final c in (node['children'] as List? ?? const [])) {
        if (c is int) walk(c, m);
      }
      visiting.remove(n);
    }

    for (final r in roots) {
      walk(r, _identity);
    }

    return GlbReport(
      meshes: meshes.length,
      nodes: nodes.length,
      materials: materials.length,
      triangles: triangles,
      vertices: vertices,
      textures: sizes,
      animations: clips,
      min: mn,
      max: mx,
      problems: problems,
      externalUris: external,
    );
  }

  static int _imageSide(Uint8List b) {
    if (b.length > 24 && b[0] == 0x89 && b[1] == 0x50) {
      final d = ByteData.sublistView(b);
      return math.max(d.getUint32(16), d.getUint32(20));
    }
    if (b.length > 4 && b[0] == 0xFF && b[1] == 0xD8) {
      var o = 2;
      final d = ByteData.sublistView(b);
      while (o + 9 < b.length) {
        if (b[o] != 0xFF) {
          o++;
          continue;
        }
        final m = b[o + 1];
        if (m >= 0xC0 && m <= 0xCF && m != 0xC4 && m != 0xC8 && m != 0xCC) {
          return math.max(d.getUint16(o + 5), d.getUint16(o + 7));
        }
        o += (m == 0xD8 || m == 0x01 || (m >= 0xD0 && m <= 0xD7))
            ? 2
            : 2 + d.getUint16(o + 2);
      }
    }
    return 0;
  }

  static const _identity = <double>[
    1,
    0,
    0,
    0,
    0,
    1,
    0,
    0,
    0,
    0,
    1,
    0,
    0,
    0,
    0,
    1,
  ];

  static List<double> _local(Map<String, Object?> n) {
    final m = n['matrix'];
    if (m is List && m.length == 16) {
      return [for (final v in m) (v as num).toDouble()];
    }
    List<double> v(String k, List<double> d) {
      final x = n[k];
      return x is List && x.length == d.length
          ? [for (final e in x) (e as num).toDouble()]
          : d;
    }

    final t = v('translation', [0, 0, 0]);
    final r = v('rotation', [0, 0, 0, 1]);
    final s = v('scale', [1, 1, 1]);
    final [x, y, z, w] = r;
    return [
      (1 - 2 * (y * y + z * z)) * s[0],
      (2 * (x * y + z * w)) * s[0],
      (2 * (x * z - y * w)) * s[0],
      0,
      (2 * (x * y - z * w)) * s[1],
      (1 - 2 * (x * x + z * z)) * s[1],
      (2 * (y * z + x * w)) * s[1],
      0,
      (2 * (x * z + y * w)) * s[2],
      (2 * (y * z - x * w)) * s[2],
      (1 - 2 * (x * x + y * y)) * s[2],
      0,
      t[0],
      t[1],
      t[2],
      1,
    ];
  }

  static List<double> _mul(List<double> a, List<double> b) {
    final o = List<double>.filled(16, 0);
    for (var c = 0; c < 4; c++) {
      for (var r = 0; r < 4; r++) {
        var s = 0.0;
        for (var k = 0; k < 4; k++) {
          s += a[k * 4 + r] * b[c * 4 + k];
        }
        o[c * 4 + r] = s;
      }
    }
    return o;
  }

  static List<double> _apply(List<double> m, List<double> p) => [
    m[0] * p[0] + m[4] * p[1] + m[8] * p[2] + m[12],
    m[1] * p[0] + m[5] * p[1] + m[9] * p[2] + m[13],
    m[2] * p[0] + m[6] * p[1] + m[10] * p[2] + m[14],
  ];
}
