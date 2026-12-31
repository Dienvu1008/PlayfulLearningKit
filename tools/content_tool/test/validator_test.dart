import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:playful_content_tool/playful_content_tool.dart';
import 'package:test/test.dart';

const _svg =
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64" width="64" height="64">'
    '<circle cx="32" cy="32" r="30" fill="#fa0"/></svg>';

/// Smallest structurally valid PNG: signature, IHDR (width x height), IEND.
Uint8List png(int w, int h) {
  final b = BytesBuilder();
  void chunk(String type, List<int> data) {
    b.add((ByteData(4)..setUint32(0, data.length)).buffer.asUint8List());
    b.add(type.codeUnits);
    b.add(data);
    b.add([0, 0, 0, 0]); // CRC is not verified by the tool.
  }

  b.add([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);
  final ihdr = ByteData(13)
    ..setUint32(0, w)
    ..setUint32(4, h)
    ..setUint8(8, 8)
    ..setUint8(9, 6);
  chunk('IHDR', ihdr.buffer.asUint8List());
  chunk('IEND', const []);
  return b.toBytes();
}

class TestPack {
  TestPack() : dir = Directory.systemTemp.createTempSync('plk_pack_') {
    write('manifest.json', jsonEncode(manifest));
    writeCatalog();
    write('gamification.json', jsonEncode(rules));
    write('assets/a.svg', _svg);
    write('assets/b.svg', _svg);
  }

  final Directory dir;
  final manifest = <String, Object?>{
    'schema_version': 1,
    'pack_id': 'test_pack',
    'version': '1.0.0',
    'name': 'Test',
  };
  final rules = <String, Object?>{'schema_version': 1};

  Map<String, Object?> asset(
    String id,
    String path, {
    String format = 'svg',
  }) => {
    'id': id,
    'path': path,
    'format': format,
    'provenance': {'creator': 'me', 'source': 'original', 'license': 'CC0-1.0'},
  };

  late Map<String, Object?> catalog = {
    'schema_version': 1,
    'pack_id': 'test_pack',
    'version': '1.0.0',
    'assets': [asset('a', 'assets/a.svg'), asset('b', 'assets/b.svg')],
    'items': [
      {
        'id': 'i_a',
        'name': 'A',
        'category': 'sticker',
        'description': 'd',
        'thumbnail': 'a',
        'assets': ['a'],
      },
      {
        'id': 'i_b',
        'name': 'B',
        'category': 'sticker',
        'description': 'd',
        'thumbnail': 'b',
        'assets': ['b'],
      },
    ],
    'collections': [
      {
        'id': 'c',
        'name': 'C',
        'items': ['i_a', 'i_b'],
      },
    ],
  };

  void write(String rel, Object content) {
    final f = File('${dir.path}/$rel')..createSync(recursive: true);
    content is List<int>
        ? f.writeAsBytesSync(content)
        : f.writeAsStringSync(content as String);
  }

  void writeCatalog() => write('catalog.json', jsonEncode(catalog));

  List<Map<String, Object?>> get assets =>
      (catalog['assets']! as List).cast<Map<String, Object?>>();

  Future<ValidationReport> validate() {
    writeCatalog();
    write('manifest.json', jsonEncode(manifest));
    write('gamification.json', jsonEncode(rules));
    return const PackValidator().validate(dir);
  }

  void dispose() {
    try {
      dir.deleteSync(recursive: true);
    } on FileSystemException {
      // temp only
    }
  }
}

void main() {
  late TestPack pack;
  setUp(() => pack = TestPack());
  tearDown(() => pack.dispose());

  test('demo pack in the repository is valid (warnings only)', () async {
    final r = await const PackValidator().validate(
      Directory('../../content/demo_pack'),
    );
    expect(r.errors, isEmpty, reason: r.errors.join('\n'));
    expect(r.catalog!.items.length, 22);
  });

  test('a clean pack has no findings', () async {
    final r = await pack.validate();
    expect(r.diagnostics, isEmpty, reason: r.diagnostics.join('\n'));
  });

  group('manifest and catalog', () {
    test('missing directory', () async {
      final r = await const PackValidator().validate(
        Directory('${pack.dir.path}/nope'),
      );
      expect(r.has('pack.missing'), isTrue);
    });

    test('missing manifest', () async {
      File('${pack.dir.path}/manifest.json').deleteSync();
      final r = await const PackValidator().validate(pack.dir);
      expect(r.has('manifest.missing_file'), isTrue);
    });

    test('bad version and id are explained', () async {
      pack.manifest['version'] = '1.0';
      final r = await pack.validate();
      expect(r.errors.single.code, 'manifest.invalid');
      expect(r.errors.single.location, contains('manifest.version'));
    });

    test('malformed JSON', () async {
      pack.write('catalog.json', '{ not json');
      final r = await const PackValidator().validate(pack.dir);
      expect(r.has('catalog.invalid_json'), isTrue);
    });

    test('catalog and manifest disagree', () async {
      pack.catalog['version'] = '2.0.0';
      pack.catalog['pack_id'] = 'other';
      final r = await pack.validate();
      expect(r.has('catalog.version'), isTrue);
      expect(r.has('catalog.pack_id'), isTrue);
    });

    test('duplicate ids and dangling references', () async {
      (pack.catalog['items']! as List).add({
        'id': 'i_a',
        'name': 'dup',
        'category': 'x',
        'thumbnail': 'zzz',
      });
      (pack.catalog['collections']! as List).add({
        'id': 'c2',
        'name': 'C2',
        'items': ['ghost'],
      });
      final r = await pack.validate();
      final msgs = r.errors.map((e) => e.message).join('\n');
      expect(msgs, contains('duplicate item id "i_a"'));
      expect(msgs, contains('missing asset "zzz"'));
      expect(msgs, contains('missing item "ghost"'));
    });

    test('rules that grant unknown items', () async {
      pack.rules['reward_rules'] = [
        {
          'id': 'r',
          'grants': [
            {'type': 'item', 'item': 'nope'},
          ],
        },
      ];
      final r = await pack.validate();
      expect(r.has('rules.reference'), isTrue);
    });

    test('rules with negative XP', () async {
      pack.rules['achievements'] = [
        {
          'id': 'a',
          'title': 'A',
          'metric': 'events.total',
          'threshold': 1,
          'rewards': [
            {'type': 'xp', 'amount': -1},
          ],
        },
      ];
      final r = await pack.validate();
      expect(r.has('rules.invalid'), isTrue);
    });
  });

  group('assets', () {
    test('missing file', () async {
      File('${pack.dir.path}/assets/a.svg').deleteSync();
      expect((await pack.validate()).has('asset.missing_file'), isTrue);
    });

    test('path escaping the pack is rejected', () async {
      pack.assets[0]['path'] = '../outside.svg';
      expect((await pack.validate()).has('asset.bad_path'), isTrue);
      pack.assets[0]['path'] = 'C:/windows/x.svg';
      expect((await pack.validate()).has('asset.bad_path'), isTrue);
    });

    test('extension must match format', () async {
      pack.write('assets/a.svg', png(8, 8));
      pack.assets[0]['format'] = 'png';
      expect((await pack.validate()).has('asset.extension'), isTrue);
    });

    test('hash and size mismatches are caught', () async {
      pack.assets[0]['sha256'] = '0' * 64;
      pack.assets[0]['bytes'] = 1;
      final r = await pack.validate();
      expect(r.has('asset.hash_mismatch'), isTrue);
      expect(r.has('asset.size_mismatch'), isTrue);
    });

    test('corrupt SVG variants', () async {
      for (final bad in [
        '<svg><oops></svg>',
        '<html/>',
        '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1 1"><script>alert(1)</script></svg>',
        '<svg xmlns="http://www.w3.org/2000/svg" xmlns:x="http://www.w3.org/1999/xlink" viewBox="0 0 1 1"><image x:href="http://evil/x.png"/></svg>',
        '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1 1" onload="x()"/>',
        '<svg xmlns="http://www.w3.org/2000/svg"><rect/></svg>',
      ]) {
        pack.write('assets/a.svg', bad);
        expect(
          (await pack.validate()).has('asset.corrupt'),
          isTrue,
          reason: bad,
        );
      }
    });

    test('valid PNG passes and bad PNGs fail', () async {
      pack.write('assets/a.png', png(32, 16));
      pack.assets[0]
        ..['path'] = 'assets/a.png'
        ..['format'] = 'png'
        ..['width'] = 32
        ..['height'] = 16;
      var r = await pack.validate();
      expect(r.errors, isEmpty, reason: r.errors.join('\n'));

      pack.assets[0]['width'] = 99;
      expect((await pack.validate()).has('asset.dimension_mismatch'), isTrue);
      pack.assets[0]['width'] = 32;

      pack.write('assets/a.png', png(32, 16).sublist(0, 30));
      expect((await pack.validate()).has('asset.corrupt'), isTrue);

      pack.write('assets/a.png', 'not a png at all, just text........');
      expect((await pack.validate()).has('asset.corrupt'), isTrue);

      pack.write('assets/a.png', png(4096, 4096));
      pack.assets[0]
        ..remove('width')
        ..remove('height');
      r = await pack.validate();
      expect(r.has('asset.too_many_pixels'), isTrue);
    });

    test('size budget is enforced and overridable', () async {
      pack.write('assets/a.svg', '$_svg<!--${'x' * 2000}-->');
      pack.manifest['budgets'] = {'svg_bytes': 1000};
      expect((await pack.validate()).has('asset.too_large'), isTrue);
      pack.manifest['budgets'] = {'svg_bytes': 5000};
      expect((await pack.validate()).has('asset.too_large'), isFalse);
    });

    test('provenance is required; pending license warns', () async {
      pack.assets[0].remove('provenance');
      expect((await pack.validate()).has('asset.no_provenance'), isTrue);
      pack.assets[0]['provenance'] = {
        'creator': 'me',
        'source': 'original',
        'license': 'LicenseRef-Pending-Owner-Decision',
      };
      final r = await pack.validate();
      expect(r.has('asset.no_provenance'), isFalse);
      expect(r.warnings.map((w) => w.code), contains('asset.license_pending'));
    });

    test('orphan files and unused assets are warnings', () async {
      pack.write('assets/extra.svg', _svg);
      (pack.catalog['assets']! as List).add(pack.asset('c', 'assets/b.svg'));
      final r = await pack.validate();
      expect(r.isValid, isTrue, reason: r.errors.join('\n'));
      expect(r.has('asset.orphan_file'), isTrue);
      expect(r.has('asset.unused'), isTrue);
    });

    test('GLB header checks', () async {
      Uint8List glb(String json, {int? lengthOverride}) {
        final j = utf8.encode(json);
        final padded = Uint8List.fromList([
          ...j,
          ...List.filled((4 - j.length % 4) % 4, 0x20),
        ]);
        final total = 20 + padded.length;
        final d = ByteData(20)
          ..setUint32(0, 0x46546C67, Endian.little)
          ..setUint32(4, 2, Endian.little)
          ..setUint32(8, lengthOverride ?? total, Endian.little)
          ..setUint32(12, padded.length, Endian.little)
          ..setUint32(16, 0x4E4F534A, Endian.little);
        return Uint8List.fromList([...d.buffer.asUint8List(), ...padded]);
      }

      expect(
        probe('glb', glb('{"asset":{"version":"2.0"},"meshes":[{}]}')).problems,
        isEmpty,
      );
      expect(
        probe('glb', glb('{"asset":{"version":"2.0"}}')).problems,
        isNotEmpty,
      );
      expect(
        probe('glb', glb('{"asset":{"version":"1.0"},"meshes":[{}]}')).problems,
        isNotEmpty,
      );
      expect(
        probe(
          'glb',
          glb('{"asset":{"version":"2.0"},"meshes":[{}]}', lengthOverride: 5),
        ).problems,
        isNotEmpty,
      );
      expect(
        probe('glb', Uint8List.fromList(List.filled(40, 1))).problems,
        isNotEmpty,
      );
    });
  });

  group('sync and preview', () {
    test('sync fills hashes so a stale catalog validates', () async {
      pack.assets[0]['sha256'] = '0' * 64;
      await pack.validate();
      expect(
        (await const PackValidator().validate(pack.dir))
            .has('asset.hash_mismatch'),
        isTrue,
      );
      final result = syncAssetMetadata(pack.dir);
      expect(result.updated, containsAll(['a', 'b']));
      final after = await const PackValidator().validate(pack.dir);
      expect(after.diagnostics, isEmpty, reason: after.diagnostics.join('\n'));
      expect(
        syncAssetMetadata(pack.dir).updated,
        isEmpty,
        reason: 'idempotent',
      );
    });

    test('preview lists items and escapes markup', () async {
      (pack.catalog['items']! as List)[0] = {
        'id': 'i_a',
        'name': '<b>Bold</b>',
        'category': 'sticker',
        'thumbnail': 'a',
      };
      final r = await pack.validate();
      final html = buildPreviewHtml(r.catalog!);
      expect(html, contains('&lt;b&gt;Bold&lt;/b&gt;'));
      expect(html, isNot(contains('<b>Bold</b>')));
      expect(html, contains('assets/a.svg'));
    });
  });
}
