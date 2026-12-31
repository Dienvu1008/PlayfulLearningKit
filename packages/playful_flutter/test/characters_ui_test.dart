import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:playful_flutter/playful_flutter.dart';
import 'package:playful_kit/playful_kit.dart';

const _pack = '../../content/demo_pack';

class _Fake extends AssetResolver {
  const _Fake();
  @override
  Widget image(
    BuildContext context,
    AssetRef asset, {
    double? width,
    double? height,
    BoxFit fit = BoxFit.contain,
    String? semanticLabel,
  }) => SizedBox(
    key: ValueKey('asset:${asset.id}'),
    width: width,
    height: height,
    child: const ColoredBox(color: Colors.teal),
  );
}

Future<PlayfulLearningKit> _kit({List<String> owned = const []}) async {
  final repo = InMemoryRepository();
  final kit = await PlayfulLearningKit.initialize(
    configuration: PlayfulConfiguration.fromJsonText(
      appId: 'learning_demo',
      repository: repo,
      gamificationJson: File('$_pack/gamification.json').readAsStringSync(),
      catalogJson: File('$_pack/catalog.json').readAsStringSync(),
    ),
  );
  await kit.profiles.ensure('kid_1', displayName: 'Mai');
  for (final id in owned) {
    await repo.saveInventoryEntry(
      InventoryEntry(
        profileId: 'kid_1',
        itemId: id,
        quantity: 1,
        acquiredAt: DateTime.utc(2026, 1, 1),
        origin: 'test',
      ),
    );
  }
  return kit;
}

Widget _app(
  PlayfulLearningKit kit,
  Widget child, {
  bool reduceMotion = false,
}) => MaterialApp(
  home: PlayfulScope(
    kit: kit,
    profileId: 'kid_1',
    resolver: const _Fake(),
    renderers: const RendererRegistry(),
    preferences: PlayfulPreferences(reduceMotion: reduceMotion),
    child: Scaffold(body: child),
  ),
);

Future<void> _settle(WidgetTester tester) async {
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 30)),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
}

