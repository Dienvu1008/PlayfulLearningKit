import 'characters.dart';
import 'json_reader.dart';
import 'rooms.dart';

/// Who made an asset and under which terms it may be used.
class AssetProvenance {
  /// Creates provenance data.
  const AssetProvenance({
    required this.creator,
    required this.source,
    required this.license,
    this.attribution,
    this.modifications,
  });

  /// Parses provenance.
  factory AssetProvenance.fromJson(JsonReader r) => AssetProvenance(
    creator: r.string('creator'),
    source: r.string('source'),
    license: r.string('license'),
    attribution: r.optString('attribution'),
    modifications: r.optString('modifications'),
  );

  /// Author name.
  final String creator;

  /// Where the asset came from (`original` for assets made for this project).
  final String source;

  /// SPDX identifier or license name.
  final String license;

  /// Required attribution text, if any.
  final String? attribution;

  /// Description of changes made to the original.
  final String? modifications;

  /// JSON form.
  Map<String, Object?> toJson() => {
    'creator': creator,
    'source': source,
    'license': license,
    if (attribution != null) 'attribution': attribution,
    if (modifications != null) 'modifications': modifications,
  };
}

/// Reference to one asset file inside a content pack.
class AssetRef {
  /// Creates a reference.
  const AssetRef({
    required this.id,
    required this.path,
    required this.format,
    this.sha256,
    this.bytes,
    this.width,
    this.height,
    this.provenance,
  });

  /// Parses a reference.
  factory AssetRef.fromJson(JsonReader r) {
    final p = r.object('provenance');
    return AssetRef(
      id: r.string('id'),
      path: r.string('path'),
      format: r.oneOf('format', formats),
      sha256: r.optString('sha256'),
      bytes: r.has('bytes') ? r.integer('bytes') : null,
      width: r.has('width') ? r.integer('width') : null,
      height: r.has('height') ? r.integer('height') : null,
      provenance: p == null ? null : AssetProvenance.fromJson(p),
    );
  }

  /// Supported formats.
  static const formats = ['svg', 'png', 'webp', 'jpg', 'glb', 'gltf'];

  /// Unique within its pack.
  final String id;

  /// Path relative to the pack root, using forward slashes.
  final String path;

  /// File format.
  final String format;

  /// Hex SHA-256 of the file.
  final String? sha256;

  /// File size in bytes.
  final int? bytes;

  /// Intrinsic pixel width where applicable.
  final int? width;

  /// Intrinsic pixel height where applicable.
  final int? height;

  /// License and origin.
  final AssetProvenance? provenance;

  /// JSON form.
  Map<String, Object?> toJson() => {
    'id': id,
    'path': path,
    'format': format,
    if (sha256 != null) 'sha256': sha256,
    if (bytes != null) 'bytes': bytes,
    if (width != null) 'width': width,
    if (height != null) 'height': height,
    if (provenance != null) 'provenance': provenance!.toJson(),
  };
}

/// A collectible item definition. Immutable once published; change the
/// content by shipping a new pack version, never by reusing an id.
class ItemDefinition {
  /// Creates an item.
  const ItemDefinition({
    required this.id,
    required this.name,
    required this.category,
    this.description = '',
    this.tags = const [],
    this.rarity = 'common',
    this.thumbnailAssetId,
    this.assetIds = const [],
    this.stackable = false,
    this.attributes = const {},
  });

  /// Parses an item.
  factory ItemDefinition.fromJson(JsonReader r) => ItemDefinition(
    id: r.string('id'),
    name: r.string('name'),
    category: r.string('category'),
    description: r.optString('description') ?? '',
    tags: r.strings('tags'),
    rarity: r.optString('rarity') ?? 'common',
    thumbnailAssetId: r.optString('thumbnail'),
    assetIds: r.strings('assets'),
    stackable: r.optBool('stackable', false),
    attributes: r.freeMap('attributes'),
  );

  /// Stable identifier.
  final String id;

  /// Display name.
  final String name;

  /// Free-form category such as `sticker`, `badge`, `character`, `hat`.
  final String category;

  /// Short description.
  final String description;

  /// Search and filter tags.
  final List<String> tags;

  /// Descriptive label only. Never influences how items are granted.
  final String rarity;

  /// Asset id of the thumbnail.
  final String? thumbnailAssetId;

  /// Presentation asset ids.
  final List<String> assetIds;

  /// When true a repeat grant increases quantity; otherwise it is ignored.
  final bool stackable;

  /// Extension attributes (slots, compatibility, interactions...).
  final Map<String, Object?> attributes;

  /// JSON form.
  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'category': category,
    'description': description,
    'tags': tags,
    'rarity': rarity,
    if (thumbnailAssetId != null) 'thumbnail': thumbnailAssetId,
    'assets': assetIds,
    'stackable': stackable,
    if (attributes.isNotEmpty) 'attributes': attributes,
  };
}

/// A named set of items. Completing it can trigger rewards.
class CollectionDefinition {
  /// Creates a collection.
  const CollectionDefinition({
    required this.id,
    required this.name,
    required this.itemIds,
    this.description = '',
    this.thumbnailAssetId,
    this.rewards = const [],
  });

