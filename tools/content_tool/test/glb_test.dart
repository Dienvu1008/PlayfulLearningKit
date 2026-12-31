import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:playful_content_tool/playful_content_tool.dart';
import 'package:test/test.dart';

Uint8List glb(Map<String, Object?> json, {List<int> bin = const []}) {
  List<int> j = utf8.encode(jsonEncode(json));
  while (j.length % 4 != 0) {
    j = [...j, 0x20];
  }
  final b = [...bin, ...List.filled((4 - bin.length % 4) % 4, 0)];
  final total = 12 + 8 + j.length + (b.isEmpty ? 0 : 8 + b.length);
  final out = BytesBuilder();
  void u32(int v) => out.add(
    (ByteData(4)..setUint32(0, v, Endian.little)).buffer.asUint8List(),
  );
  u32(0x46546C67);
  u32(2);
  u32(total);
  u32(j.length);
  u32(0x4E4F534A);
  out.add(j);
  if (b.isNotEmpty) {
    u32(b.length);
    u32(0x004E4942);
    out.add(b);
  }
  return out.toBytes();
}

Map<String, Object?> triangleModel({Map<String, Object?>? extra}) => {
  'asset': {'version': '2.0'},
  'scene': 0,
  'scenes': [
    {
      'nodes': [0],
    },
  ],
  'nodes': [
    {
      'mesh': 0,
      'translation': [1.0, 2.0, 3.0],
      'scale': [2.0, 2.0, 2.0],
    },
  ],
  'meshes': [
    {
      'primitives': [
        {
          'attributes': {'POSITION': 0},
          'indices': 1,
        },
      ],
    },
  ],
  'accessors': [
    {
      'bufferView': 0,
      'componentType': 5126,
      'count': 3,
      'type': 'VEC3',
      'min': [0, 0, 0],
      'max': [1, 1, 0],
    },
    {'bufferView': 1, 'componentType': 5123, 'count': 3, 'type': 'SCALAR'},
  ],
  'bufferViews': [
    {'buffer': 0, 'byteOffset': 0, 'byteLength': 36},
    {'buffer': 0, 'byteOffset': 36, 'byteLength': 6},
  ],
  'buffers': [
    {'byteLength': 44},
  ],
  ...?extra,
};

