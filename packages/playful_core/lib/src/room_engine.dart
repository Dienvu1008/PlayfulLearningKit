import 'dart:math' as math;

import 'catalog.dart';
import 'repository.dart';
import 'rooms.dart';

/// Why a placement change was refused.
enum PlaceRejection {
  /// The room is not in the catalog.
  unknownRoom,

  /// The profile has not unlocked the room.
  roomLocked,

  /// The item is not in the catalog.
  unknownItem,

  /// The profile does not own the item.
  itemNotOwned,

  /// The item has no `place` data.
  notPlaceable,

  /// The room has no area this item can stand in.
  noCompatibleArea,

  /// All copies of the item are already placed.
  noneLeft,

  /// The placement id does not exist in this room.
  unknownPlacement,
}

/// One object in a room. [x] and [y] are the object's center in room
/// coordinates (0..1 on both axes).
class Placement {
  /// Creates a placement.
  const Placement({
    required this.id,
    required this.itemId,
    required this.x,
    required this.y,
  });

  /// Parses a stored placement.
  factory Placement.fromJson(Map<String, Object?> j) => Placement(
    id: j['id']! as String,
    itemId: j['item']! as String,
    x: (j['x']! as num).toDouble(),
    y: (j['y']! as num).toDouble(),
  );

  /// Unique within the layout.
  final String id;

  /// Item definition id.
  final String itemId;

  /// Center x.
  final double x;

  /// Center y.
  final double y;

  /// JSON form.
  Map<String, Object?> toJson() => {'id': id, 'item': itemId, 'x': x, 'y': y};
}

/// The saved arrangement of one room.
class RoomLayout {
  /// Creates a layout.
  const RoomLayout({
    required this.roomId,
    this.placements = const [],
    this.nextId = 1,
    this.updatedAt,
    this.schemaVersion = currentSchemaVersion,
  });

  /// Parses a stored document.
  factory RoomLayout.fromJson(Map<String, Object?> j) => RoomLayout(
    roomId: j['room_id']! as String,
    nextId: j['next_id'] as int? ?? 1,
    updatedAt: j['updated_at'] == null
        ? null
        : DateTime.parse(j['updated_at']! as String),
    schemaVersion: j['schema_version'] as int? ?? currentSchemaVersion,
    placements: [
      for (final p in (j['placements'] as List? ?? const []))
        Placement.fromJson((p as Map).cast<String, Object?>()),
    ],
  );

  /// Latest layout schema version.
  static const currentSchemaVersion = 1;

  /// Room this layout belongs to.
  final String roomId;

  /// Objects, in the order they were added.
  final List<Placement> placements;

  /// Counter used for the next placement id.
  final int nextId;

  /// Last save time (UTC).
  final DateTime? updatedAt;

  /// Document schema version.
  final int schemaVersion;

  /// How many copies of [itemId] are placed here.
  int count(String itemId) =>
      placements.where((p) => p.itemId == itemId).length;

  /// JSON form.
  Map<String, Object?> toJson() => {
    'schema_version': schemaVersion,
    'room_id': roomId,
    'next_id': nextId,
    'updated_at': updatedAt?.toUtc().toIso8601String(),
    'placements': [for (final p in placements) p.toJson()],
  };
}

/// Result of a placement change.
class PlaceOutcome {
  /// Success.
  const PlaceOutcome.ok(this.layout, this.placement) : rejection = null;

  /// Failure.
  const PlaceOutcome.rejected(PlaceRejection this.rejection)
    : layout = null,
      placement = null;

  /// Layout after the change.
  final RoomLayout? layout;

  /// The placed or moved object (the final, snapped position).
  final Placement? placement;

  /// Why it failed.
  final PlaceRejection? rejection;

  /// Whether the change was applied.
  bool get isOk => rejection == null;
}

/// Rules for placing owned items in rooms. Positions are normalized to the
/// room canvas, so a saved layout looks the same at any screen size.
class RoomEngine {
  /// Creates the engine.
  RoomEngine({
    required this.repository,
    required this.catalog,
    DateTime Function()? clock,
  }) : _clock = clock ?? (() => DateTime.now().toUtc());

  /// Storage.
  final PlayfulRepository repository;

  /// Definitions.
  final ContentCatalog catalog;
  final DateTime Function() _clock;
  Future<void> _tail = Future.value();

  static const _kind = 'room';

  Future<T> _serial<T>(Future<T> Function() action) {
    final run = _tail.then((_) => repository.transaction(action));
    _tail = run.then((_) {}, onError: (_) {});
    return run;
  }

