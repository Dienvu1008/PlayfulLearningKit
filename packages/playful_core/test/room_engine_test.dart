import 'package:playful_core/playful_core.dart';
import 'package:test/test.dart';

import 'fixtures.dart';

ContentCatalog _catalog({List<RoomDefinition>? rooms}) {
  ItemDefinition furniture(
    String id,
    List<String> kinds,
    double width, {
    String asset = 'sq',
    bool stackable = false,
    Map<String, Object?>? interaction,
  }) => ItemDefinition(
    id: id,
    name: id,
    category: 'furniture',
    assetIds: [asset],
    stackable: stackable,
    attributes: {
      'place': {'areas': kinds, 'width': width, 'interaction': ?interaction},
    },
  );
  return ContentCatalog(
    assets: const [
      AssetRef(id: 'bg', path: 'bg.svg', format: 'svg'),
      AssetRef(
        id: 'sq',
        path: 'sq.svg',
        format: 'svg',
        width: 100,
        height: 100,
      ),
      AssetRef(
        id: 'wide',
        path: 'w.svg',
        format: 'svg',
        width: 200,
        height: 100,
      ),
    ],
    items: [
      const ItemDefinition(
        id: 'room_key',
        name: 'Key',
        category: 'environment',
      ),
      const ItemDefinition(id: 'sticker', name: 'S', category: 'sticker'),
      furniture('bed', ['floor'], .3, asset: 'wide'),
      furniture(
        'lamp',
        ['floor'],
        .1,
        interaction: {'preset': 'pulse', 'message': 'Click!'},
      ),
      furniture('poster', ['wall'], .2),
      furniture('cushion', ['floor'], .08, stackable: true),
    ],
    rooms:
        rooms ??
        const [
          RoomDefinition(
            id: 'bedroom',
            name: 'Bedroom',
            backgroundAssetId: 'bg',
            areas: [
              RoomArea(
                id: 'wall',
                kind: 'wall',
                rect: NormRect(0, 0.05, 1, 0.5),
              ),
              RoomArea(
                id: 'floor',
                kind: 'floor',
                rect: NormRect(0, 0.6, 1, 0.4),
              ),
            ],
          ),
          RoomDefinition(
            id: 'attic',
            name: 'Attic',
            backgroundAssetId: 'bg',
            unlockItemId: 'room_key',
            areas: [
              RoomArea(
                id: 'floor',
                kind: 'floor',
                rect: NormRect(0, 0.6, 1, 0.4),
              ),
            ],
          ),
        ],
  );
}