void main() {
  testWidgets('shows an invitation before any friend is unlocked', (
    tester,
  ) async {
    final kit = (await tester.runAsync<PlayfulLearningKit>(_kit))!;
    await tester.pumpWidget(_app(kit, const CharactersPage()));
    await _settle(tester);
    expect(
      find.text('Keep learning to meet your first friend!'),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('equip and unequip through the wardrobe and persist', (
    tester,
  ) async {
    final kit = (await tester.runAsync<PlayfulLearningKit>(
      () => _kit(owned: ['character_bolt', 'hat_party', 'glasses_round']),
    ))!;
    await tester.pumpWidget(_app(kit, const CharactersPage()));
    await _settle(tester);

    expect(find.text('Bolt the Robot'), findsWidgets);
    for (final slot in ['head', 'face', 'neck', 'back']) {
      expect(find.text(slot), findsOneWidget, reason: slot);
    }
    await tester.tap(find.bySemanticsLabel('Party Hat'));
    await _settle(tester);
    var view = (await tester.runAsync<CharacterView?>(
      () => kit.characters.view('kid_1', 'char_bolt'),
    ))!;
    expect(view.equipped['head']?.id, 'hat_party');
    expect(find.bySemanticsLabel(RegExp('wearing Party Hat')), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('None').first);
    await _settle(tester);
    view = (await tester.runAsync<CharacterView?>(
      () => kit.characters.view('kid_1', 'char_bolt'),
    ))!;
    expect(view.equipped, isEmpty);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('incompatible items are listed with a plain explanation', (
    tester,
  ) async {
    final kit = (await tester.runAsync<PlayfulLearningKit>(
      () => _kit(
        owned: [
          'character_bolt',
          'character_pip',
          'boots_blue',
          'antenna_spark',
          'hat_party',
        ],
      ),
    ))!;
    await tester.pumpWidget(_app(kit, const CharactersPage()));
    await _settle(tester);

    // Bolt is first and active: it has no feet slot.
    expect(find.text("Bolt the Robot can't wear these"), findsOneWidget);
    expect(find.text('Blue Boots'), findsOneWidget);
    expect(
      find.text('Bolt the Robot has no place to wear this.'),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel('Spark Antenna'),
      findsOneWidget,
    ); // wearable by Bolt

    // Switch to Pip: the antenna belongs to Bolt only.
    await tester.tap(find.text('Pip the Fox'));
    await _settle(tester);
    expect(find.text("Pip the Fox can't wear these"), findsOneWidget);
    expect(find.text('This belongs to another friend.'), findsOneWidget);
    final active = (await tester.runAsync<CharacterView?>(
      () => kit.characters.active('kid_1'),
    ))!;
    expect(active.definition.id, 'char_pip');
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('locked friends are hidden behind a question mark', (
    tester,
  ) async {
    final kit = (await tester.runAsync<PlayfulLearningKit>(
      () => _kit(owned: ['character_bolt']),
    ))!;
    await tester.pumpWidget(_app(kit, const CharactersPage()));
    await _settle(tester);
    expect(find.text('???'), findsOneWidget);
    expect(find.text('Pip the Fox'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('layers are drawn in z order, jetpack behind the body', (
    tester,
  ) async {
    final kit = (await tester.runAsync<PlayfulLearningKit>(
      () => _kit(owned: ['character_bolt', 'jetpack_small', 'hat_party']),
    ))!;
    await tester.runAsync(
      () => kit.characters.equip('kid_1', 'char_bolt', 'jetpack_small'),
    );
    await tester.runAsync(
      () => kit.characters.equip('kid_1', 'char_bolt', 'hat_party'),
    );
    final view = (await tester.runAsync<CharacterView?>(
      () => kit.characters.view('kid_1', 'char_bolt'),
    ))!;
    await tester.pumpWidget(
      _app(kit, Center(child: CharacterAvatar(character: view, size: 100))),
    );
    final stack = tester.widget<Stack>(
      find.descendant(
        of: find.byType(CharacterAvatar),
        matching: find.byType(Stack),
      ),
    );
    final order = [
      for (final c in stack.children)
        ((c as Positioned).child.key! as ValueKey<String>).value,
    ];
    expect(order, [
      'asset:asset_ov_jetpack_small',
      'asset:asset_char_bolt',
      'asset:asset_ov_hat_party',
    ]);
    await tester.pumpWidget(const SizedBox());
  });

  group('animation', () {
    Future<void> pumpAvatar(WidgetTester tester, {required bool reduce}) async {
      final kit = (await tester.runAsync<PlayfulLearningKit>(
        () => _kit(owned: ['character_bolt']),
      ))!;
      final view = (await tester.runAsync<CharacterView?>(
        () => kit.characters.view('kid_1', 'char_bolt'),
      ))!;
      await tester.pumpWidget(
        _app(
          kit,
          CharacterAvatar(
            character: view,
            animation: kit.characters.animation('char_bolt', 'dance'),
          ),
          reduceMotion: reduce,
        ),
      );
    }

    testWidgets('plays a looping preset', (tester) async {
      await pumpAvatar(tester, reduce: false);
      await tester.pump(const Duration(milliseconds: 50));
      expect(tester.hasRunningAnimations, isTrue);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('stays still with reduced motion', (tester) async {
      await pumpAvatar(tester, reduce: true);
      await tester.pump(const Duration(milliseconds: 50));
      expect(tester.hasRunningAnimations, isFalse);
      await tester.pumpWidget(const SizedBox());
    });
  });

  testWidgets('lays out on phone and desktop without overflow', (tester) async {
    final kit = (await tester.runAsync<PlayfulLearningKit>(
      () => _kit(
        owned: [
          'character_bolt',
          'character_pip',
          'hat_party',
          'boots_blue',
          'glasses_round',
          'scarf_red',
        ],
      ),
    ))!;
    addTearDown(tester.view.reset);
    for (final size in const [Size(320, 568), Size(1280, 800)]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      await tester.pumpWidget(_app(kit, const CharactersPage()));
      await _settle(tester);
      expect(tester.takeException(), isNull, reason: '$size');
    }
    await tester.pumpWidget(const SizedBox());
  });

  test('rejection messages are written for children', () {
    for (final r in EquipRejection.values) {
      final m = rejectionMessage(r, character: 'Pip');
      expect(m, isNotEmpty);
      expect(m, isNot(contains('EquipRejection')));
    }
  });
}