  /// Parses a collection. [parseGrants] reads reward grants.
  factory CollectionDefinition.fromJson(
    JsonReader r,
    List<RewardGrantSpec> Function(JsonReader, String) parseGrants,
  ) => CollectionDefinition(
    id: r.string('id'),
    name: r.string('name'),
    description: r.optString('description') ?? '',
    thumbnailAssetId: r.optString('thumbnail'),
    itemIds: r.strings('items'),
    rewards: parseGrants(r, 'rewards'),
  );

  /// Stable identifier.
  final String id;

  /// Display name.
  final String name;

  /// Short description.
  final String description;

  /// Asset id of the thumbnail.
  final String? thumbnailAssetId;

  /// Items belonging to the collection.
  final List<String> itemIds;

  /// Grants given once when every item is owned.
  final List<RewardGrantSpec> rewards;

  /// JSON form.
  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'description': description,
    if (thumbnailAssetId != null) 'thumbnail': thumbnailAssetId,
    'items': itemIds,
    'rewards': [for (final g in rewards) g.toJson()],
  };
}

/// Something granted to a profile: XP or an item.
///
/// Declared here so catalog and rules share it without a cycle.
class RewardGrantSpec {
  /// XP grant.
  const RewardGrantSpec.xp(int amount)
    : type = 'xp',
      xp = amount,
      itemId = null,
      quantity = 1;

  /// Item grant.
  const RewardGrantSpec.item(String this.itemId, {this.quantity = 1})
    : type = 'item',
      xp = 0;

  /// Parses `{"type":"xp","amount":50}` or `{"type":"item","item":"id"}`.
  factory RewardGrantSpec.fromJson(JsonReader r) {
    final type = r.oneOf('type', ['xp', 'item']);
    if (type == 'xp') {
      final amount = r.integer('amount');
      if (amount < 0) {
        throw ConfigException('${r.path}.amount', 'XP must not be negative');
      }
      return RewardGrantSpec.xp(amount);
    }
    final q = r.optInt('quantity', 1);
    if (q < 1) throw ConfigException('${r.path}.quantity', 'must be >= 1');
    return RewardGrantSpec.item(r.string('item'), quantity: q);
  }

  /// `xp` or `item`.
  final String type;

  /// XP amount for `xp` grants.
  final int xp;

  /// Item id for `item` grants.
  final String? itemId;

  /// Item quantity.
  final int quantity;

  /// JSON form.
  Map<String, Object?> toJson() => type == 'xp'
      ? {'type': 'xp', 'amount': xp}
      : {'type': 'item', 'item': itemId, 'quantity': quantity};
}

/// A versioned set of definitions, usually loaded from a content pack.
class ContentCatalog {
  /// Creates a catalog and indexes it.
  ContentCatalog({
    this.packId = 'empty',
    this.version = '0.0.0',
    this.schemaVersion = currentSchemaVersion,
    List<ItemDefinition> items = const [],
    List<CollectionDefinition> collections = const [],
    List<AssetRef> assets = const [],
    List<CharacterDefinition> characters = const [],
    List<RoomDefinition> rooms = const [],
  }) : items = List.unmodifiable(items),
       collections = List.unmodifiable(collections),
       assets = List.unmodifiable(assets),
       characters = List.unmodifiable(characters),
       rooms = List.unmodifiable(rooms),
       _roomsById = {for (final r in rooms) r.id: r},
       _itemsById = {for (final i in items) i.id: i},
       _collectionsById = {for (final c in collections) c.id: c},
       _charactersById = {for (final c in characters) c.id: c},
       _assetsById = {for (final a in assets) a.id: a};

  /// An empty catalog.
  factory ContentCatalog.empty() => ContentCatalog();

  /// Parses a catalog document.
  factory ContentCatalog.fromJson(Map<String, Object?> json) {
    final r = JsonReader(json, 'catalog');
    final v = r.integer('schema_version');
    if (v != currentSchemaVersion) {
      throw ConfigException('catalog.schema_version', 'unsupported version $v');
    }
    return ContentCatalog(
      packId: r.string('pack_id'),
      version: r.string('version'),
      schemaVersion: v,
      items: [for (final i in r.objects('items')) ItemDefinition.fromJson(i)],
      collections: [
        for (final c in r.objects('collections'))
          CollectionDefinition.fromJson(c, _grants),
      ],
      assets: [for (final a in r.objects('assets')) AssetRef.fromJson(a)],
      characters: [
        for (final c in r.objects('characters'))
          CharacterDefinition.fromJson(c),
      ],
      rooms: [for (final x in r.objects('rooms')) RoomDefinition.fromJson(x)],
    );
  }

  /// Latest catalog schema version.
  static const currentSchemaVersion = 1;

  static List<RewardGrantSpec> _grants(JsonReader r, String key) => [
    for (final g in r.objects(key)) RewardGrantSpec.fromJson(g),
  ];

  /// Pack identifier.
  final String packId;

  /// Pack version (semantic version string).
  final String version;

  /// Schema version of the catalog format.
  final int schemaVersion;

