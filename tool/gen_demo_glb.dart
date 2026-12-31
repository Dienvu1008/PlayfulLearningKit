// Generates the original demo 3D model "Bolt (blocks)" as a binary glTF 2.0.
// Run from the repository root:  dart tool/gen_demo_glb.dart
//
// The model is built from unit cubes (scaled by nodes) in four materials, with
// two animation clips: "wave" (right arm) and "nod" (head). No external data.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

void main() {
  final bin = BytesBuilder();
  final views = <Map<String, Object?>>[];
  final accessors = <Map<String, Object?>>[];

  int addView(Uint8List data, {int? target}) {
    while (bin.length % 4 != 0) {
      bin.addByte(0);
    }
    views.add({
      'buffer': 0,
      'byteOffset': bin.length,
      'byteLength': data.length,
      'target': ?target,
    });
    bin.add(data);
    return views.length - 1;
  }

  int addAccessor(
    int view,
    int componentType,
    int count,
    String type, {
    List<num>? min,
    List<num>? max,
  }) {
    accessors.add({
      'bufferView': view,
      'componentType': componentType,
      'count': count,
      'type': type,
      'min': ?min,
      'max': ?max,
    });
    return accessors.length - 1;
  }

  // Unit cube, 24 vertices (4 per face) so normals are flat.
  final faces = <(List<double>, List<List<double>>)>[
    (
      [0, 0, 1],
      [
        [-.5, -.5, .5],
        [.5, -.5, .5],
        [.5, .5, .5],
        [-.5, .5, .5],
      ],
    ),
    (
      [0, 0, -1],
      [
        [.5, -.5, -.5],
        [-.5, -.5, -.5],
        [-.5, .5, -.5],
        [.5, .5, -.5],
      ],
    ),
    (
      [1, 0, 0],
      [
        [.5, -.5, .5],
        [.5, -.5, -.5],
        [.5, .5, -.5],
        [.5, .5, .5],
      ],
    ),
    (
      [-1, 0, 0],
      [
        [-.5, -.5, -.5],
        [-.5, -.5, .5],
        [-.5, .5, .5],
        [-.5, .5, -.5],
      ],
    ),
    (
      [0, 1, 0],
      [
        [-.5, .5, .5],
        [.5, .5, .5],
        [.5, .5, -.5],
        [-.5, .5, -.5],
      ],
    ),
    (
      [0, -1, 0],
      [
        [-.5, -.5, -.5],
        [.5, -.5, -.5],
        [.5, -.5, .5],
        [-.5, -.5, .5],
      ],
    ),
  ];
  final pos = <double>[], nor = <double>[];
  final idx = <int>[];
  for (final f in faces) {
    final base = pos.length ~/ 3;
    for (final v in f.$2) {
      pos.addAll(v);
      nor.addAll(f.$1);
    }
    idx.addAll([base, base + 1, base + 2, base, base + 2, base + 3]);
  }
  final posView = addView(
    Float32List.fromList(pos).buffer.asUint8List(),
    target: 34962,
  );
  final norView = addView(
    Float32List.fromList(nor).buffer.asUint8List(),
    target: 34962,
  );
  final idxView = addView(
    Uint16List.fromList(idx).buffer.asUint8List(),
    target: 34963,
  );
  final aPos = addAccessor(
    posView,
    5126,
    24,
    'VEC3',
    min: [-.5, -.5, -.5],
    max: [.5, .5, .5],
  );
  final aNor = addAccessor(norView, 5126, 24, 'VEC3');
  final aIdx = addAccessor(idxView, 5123, 36, 'SCALAR');

  final materials = [
    for (final (name, c) in [
      ('blue', [0.50, 0.65, 0.85, 1.0]),
      ('dark', [0.24, 0.36, 0.53, 1.0]),
      ('white', [0.96, 0.97, 1.0, 1.0]),
      ('yellow', [1.0, 0.77, 0.24, 1.0]),
    ])
      {
        'name': name,
        'pbrMetallicRoughness': {
          'baseColorFactor': c,
          'metallicFactor': 0.0,
          'roughnessFactor': 0.6,
        },
      },
  ];
  final meshes = [
    for (var m = 0; m < 4; m++)
      {
        'name': 'cube_${materials[m]['name']}',
        'primitives': [
          {
            'attributes': {'POSITION': aPos, 'NORMAL': aNor},
            'indices': aIdx,
            'material': m,
          },
        ],
      },
  ];

  Map<String, Object?> node(
    String name, {
    int? mesh,
    List<double>? t,
    List<double>? s,
    List<int>? children,
  }) => {
    'name': name,
    'mesh': ?mesh,
    'translation': ?t,
    'scale': ?s,
    'children': ?children,
  };

  // Node indices are positions in this list.
  final nodes = <Map<String, Object?>>[
    node('Bolt', children: [1, 2, 3, 4, 5, 6]), // 0
    node('body', mesh: 0, t: [0, 1.0, 0], s: [0.9, 1.1, 0.55]), // 1
    node('headPivot', t: [0, 1.95, 0], children: [7, 8, 9, 10]), // 2
    node('armLPivot', t: [-0.62, 1.5, 0], children: [11]), // 3
    node('armRPivot', t: [0.62, 1.5, 0], children: [12]), // 4
    node('legL', mesh: 1, t: [-0.25, 0.22, 0], s: [0.28, 0.45, 0.3]), // 5
    node('legR', mesh: 1, t: [0.25, 0.22, 0], s: [0.28, 0.45, 0.3]), // 6
    node('headBox', mesh: 0, s: [0.85, 0.7, 0.7]), // 7
    node('eyeL', mesh: 2, t: [-0.2, 0.05, 0.36], s: [0.15, 0.15, 0.05]), // 8
    node('eyeR', mesh: 2, t: [0.2, 0.05, 0.36], s: [0.15, 0.15, 0.05]), // 9
    node('antenna', mesh: 3, t: [0, 0.55, 0], s: [0.07, 0.4, 0.07]), // 10
    node('armLBox', mesh: 0, t: [0, -0.4, 0], s: [0.22, 0.8, 0.22]), // 11
    node('armRBox', mesh: 0, t: [0, -0.4, 0], s: [0.22, 0.8, 0.22]), // 12
  ];

  Uint8List f32(List<double> v) => Float32List.fromList(v).buffer.asUint8List();

  Map<String, Object?> clip(
    String name,
    int node,
    String axis,
    List<double> times,
    List<double> angles,
  ) {
    final q = <double>[];
    for (final a in angles) {
      final s = math.sin(a / 2), c = math.cos(a / 2);
      q.addAll(axis == 'z' ? [0, 0, s, c] : [s, 0, 0, c]);
    }
    final tIn = addAccessor(
      addView(f32(times)),
      5126,
      times.length,
      'SCALAR',
      min: [times.first],
      max: [times.last],
    );
    final tOut = addAccessor(addView(f32(q)), 5126, times.length, 'VEC4');
    return {
      'name': name,
      'samplers': [
        {'input': tIn, 'output': tOut, 'interpolation': 'LINEAR'},
      ],
      'channels': [
        {
          'sampler': 0,
          'target': {'node': node, 'path': 'rotation'},
        },
      ],
    };
  }

  final animations = [
    clip('wave', 4, 'z', [0, .5, 1.0, 1.5, 2.0], [0, 2.4, 1.9, 2.4, 0]),
    clip('nod', 2, 'x', [0, .4, .8, 1.2, 1.6], [0, .3, 0, -.1, 0]),
  ];

  while (bin.length % 4 != 0) {
    bin.addByte(0);
  }
  final binData = bin.toBytes();
  final json = {
    'asset': {
      'version': '2.0',
      'generator': 'PlayfulLearningKit tool/gen_demo_glb.dart',
    },
    'scene': 0,
    'scenes': [
      {
        'nodes': [0],
      },
    ],
    'nodes': nodes,
    'meshes': meshes,
    'materials': materials,
    'animations': animations,
    'accessors': accessors,
    'bufferViews': views,
    'buffers': [
      {'byteLength': binData.length},
    ],
  };
  List<int> jsonBytes = utf8.encode(jsonEncode(json));
  while (jsonBytes.length % 4 != 0) {
    jsonBytes = [...jsonBytes, 0x20];
  }
  final total = 12 + 8 + jsonBytes.length + 8 + binData.length;
  final out = BytesBuilder();
  void u32(int v) => out.add(
    (ByteData(4)..setUint32(0, v, Endian.little)).buffer.asUint8List(),
  );
  u32(0x46546C67);
  u32(2);
  u32(total);
  u32(jsonBytes.length);
  u32(0x4E4F534A);
  out.add(jsonBytes);
  u32(binData.length);
  u32(0x004E4942);
  out.add(binData);

  final path = 'content/demo_pack/assets/models/bolt_blocks.glb';
  File(path)
    ..createSync(recursive: true)
    ..writeAsBytesSync(out.toBytes());
  stdout.writeln('wrote $path (${out.length} bytes)');
}
