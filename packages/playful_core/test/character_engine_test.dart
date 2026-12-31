import 'package:playful_core/playful_core.dart';
import 'package:test/test.dart';

import 'fixtures.dart';

ContentCatalog _catalog() {
  ItemDefinition wear(
    String id,
    String slot, {
    List<String> bodies = const [],
    List<String> only = const [],
  }) => ItemDefinition(
    id: id,
    name: id,
    category: 'wearable',
    attributes: {
      'equip': {
        'slot': slot,
        if (bodies.isNotEmpty) 'body_types': bodies,
        if (only.isNotEmpty) 'characters': only,
      },
    },
  );
  return ContentCatalog(
    assets: const [AssetRef(id: 'a', path: 'a.svg', format: 'svg')],
    items: [
      const ItemDefinition(
        id: 'bolt_item',
        name: 'Bolt',
        category: 'character',
      ),
      const ItemDefinition(id: 'pip_item', name: 'Pip', category: 'character'),
      const ItemDefinition(id: 'sticker', name: 'S', category: 'sticker'),
      wear('hat', 'head'),
      wear('cap', 'head'),
      wear('glasses', 'face'),
      wear('antenna', 'head', only: ['bolt']),
      wear('boots', 'feet'),
      wear('tall_coat', 'neck', bodies: ['tall']),
    ],
    characters: const [
      CharacterDefinition(
        id: 'bolt',
        name: 'Bolt',
        unlockItemId: 'bolt_item',
        baseAssetId: 'a',
        bodyType: 'boxy',
        slots: ['head', 'face', 'neck'],
        animations: {
          'idle': CharacterAnimation(name: 'idle'),
          'wave': CharacterAnimation(name: 'wave', preset: 'wiggle'),
        },
      ),
      CharacterDefinition(
        id: 'pip',
        name: 'Pip',
        unlockItemId: 'pip_item',
        baseAssetId: 'a',
        bodyType: 'round',
        slots: ['head', 'face', 'feet'],
      ),
    ],
  );
}