  /// Rooms the profile can enter, in catalog order.
  Future<List<RoomDefinition>> availableRooms(String profileId) async {
    final owned = {
      for (final e in await repository.listInventory(profileId)) e.itemId,
    };
    return [
      for (final r in catalog.rooms)
        if (r.unlockItemId == null || owned.contains(r.unlockItemId)) r,
    ];
  }

  /// Saved layout or an empty one. Not stored until something changes.
  Future<RoomLayout> layout(String profileId, String roomId) async {
    final doc = await repository.getDocument(profileId, _kind, roomId);
    return doc == null ? RoomLayout(roomId: roomId) : RoomLayout.fromJson(doc);
  }

  /// Copies of [itemId] not yet placed in any room.
  Future<int> remaining(String profileId, String itemId) async {
    final entry = await repository.getInventoryEntry(profileId, itemId);
    if (entry == null) return 0;
    var used = 0;
    for (final d in (await repository.listDocuments(profileId, _kind)).values) {
      used += RoomLayout.fromJson(d).count(itemId);
    }
    return math.max(0, entry.quantity - used);
  }

  /// Owned, placeable items with copies left, for the item tray.
  Future<Map<ItemDefinition, int>> tray(String profileId, String roomId) async {
    final out = <ItemDefinition, int>{};
    final room = catalog.room(roomId);
    for (final e in await repository.listInventory(profileId)) {
      final item = catalog.item(e.itemId);
      final spec = item == null ? null : _spec(item);
      if (item == null || spec == null) continue;
      if (room != null && _areasFor(room, spec).isEmpty) continue;
      final left = await remaining(profileId, item.id);
      if (left > 0) out[item] = left;
    }
    return out;
  }

  PlaceSpec? _spec(ItemDefinition item) {
    try {
      return PlaceSpec.of(item);
    } on Object {
      return null;
    }
  }

  List<RoomArea> _areasFor(RoomDefinition room, PlaceSpec spec) => [
    for (final a in room.areas)
      if (spec.areaKinds.contains(a.kind)) a,
  ];

  /// Footprint of [item] in room coordinates.
  ({double w, double h}) footprint(RoomDefinition room, ItemDefinition item) {
    final spec = PlaceSpec.of(item)!;
    final asset = catalog.asset(
      item.assetIds.isNotEmpty
          ? item.assetIds.first
          : (item.thumbnailAssetId ?? ''),
    );
    final hw =
        (asset?.width != null && asset?.height != null && asset!.width! > 0)
        ? asset.height! / asset.width!
        : 1.0;
    return (w: spec.width, h: spec.width * hw * room.aspectRatio);
  }

  /// Moves the requested center to the nearest legal spot: inside the room
  /// and with the contact point inside a compatible area. Null if the room
  /// has no compatible area.
  ({double x, double y})? snap(
    RoomDefinition room,
    ItemDefinition item,
    double x,
    double y,
  ) {
    final spec = _spec(item);
    if (spec == null) return null;
    final areas = _areasFor(room, spec);
    if (areas.isEmpty) return null;
    final fp = footprint(room, item);
    final dy = spec.bottomAnchored ? fp.h / 2 : 0.0;
    double clampX(double v) => v.clamp(fp.w / 2, 1 - fp.w / 2).toDouble();
    double clampY(double v) => v.clamp(fp.h / 2, 1 - fp.h / 2).toDouble();

    final cx = clampX(x), cy = clampY(y);
    ({double x, double y})? best;
    var bestDist = double.infinity;
    for (final a in areas) {
      final r = a.rect;
      final px = cx.clamp(r.x, r.right).toDouble();
      final py = (cy + dy).clamp(r.y, r.bottom).toDouble();
      final d = (px - cx) * (px - cx) + (py - cy - dy) * (py - cy - dy);
      if (d < bestDist) {
        bestDist = d;
        best = (x: clampX(px), y: clampY(py - dy));
      }
    }
    if (best == null) return null;
    // Footprint clamping may have pushed the contact point out of every area.
    final contactY = best.y + dy;
    final ok = areas.any((a) => a.rect.contains(best!.x, contactY));
    return ok ? best : null;
  }