void main() {
  final bin = List.filled(44, 0);

  test('the repository demo model is valid and within budget', () {
    final r = GlbInspector.inspectGlb(
      File('../../content/demo_pack/assets/models/bolt_blocks.glb')
          .readAsBytesSync(),
    );
    expect(r.problems, isEmpty);
    expect(r.triangles, 108);
    expect(r.meshes, 4);
    expect(r.animations.map((a) => a.name), ['wave', 'nod']);
    expect(r.animations.first.seconds, 2.0);
    expect(r.size![1], closeTo(2.71, 0.05));
  });

  test('counts triangles and applies node transforms to the bounds', () {
    final r = GlbInspector.inspectGlb(glb(triangleModel(), bin: bin));
    expect(r.problems, isEmpty);
    expect(r.triangles, 1);
    expect(r.min, [1.0, 2.0, 3.0]);
    expect(r.max, [3.0, 4.0, 3.0]);
    expect(r.size, [2.0, 2.0, 0.0]);
  });

  test('an instanced mesh counts once per instance', () {
    final m = triangleModel();
    m['nodes'] = [
      {'mesh': 0},
      {'mesh': 0},
    ];
    m['scenes'] = [
      {
        'nodes': [0, 1],
      },
    ];
    expect(GlbInspector.inspectGlb(glb(m, bin: bin)).triangles, 2);
  });

  group('broken models are explained', () {
    String joined(Map<String, Object?> m, {List<int>? b}) =>
        GlbInspector.inspectGlb(glb(m, bin: b ?? bin)).problems.join('\n');

    test('bad header values', () {
      expect(GlbInspector.inspectGlb(Uint8List(8)).problems, isNotEmpty);
      final g = glb(triangleModel(), bin: bin);
      expect(
        GlbInspector.inspectGlb(g.sublist(0, g.length - 4)).problems.join(),
        contains('length header'),
      );
      final wrongVersion = Uint8List.fromList(g)
        ..buffer.asByteData().setUint32(4, 1, Endian.little);
      expect(
        GlbInspector.inspectGlb(wrongVersion).problems.join(),
        contains('version'),
      );
    });

    test('missing references', () {
      final m = triangleModel(
        extra: {
          'materials': [
            {
              'pbrMetallicRoughness': {
                'baseColorTexture': {'index': 5},
              },
            },
          ],
          'textures': [
            {'source': 9},
          ],
        },
      );
      (m['meshes']! as List)[0] = {
        'primitives': [
          {
            'attributes': {'POSITION': 0},
            'material': 3,
          },
          {'attributes': <String, Object?>{}},
        ],
      };
      final p = joined(m);
      expect(p, contains('missing texture 5'));
      expect(p, contains('missing image 9'));
      expect(p, contains('missing material 3'));
      expect(p, contains('without a valid POSITION'));
    });

    test('buffer views that overrun the buffer', () {
      final m = triangleModel();
      (m['bufferViews']! as List)[1] = {
        'buffer': 0,
        'byteOffset': 40,
        'byteLength': 30,
      };
      expect(joined(m), contains('runs past the end of buffer 0'));
    });

    test('animations that point nowhere', () {
      final m = triangleModel(
        extra: {
          'animations': [
            {
              'name': 'broken',
              'samplers': [
                {'input': 0, 'output': 77},
              ],
              'channels': [
                {
                  'sampler': 0,
                  'target': {'node': 12, 'path': 'rotation'},
                },
                {
                  'sampler': 4,
                  'target': {'node': 0, 'path': 'rotation'},
                },
              ],
            },
          ],
        },
      );
      final p = joined(m);
      expect(p, contains('targets missing node 12'));
      expect(p, contains('no valid output accessor'));
      expect(p, contains('missing sampler 4'));
    });

    test('node cycles do not hang', () {
      final m = triangleModel();
      m['nodes'] = [
        {
          'children': [1],
        },
        {
          'children': [0],
          'mesh': 0,
        },
      ];
      expect(joined(m), contains('cycle'));
    });

    test('external files are listed', () {
      final m = triangleModel(
        extra: {
          'images': [
            {'uri': 'textures/wood.png'},
          ],
        },
      );
      final r = GlbInspector.inspectGlb(glb(m, bin: bin));
      expect(r.externalUris, ['textures/wood.png']);
    });
  });

  group('validator budgets', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('plk_glb_'));
    tearDown(() {
      try {
        dir.deleteSync(recursive: true);
      } on FileSystemException {
        // temp only
      }
    });

    Future<ValidationReport> run(
      Uint8List model, {
      Map<String, Object?> budgets = const {},
      String? extraFile,
    }) {
      void w(String n, Object c) {
        final f = File('${dir.path}/$n')..createSync(recursive: true);
        c is List<int>
            ? f.writeAsBytesSync(c)
            : f.writeAsStringSync(c as String);
      }

      w(
        'manifest.json',
        jsonEncode({
          'schema_version': 1,
          'pack_id': 'p_pack',
          'version': '1.0.0',
          'name': 'P',
          if (budgets.isNotEmpty) 'budgets': budgets,
        }),
      );
      w('gamification.json', jsonEncode({'schema_version': 1}));
      w(
        'catalog.json',
        jsonEncode({
          'schema_version': 1,
          'pack_id': 'p_pack',
          'version': '1.0.0',
          'assets': [
            {
              'id': 'm',
              'path': 'models/m.glb',
              'format': 'glb',
              'provenance': {
                'creator': 'me',
                'source': 'original',
                'license': 'CC0-1.0',
              },
            },
          ],
          'items': [
            {
              'id': 'i',
              'name': 'I',
              'category': 'toy',
              'description': 'd',
              'thumbnail': 'm',
              'assets': ['m'],
            },
          ],
        }),
      );
      w('models/m.glb', model);
      return const PackValidator().validate(dir);
    }

    test('a valid model passes', () async {
      final r = await run(glb(triangleModel(), bin: List.filled(44, 0)));
      expect(r.errors, isEmpty, reason: r.errors.join('\n'));
    });

    test('triangle budget is enforced', () async {
      final r = await run(
        glb(triangleModel(), bin: List.filled(44, 0)),
        budgets: {'glb_triangles': 0},
      );
      expect(r.has('asset.model_triangles'), isTrue);
    });

    test('references inside the model are errors', () async {
      final m = triangleModel();
      (m['bufferViews']! as List)[1] = {'buffer': 3, 'byteLength': 6};
      final r = await run(glb(m, bin: List.filled(44, 0)));
      expect(r.has('asset.model_invalid'), isTrue);
    });
  });
}
