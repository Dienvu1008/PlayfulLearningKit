import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:playful_flutter/playful_flutter.dart';

Directory _copyDemoPack() {
  final src = Directory('../../content/demo_pack');
  final dst = Directory.systemTemp.createTempSync('plk_ext_pack_');
  for (final f in src.listSync(recursive: true).whereType<File>()) {
    final rel = f.path.substring(src.path.length + 1);
    if (rel.startsWith('pubspec') || rel.startsWith('.dart_tool')) continue;
    File('${dst.path}/$rel')
      ..createSync(recursive: true)
      ..writeAsBytesSync(f.readAsBytesSync());
  }
  return dst;
}

void _edit(Directory d, String file, void Function(Map<String, Object?>) f) {
  final path = '${d.path}/$file';
  final j = (jsonDecode(File(path).readAsStringSync()) as Map)
      .cast<String, Object?>();
  f(j);
  File(path).writeAsStringSync(jsonEncode(j));
}

void main() {
  late Directory dir;
  setUp(() => dir = _copyDemoPack());
  tearDown(() {
    try {
      dir.deleteSync(recursive: true);
    } on FileSystemException {
      // temp only
    }
  });

  test(
    'an external pack folder loads with manifest, catalog and rules',
    () async {
      final pack = await ContentPack.fromDirectory(dir.path);
      expect(pack.manifest.packId, 'demo_space');
      expect(pack.catalog.items.length, 15);
      expect(pack.gamification.achievements, isNotEmpty);
      expect(pack.resolver, isA<FileAssetResolver>());
    },
  );

  test('invalid metadata is rejected with all diagnostics', () async {
    _edit(dir, 'manifest.json', (m) => m['version'] = 'one');
    await expectLater(
      ContentPack.fromDirectory(dir.path),
      throwsA(
        isA<ContentPackException>().having(
          (e) => e.toString(),
          'message',
          contains('manifest.version'),
        ),
      ),
    );
  });

  test('dangling references in catalog and rules are all reported', () async {
    _edit(dir, 'catalog.json', (c) {
      ((c['items']! as List)[0] as Map)['thumbnail'] = 'ghost_asset';
    });
    _edit(dir, 'gamification.json', (g) {
      ((g['reward_rules']! as List)[0] as Map)['grants'] = [
        {'type': 'item', 'item': 'ghost_item'},
      ];
    });
    try {
      await ContentPack.fromDirectory(dir.path);
      fail('should have thrown');
    } on ContentPackException catch (e) {
      expect(e.problems.join('\n'), contains('ghost_asset'));
      expect(e.problems.join('\n'), contains('ghost_item'));
    }
  });

  test('missing and malformed files are reported', () async {
    File('${dir.path}/catalog.json').writeAsStringSync('{oops');
    File('${dir.path}/gamification.json').deleteSync();
    try {
      await ContentPack.fromDirectory(dir.path);
      fail('should have thrown');
    } on ContentPackException catch (e) {
      expect(
        e.problems.any((p) => p.startsWith('catalog.json: invalid JSON')),
        isTrue,
      );
      expect(
        e.problems.any(
          (p) => p.startsWith('gamification.json: cannot be read'),
        ),
        isTrue,
      );
    }
  });

  test('a pack that needs a newer kit API is refused', () async {
    _edit(dir, 'manifest.json', (m) => m['min_kit_api'] = 99);
    await expectLater(
      ContentPack.fromDirectory(dir.path),
      throwsA(isA<ContentPackException>()),
    );
  });

  testWidgets('an external pack draws its SVG files', (tester) async {
    final pack = (await tester.runAsync(
      () => ContentPack.fromDirectory(dir.path),
    ))!;
    final asset = pack.catalog.asset('asset_sticker_star')!;
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Builder(
          builder: (c) => pack.resolver.image(c, asset, width: 64, height: 64),
        ),
      ),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 200)),
    );
    await tester.pump();
    expect(find.byType(MissingAssetPlaceholder), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