  Future<PlaceOutcome> _checkedPlace(
    String profileId,
    String roomId,
    String itemId,
    double x,
    double y, {
    String? movingId,
    String? replacingId,
  }) async {
    final room = catalog.room(roomId);
    if (room == null) {
      return const PlaceOutcome.rejected(PlaceRejection.unknownRoom);
    }
    if (!(await availableRooms(profileId)).any((r) => r.id == roomId)) {
      return const PlaceOutcome.rejected(PlaceRejection.roomLocked);
    }
    final item = catalog.item(itemId);
    if (item == null) {
      return const PlaceOutcome.rejected(PlaceRejection.unknownItem);
    }
    if (await repository.getInventoryEntry(profileId, itemId) == null) {
      return const PlaceOutcome.rejected(PlaceRejection.itemNotOwned);
    }
    if (_spec(item) == null) {
      return const PlaceOutcome.rejected(PlaceRejection.notPlaceable);
    }
    final current = await layout(profileId, roomId);
    final existing = movingId ?? replacingId;
    if (existing != null && !current.placements.any((p) => p.id == existing)) {
      return const PlaceOutcome.rejected(PlaceRejection.unknownPlacement);
    }
    // A move keeps the same item, so it never needs a spare copy. A replace
    // frees its old copy first.
    final needsCopy = movingId == null;
    if (needsCopy) {
      var left = await remaining(profileId, itemId);
      if (replacingId != null) {
        final old = current.placements.firstWhere((p) => p.id == replacingId);
        if (old.itemId == itemId) left += 1;
      }
      if (left < 1) return const PlaceOutcome.rejected(PlaceRejection.noneLeft);
    }
    final at = snap(room, item, x, y);
    if (at == null) {
      return const PlaceOutcome.rejected(PlaceRejection.noCompatibleArea);
    }
    final id = existing ?? 'p${current.nextId}';
    final placement = Placement(id: id, itemId: itemId, x: at.x, y: at.y);
    final list = [
      for (final p in current.placements)
        if (p.id == id) placement else p,
      if (existing == null) placement,
    ];
    final next = RoomLayout(
      roomId: roomId,
      placements: list,
      nextId: existing == null ? current.nextId + 1 : current.nextId,
      updatedAt: _clock(),
    );
    await repository.putDocument(profileId, _kind, roomId, next.toJson());
    return PlaceOutcome.ok(next, placement);
  }

  /// Places an owned copy of [itemId] near ([x], [y]), snapping to a legal
  /// spot.
  Future<PlaceOutcome> place(
    String profileId,
    String roomId,
    String itemId,
    double x,
    double y,
  ) => _serial(() => _checkedPlace(profileId, roomId, itemId, x, y));

  /// Moves an existing object, snapping to a legal spot.
  Future<PlaceOutcome> move(
    String profileId,
    String roomId,
    String placementId,
    double x,
    double y,
  ) => _serial(() async {
    final cur = await layout(profileId, roomId);
    final p = cur.placements.where((e) => e.id == placementId).firstOrNull;
    if (p == null) {
      return const PlaceOutcome.rejected(PlaceRejection.unknownPlacement);
    }
    return _checkedPlace(
      profileId,
      roomId,
      p.itemId,
      x,
      y,
      movingId: placementId,
    );
  });

  /// Swaps the item of a placement for another owned item, keeping the
  /// position as far as the new item allows. Nothing changes on rejection.
  Future<PlaceOutcome> replace(
    String profileId,
    String roomId,
    String placementId,
    String newItemId,
  ) => _serial(() async {
    final cur = await layout(profileId, roomId);
    final p = cur.placements.where((e) => e.id == placementId).firstOrNull;
    if (p == null) {
      return const PlaceOutcome.rejected(PlaceRejection.unknownPlacement);
    }
    return _checkedPlace(
      profileId,
      roomId,
      newItemId,
      p.x,
      p.y,
      replacingId: placementId,
    );
  });

  /// Removes an object. Removing something already gone succeeds.
  Future<RoomLayout> remove(
    String profileId,
    String roomId,
    String placementId,
  ) => _serial(() async {
    final cur = await layout(profileId, roomId);
    if (!cur.placements.any((p) => p.id == placementId)) return cur;
    final next = RoomLayout(
      roomId: roomId,
      placements: [
        for (final p in cur.placements)
          if (p.id != placementId) p,
      ],
      nextId: cur.nextId,
      updatedAt: _clock(),
    );
    await repository.putDocument(profileId, _kind, roomId, next.toJson());
    return next;
  });

  /// Removes every object from the room.
  Future<RoomLayout> clear(String profileId, String roomId) =>
      _serial(() async {
        final cur = await layout(profileId, roomId);
        final next = RoomLayout(
          roomId: roomId,
          nextId: cur.nextId,
          updatedAt: _clock(),
        );
        await repository.putDocument(profileId, _kind, roomId, next.toJson());
        return next;
      });

  /// The tap behavior of [itemId], or a plain "show description" default.
  InteractionSpec interaction(String itemId) {
    final item = catalog.item(itemId);
    return (item == null ? null : _spec(item)?.interaction) ??
        const InteractionSpec(preset: 'none');
  }
}