void main() {
  late InMemoryRepository repo;
  late RoomEngine engine;
  final catalog = _catalog();

  Future<void> own(String id, {int qty = 1}) => repo.saveInventoryEntry(
    InventoryEntry(
      profileId: 'p1',
      itemId: id,
      quantity: qty,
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
    engine = RoomEngine(
      repository: repo,
      catalog: catalog,
      clock: () => fixedNow,
    );
    for (final i in ['bed', 'lamp', 'poster', 'sticker']) {
      await own(i);
    }
  });

  test('catalog is consistent and round trips', () {
    expect(catalog.validate(), isEmpty);
    expect(
      ContentCatalog.fromJson(catalog.toJson()).toJson(),
      catalog.toJson(),
    );
  });

  group('rooms and tray', () {
    test('locked rooms need their unlock item', () async {
      expect((await engine.availableRooms('p1')).map((r) => r.id), ['bedroom']);
      await own('room_key');
      expect((await engine.availableRooms('p1')).map((r) => r.id), [
        'bedroom',
        'attic',
      ]);
    });

    test('the tray lists owned placeable items with copies left', () async {
      await own('cushion', qty: 3);
      final t = {
        for (final e in (await engine.tray('p1', 'bedroom')).entries)
          e.key.id: e.value,
      };
      expect(t, {'bed': 1, 'lamp': 1, 'poster': 1, 'cushion': 3});
    });
  });

  group('placement rules', () {
    test('floor items land with their bottom edge on the floor', () async {
      final r = await engine.place('p1', 'bedroom', 'lamp', 0.5, 0.2);
      expect(r.isOk, isTrue);
      final p = r.placement!;
      final fp = engine.footprint(
        catalog.room('bedroom')!,
        catalog.item('lamp')!,
      );
      expect(p.y + fp.h / 2, greaterThanOrEqualTo(0.6));
      expect(p.x, 0.5);
    });

    test(
      'wall items land on the wall even when dropped on the floor',
      () async {
        final r = await engine.place('p1', 'bedroom', 'poster', 0.5, 0.9);
        final fp = engine.footprint(
          catalog.room('bedroom')!,
          catalog.item('poster')!,
        );
        expect(r.placement!.y, lessThanOrEqualTo(0.55));
        expect(r.placement!.y - fp.h / 2, greaterThanOrEqualTo(0));
      },
    );

    test('objects never leave the room', () async {
      final r = await engine.place('p1', 'bedroom', 'bed', 0.0, 2.0);
      final fp = engine.footprint(
        catalog.room('bedroom')!,
        catalog.item('bed')!,
      );
      expect(fp.w, 0.3);
      expect(fp.h, closeTo(0.3 * 0.5 * 4 / 3, 1e-9));
      expect(r.placement!.x, closeTo(fp.w / 2, 1e-9));
      expect(r.placement!.y + fp.h / 2, lessThanOrEqualTo(1.0 + 1e-9));
    });

    test('a legal drop position is kept exactly', () async {
      final r = await engine.place('p1', 'bedroom', 'lamp', 0.4, 0.8);
      expect([r.placement!.x, r.placement!.y], [0.4, 0.8]);
    });

    test('rejections', () async {
      Future<PlaceRejection?> why(String room, String item) async =>
          (await engine.place('p1', room, item, .5, .8)).rejection;
      expect(await why('nowhere', 'lamp'), PlaceRejection.unknownRoom);
      expect(await why('attic', 'lamp'), PlaceRejection.roomLocked);
      expect(await why('bedroom', 'nope'), PlaceRejection.unknownItem);
      expect(await why('bedroom', 'cushion'), PlaceRejection.itemNotOwned);
      expect(await why('bedroom', 'sticker'), PlaceRejection.notPlaceable);
      await engine.place('p1', 'bedroom', 'lamp', .5, .8);
      expect(await why('bedroom', 'lamp'), PlaceRejection.noneLeft);
    });

    test('an item with no compatible area in the room is refused', () async {
      final only = ContentCatalog(
        assets: catalog.assets,
        items: catalog.items,
        rooms: const [
          RoomDefinition(
            id: 'bare',
            name: 'B',
            backgroundAssetId: 'bg',
            areas: [
              RoomArea(id: 'f', kind: 'floor', rect: NormRect(0, .6, 1, .4)),
            ],
          ),
        ],
      );
      final e = RoomEngine(repository: repo, catalog: only);
      expect(
        (await e.place('p1', 'bare', 'poster', .5, .3)).rejection,
        PlaceRejection.noCompatibleArea,
      );
    });

    test('stackable items can be placed once per copy', () async {
      await own('cushion', qty: 2);
      expect(
        (await engine.place('p1', 'bedroom', 'cushion', .2, .8)).isOk,
        isTrue,
      );
      expect(
        (await engine.place('p1', 'bedroom', 'cushion', .6, .8)).isOk,
        isTrue,
      );
      expect(
        (await engine.place('p1', 'bedroom', 'cushion', .4, .9)).rejection,
        PlaceRejection.noneLeft,
      );
      expect(await engine.remaining('p1', 'cushion'), 0);
    });

    test('one copy cannot be placed in two rooms', () async {
      await own('room_key');
      await engine.place('p1', 'bedroom', 'lamp', .5, .8);
      expect(
        (await engine.place('p1', 'attic', 'lamp', .5, .8)).rejection,
        PlaceRejection.noneLeft,
      );
    });

    test('concurrent placements cannot exceed the copies owned', () async {
      final results = await Future.wait([
        for (var i = 0; i < 4; i++)
          engine.place('p1', 'bedroom', 'lamp', .1 + i * .2, .8),
      ]);
      expect(results.where((r) => r.isOk).length, 1);
      expect((await engine.layout('p1', 'bedroom')).placements.length, 1);
    });
  });

  group('editing', () {
    late String lampId;
    setUp(() async {
      lampId = (await engine.place(
        'p1',
        'bedroom',
        'lamp',
        .4,
        .8,
      )).placement!.id;
    });

    test('move keeps id and item, snaps position', () async {
      final r = await engine.move('p1', 'bedroom', lampId, .7, .9);
      expect(r.placement!.id, lampId);
      expect(r.placement!.itemId, 'lamp');
      expect(r.placement!.x, .7);
      expect((await engine.layout('p1', 'bedroom')).placements.single.x, .7);
      expect(
        (await engine.move('p1', 'bedroom', 'p99', .5, .5)).rejection,
        PlaceRejection.unknownPlacement,
      );
    });

    test('replace swaps the item in place', () async {
      final r = await engine.replace('p1', 'bedroom', lampId, 'bed');
      expect(r.isOk, isTrue);
      expect(r.placement!.id, lampId);
      expect(r.placement!.itemId, 'bed');
      expect(
        await engine.remaining('p1', 'lamp'),
        1,
        reason: 'the lamp is free again',
      );
    });

    test('a refused replace leaves the room untouched', () async {
      final before = (await engine.layout('p1', 'bedroom')).toJson();
      expect(
        (await engine.replace('p1', 'bedroom', lampId, 'cushion')).rejection,
        PlaceRejection.itemNotOwned,
      );
      expect((await engine.layout('p1', 'bedroom')).toJson(), before);
    });

    test('replacing an item with itself is allowed', () async {
      expect(
        (await engine.replace('p1', 'bedroom', lampId, 'lamp')).isOk,
        isTrue,
      );
    });

    test('remove frees the copy and is idempotent', () async {
      await engine.remove('p1', 'bedroom', lampId);
      await engine.remove('p1', 'bedroom', lampId);
      expect((await engine.layout('p1', 'bedroom')).placements, isEmpty);
      expect(await engine.remaining('p1', 'lamp'), 1);
    });

    test('ids are never reused', () async {
      await engine.remove('p1', 'bedroom', lampId);
      final again = await engine.place('p1', 'bedroom', 'lamp', .5, .8);
      expect(again.placement!.id, isNot(lampId));
    });

    test('clear empties the room', () async {
      await engine.place('p1', 'bedroom', 'bed', .5, .9);
      expect((await engine.clear('p1', 'bedroom')).placements, isEmpty);
    });
  });

  group('persistence', () {
    test(
      'layouts survive a new engine and store only normalized numbers',
      () async {
        await engine.place('p1', 'bedroom', 'bed', .3, .85);
        await engine.place('p1', 'bedroom', 'poster', .7, .25);
        final fresh = RoomEngine(repository: repo, catalog: catalog);
        final l = await fresh.layout('p1', 'bedroom');
        expect(l.placements.map((p) => p.itemId), ['bed', 'poster']);
        for (final p in l.placements) {
          expect(p.x, inInclusiveRange(0, 1));
          expect(p.y, inInclusiveRange(0, 1));
        }
        expect(RoomLayout.fromJson(l.toJson()).toJson(), l.toJson());
      },
    );

    test('profiles have separate layouts', () async {
      await engine.place('p1', 'bedroom', 'lamp', .5, .8);
      expect((await engine.layout('p2', 'bedroom')).placements, isEmpty);
    });

    test('an empty room is not written until it changes', () async {
      await engine.layout('p1', 'bedroom');
      expect(await repo.getDocument('p1', 'room', 'bedroom'), isNull);
    });
  });

  test('interactions default to a plain tap', () {
    expect(engine.interaction('lamp').preset, 'pulse');
    expect(engine.interaction('lamp').message, 'Click!');
    expect(engine.interaction('bed').preset, 'none');
    expect(engine.interaction('missing').preset, 'none');
  });

  test('catalog validation reports bad rooms and place data', () {
    final bad = ContentCatalog(
      items: const [
        ItemDefinition(
          id: 'x',
          name: 'x',
          category: 'f',
          attributes: {
            'place': {'areas': <String>[], 'width': 2},
          },
        ),
      ],
      rooms: const [
        RoomDefinition(
          id: 'r',
          name: 'R',
          backgroundAssetId: 'ghost',
          unlockItemId: 'nokey',
        ),
      ],
    );
    final p = bad.validate().join('\n');
    expect(p, contains('missing asset "ghost"'));
    expect(p, contains('unlock item "nokey"'));
    expect(p, contains('has no areas'));
    expect(p, contains('invalid place data'));
  });
}