  /// Items.
  final List<ItemDefinition> items;

  /// Collections.
  final List<CollectionDefinition> collections;

  /// Assets.
  final List<AssetRef> assets;

  /// Characters.
  final List<CharacterDefinition> characters;

  /// Rooms.
  final List<RoomDefinition> rooms;
  final Map<String, RoomDefinition> _roomsById;

  /// Room by id, or null.
  RoomDefinition? room(String id) => _roomsById[id];

  final Map<String, ItemDefinition> _itemsById;
  final Map<String, CollectionDefinition> _collectionsById;
  final Map<String, CharacterDefinition> _charactersById;
  final Map<String, AssetRef> _assetsById;

  /// Character by id, or null.
  CharacterDefinition? character(String id) => _charactersById[id];

  /// Item by id, or null.
  ItemDefinition? item(String id) => _itemsById[id];

  /// Collection by id, or null.
  CollectionDefinition? collection(String id) => _collectionsById[id];

  /// Asset by id, or null.
  AssetRef? asset(String id) => _assetsById[id];

  /// Collections that contain [itemId].
  Iterable<CollectionDefinition> collectionsWith(String itemId) =>
      collections.where((c) => c.itemIds.contains(itemId));

  /// Structural problems: duplicate ids and dangling references.
  List<String> validate() {
    final problems = <String>[];
    void dupes(String kind, Iterable<String> ids) {
      final seen = <String>{};
      for (final id in ids) {
        if (!seen.add(id)) problems.add('duplicate $kind id "$id"');
      }
    }

    dupes('item', items.map((e) => e.id));
    dupes('collection', collections.map((e) => e.id));
    dupes('asset', assets.map((e) => e.id));
    dupes('character', characters.map((e) => e.id));
    dupes('room', rooms.map((e) => e.id));
    for (final r in rooms) {
      if (_assetsById[r.backgroundAssetId] == null) {
        problems.add(
          'room "${r.id}" references missing asset "${r.backgroundAssetId}"',
        );
      }
      final u = r.unlockItemId;
      if (u != null && _itemsById[u] == null) {
        problems.add('room "${r.id}" unlock item "$u" does not exist');
      }
      dupes('area in room "${r.id}"', r.areas.map((a) => a.id));
      if (r.areas.isEmpty) problems.add('room "${r.id}" has no areas');
    }
    for (final c in characters) {
      if (_itemsById[c.unlockItemId] == null) {
        problems.add(
          'character "${c.id}" unlock item "${c.unlockItemId}" does not exist',
        );
      }
      for (final a in [
        c.baseAssetId,
        if (c.previewAssetId != null) c.previewAssetId!,
      ]) {
        if (_assetsById[a] == null) {
          problems.add('character "${c.id}" references missing asset "$a"');
        }
      }
      if (c.slots.toSet().length != c.slots.length) {
        problems.add('character "${c.id}" lists a slot twice');
      }
    }
    for (final i in items) {
      try {
        final spec = EquipSpec.of(i);
        if (spec != null) {
          final o = spec.overlayAssetId;
          if (o != null && _assetsById[o] == null) {
            problems.add(
              'item "${i.id}" equip overlay references missing asset "$o"',
            );
          }
          for (final c in spec.characterIds) {
            if (_charactersById[c] == null) {
              problems.add(
                'item "${i.id}" is exclusive to unknown character "$c"',
              );
            }
          }
        }
      } on ConfigException catch (e) {
        problems.add(
          'item "${i.id}" has invalid equip data: ${e.path} ${e.message}',
        );
      }
      try {
        PlaceSpec.of(i);
      } on ConfigException catch (e) {
        problems.add(
          'item "${i.id}" has invalid place data: ${e.path} ${e.message}',
        );
      }
    }
    for (final i in items) {
      for (final a in [
        if (i.thumbnailAssetId != null) i.thumbnailAssetId!,
        ...i.assetIds,
      ]) {
        if (_assetsById[a] == null) {
          problems.add('item "${i.id}" references missing asset "$a"');
        }
      }
    }
    for (final c in collections) {
      if (c.itemIds.isEmpty) problems.add('collection "${c.id}" has no items');
      for (final id in c.itemIds) {
        if (_itemsById[id] == null) {
          problems.add('collection "${c.id}" references missing item "$id"');
        }
      }
      for (final g in c.rewards) {
        if (g.type == 'item' && _itemsById[g.itemId] == null) {
          problems.add(
            'collection "${c.id}" reward references missing item "${g.itemId}"',
          );
        }
      }
      final t = c.thumbnailAssetId;
      if (t != null && _assetsById[t] == null) {
        problems.add('collection "${c.id}" references missing asset "$t"');
      }
    }
    return problems;
  }

  /// JSON form.
  Map<String, Object?> toJson() => {
    'schema_version': schemaVersion,
    'pack_id': packId,
    'version': version,
    'items': [for (final i in items) i.toJson()],
    'collections': [for (final c in collections) c.toJson()],
    'assets': [for (final a in assets) a.toJson()],
    'characters': [for (final c in characters) c.toJson()],
    'rooms': [for (final r in rooms) r.toJson()],
  };
}