void main() {
  late InMemoryRepository repo;
  late CharacterEngine engine;
  final catalog = _catalog();

  Future<void> own(String id) => repo.saveInventoryEntry(
    InventoryEntry(
      profileId: 'p1',
      itemId: id,
      quantity: 1,
      acquiredAt: fixedNow,
      origin: 'test',
    ),
  );

  setUp(() async {
    repo = InMemoryRepository();
    for (final id in ['p1', 'p2']) {
      await repo.saveProfile(
        Profile(
          id: id,
          displayName: id,
          createdAt: fixedNow,
          updatedAt: fixedNow,
        ),
      );
    }
    engine = CharacterEngine(
      repository: repo,
      catalog: catalog,
      clock: () => fixedNow,
    );
  });

  test('the catalog is consistent', () {
    expect(catalog.validate(), isEmpty);
  });

  group('unlocking and selection', () {
    test('a character unlocks when its item is owned', () async {
      expect(await engine.ownedCharacters('p1'), isEmpty);
      await own('bolt_item');
      expect((await engine.ownedCharacters('p1')).map((c) => c.id), ['bolt']);
      await own('pip_item');
      expect((await engine.ownedCharacters('p1')).map((c) => c.id), [
        'bolt',
        'pip',
      ]);
    });

    test('no active character until one is unlocked, then the first', () async {
      expect(await engine.activeCharacterId('p1'), isNull);
      await own('pip_item');
      expect(await engine.activeCharacterId('p1'), 'pip');
    });

    test('select requires ownership and persists', () async {
      await own('bolt_item');
      expect(await engine.select('p1', 'pip'), isFalse);
      await own('pip_item');
      expect(await engine.select('p1', 'pip'), isTrue);
      expect(await engine.activeCharacterId('p1'), 'pip');
      expect(await engine.select('p1', 'ghost'), isFalse);
    });

    test('profiles are independent', () async {
      await own('bolt_item');
      expect(await engine.ownedCharacters('p2'), isEmpty);
      expect(await engine.instance('p2', 'bolt'), isNull);
    });
  });

  group('customization rules', () {
    setUp(() async {
      await own('bolt_item');
      await own('pip_item');
      for (final i in [
        'hat',
        'cap',
        'glasses',
        'antenna',
        'boots',
        'tall_coat',
        'sticker',
      ]) {
        await own(i);
      }
    });

    test('compatible items can be equipped and are persisted', () async {
      final r = await engine.equip('p1', 'bolt', 'hat');
      expect(r.isOk, isTrue);
      expect(r.instance!.equipped, {'head': 'hat'});
      final again = (await engine.instance('p1', 'bolt'))!;
      expect(again.equipped, {'head': 'hat'});
      expect(again.history.single.action, 'equip');
      expect((await repo.getInventoryEntry('p1', 'hat'))!.lastUsedAt, fixedNow);
    });

    test('an equipped slot is replaced and the old item reported', () async {
      await engine.equip('p1', 'bolt', 'hat');
      final r = await engine.equip('p1', 'bolt', 'cap');
      expect(r.replacedItemId, 'hat');
      expect(r.instance!.equipped, {'head': 'cap'});
      final same = await engine.equip('p1', 'bolt', 'cap');
      expect(same.replacedItemId, isNull);
    });

    test('rejections explain why', () async {
      Future<EquipRejection?> why(String c, String i) async =>
          (await engine.equip('p1', c, i)).rejection;

      expect(await why('bolt', 'boots'), EquipRejection.slotUnsupported);
      expect(await why('pip', 'boots'), isNull);
      expect(await why('bolt', 'tall_coat'), EquipRejection.bodyTypeMismatch);
      expect(
        await why('pip', 'antenna'),
        EquipRejection.exclusiveToOtherCharacter,
      );
      expect(await why('bolt', 'antenna'), isNull);
      expect(await why('bolt', 'sticker'), EquipRejection.notWearable);
      expect(await why('bolt', 'nope'), EquipRejection.unknownItem);
      expect(await why('ghost', 'hat'), EquipRejection.unknownCharacter);
    });

    test('items must be owned and the character unlocked', () async {
      final fresh = InMemoryRepository();
      await fresh.saveProfile(
        Profile(
          id: 'p1',
          displayName: 'p1',
          createdAt: fixedNow,
          updatedAt: fixedNow,
        ),
      );
      final e = CharacterEngine(
        repository: fresh,
        catalog: catalog,
        clock: () => fixedNow,
      );
      expect(
        (await e.equip('p1', 'bolt', 'hat')).rejection,
        EquipRejection.characterNotOwned,
      );
      await fresh.saveInventoryEntry(
        InventoryEntry(
          profileId: 'p1',
          itemId: 'bolt_item',
          quantity: 1,
          acquiredAt: fixedNow,
          origin: 't',
        ),
      );
      expect(
        (await e.equip('p1', 'bolt', 'hat')).rejection,
        EquipRejection.itemNotOwned,
      );
    });

    test('rejected attempts change nothing', () async {
      await engine.equip('p1', 'bolt', 'hat');
      await engine.equip('p1', 'bolt', 'boots');
      final inst = (await engine.instance('p1', 'bolt'))!;
      expect(inst.equipped, {'head': 'hat'});
      expect(inst.history.length, 1);
    });

    test('unequip removes the item and is idempotent', () async {
      await engine.equip('p1', 'bolt', 'hat');
      final r = await engine.unequip('p1', 'bolt', 'head');
      expect(r.isOk, isTrue);
      expect(r.instance!.equipped, isEmpty);
      final again = await engine.unequip('p1', 'bolt', 'head');
      expect(again.isOk, isTrue);
      expect(
        (await engine.instance('p1', 'bolt'))!.history.map((h) => h.action),
        ['equip', 'unequip'],
      );
    });

    test('each character keeps its own outfit', () async {
      await engine.equip('p1', 'bolt', 'hat');
      await engine.equip('p1', 'pip', 'cap');
      expect((await engine.instance('p1', 'bolt'))!.equipped['head'], 'hat');
      expect((await engine.instance('p1', 'pip'))!.equipped['head'], 'cap');
    });

    test('wearablesFor lists only owned, compatible items', () async {
      Future<Set<String>> ids(String c, {String? slot}) async =>
          (await engine.wearablesFor(
            'p1',
            c,
            slot: slot,
          )).map((i) => i.id).toSet();
      expect(await ids('bolt'), {'hat', 'cap', 'glasses', 'antenna'});
      expect(await ids('pip'), {'hat', 'cap', 'glasses', 'boots'});
      expect(await ids('bolt', slot: 'head'), {'hat', 'cap', 'antenna'});
    });

    test('history is capped and keeps the newest entries', () async {
      for (var i = 0; i < 60; i++) {
        await engine.equip('p1', 'bolt', i.isEven ? 'hat' : 'cap');
      }
      final h = (await engine.instance('p1', 'bolt'))!.history;
      expect(h.length, 50);
    });

    test('concurrent equips never lose an update', () async {
      await Future.wait([
        engine.equip('p1', 'bolt', 'hat'),
        engine.equip('p1', 'bolt', 'glasses'),
      ]);
      expect((await engine.instance('p1', 'bolt'))!.equipped, {
        'head': 'hat',
        'face': 'glasses',
      });
    });

    test('stored outfits survive an engine restart', () async {
      await engine.equip('p1', 'pip', 'boots');
      final other = CharacterEngine(repository: repo, catalog: catalog);
      expect((await other.instance('p1', 'pip'))!.equipped, {'feet': 'boots'});
    });
  });

  group('animations', () {
    test('defined animations are returned', () {
      expect(engine.animation('bolt', 'wave').preset, 'wiggle');
    });

    test(
      'missing animations fall back along the chain, then to a still pose',
      () {
        expect(engine.animation('bolt', 'celebrate').name, 'wave');
        expect(engine.animation('bolt', 'dance').name, 'wave');
        expect(engine.animation('pip', 'wave').preset, 'none');
        expect(engine.animation('pip', 'unheard_of').preset, 'none');
        expect(engine.animation('ghost', 'wave').preset, 'none');
      },
    );
  });

  group('catalog validation', () {
    test('dangling character and equip references are reported', () {
      final bad = ContentCatalog(
        items: const [
          ItemDefinition(
            id: 'i',
            name: 'i',
            category: 'x',
            attributes: {
              'equip': {
                'slot': 'head',
                'overlay': 'ghost',
                'characters': ['nobody'],
              },
            },
          ),
          ItemDefinition(
            id: 'broken',
            name: 'b',
            category: 'x',
            attributes: {
              'equip': {'no_slot': true},
            },
          ),
        ],
        characters: const [
          CharacterDefinition(
            id: 'c',
            name: 'C',
            unlockItemId: 'zzz',
            baseAssetId: 'nope',
            slots: ['a', 'a'],
          ),
        ],
      );
      final p = bad.validate().join('\n');
      expect(p, contains('unlock item "zzz"'));
      expect(p, contains('missing asset "nope"'));
      expect(p, contains('lists a slot twice'));
      expect(p, contains('overlay references missing asset "ghost"'));
      expect(p, contains('unknown character "nobody"'));
      expect(p, contains('invalid equip data'));
    });

    test('character JSON round trip', () {
      final json = catalog.toJson();
      final again = ContentCatalog.fromJson(json);
      expect(again.toJson(), json);
      expect(
        again.character('bolt')!.resolveAnimation('wave').preset,
        'wiggle',
      );
    });
  });
}
