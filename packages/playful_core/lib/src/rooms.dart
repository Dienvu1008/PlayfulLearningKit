import 'catalog.dart';
import 'json_reader.dart';

/// A rectangle in room coordinates. Both axes run from 0 to 1 over the room
/// canvas, so layouts do not depend on screen pixels.
class NormRect {
  /// Creates a rectangle.
  const NormRect(this.x, this.y, this.w, this.h);

  /// Parses `{x, y, w, h}`.
  factory NormRect.fromJson(JsonReader r) {
    final v = NormRect(
      r.optNum('x', 0),
      r.optNum('y', 0),
      r.optNum('w', 1),
      r.optNum('h', 1),
    );
    if (v.x < 0 ||
        v.y < 0 ||
        v.w <= 0 ||
        v.h <= 0 ||
        v.x + v.w > 1.0001 ||
        v.y + v.h > 1.0001) {
      throw ConfigException(r.path, 'rectangle must lie inside 0..1');
    }
    return v;
  }

  /// Left edge.
  final double x;

  /// Top edge.
  final double y;

  /// Width.
  final double w;

  /// Height.
  final double h;

  /// Right edge.
  double get right => x + w;

  /// Bottom edge.
  double get bottom => y + h;

  /// Whether the point is inside (edges included).
  bool contains(double px, double py) =>
      px >= x && px <= right && py >= y && py <= bottom;

  /// JSON form.
  Map<String, Object?> toJson() => {'x': x, 'y': y, 'w': w, 'h': h};
}

/// A region of a room where items of matching kind may be placed.
class RoomArea {
  /// Creates an area.
  const RoomArea({required this.id, required this.kind, required this.rect});

  /// Parses an area.
  factory RoomArea.fromJson(JsonReader r) => RoomArea(
    id: r.string('id'),
    kind: r.string('kind'),
    rect: NormRect.fromJson(r),
  );

  /// Id unique in the room.
  final String id;

  /// `floor`, `wall` or any label that items list in `place.areas`.
  final String kind;

  /// Extent in room coordinates.
  final NormRect rect;

  /// JSON form.
  Map<String, Object?> toJson() => {'id': id, 'kind': kind, ...rect.toJson()};
}

/// A themed room. Unlocked by owning [unlockItemId], or always when null.
class RoomDefinition {
  /// Creates a room.
  const RoomDefinition({
    required this.id,
    required this.name,
    required this.backgroundAssetId,
    this.description = '',
    this.theme = 'bedroom',
    this.aspectRatio = 4 / 3,
    this.areas = const [],
    this.unlockItemId,
  });

  /// Parses a room.
  factory RoomDefinition.fromJson(JsonReader r) {
    final ratio = r.optNum('aspect_ratio', 4 / 3);
    if (ratio < 0.5 || ratio > 3) {
      throw ConfigException(
        '${r.path}.aspect_ratio',
        'must be between 0.5 and 3',
      );
    }
    return RoomDefinition(
      id: r.string('id'),
      name: r.string('name'),
      description: r.optString('description') ?? '',
      theme: r.optString('theme') ?? 'bedroom',
      backgroundAssetId: r.string('background'),
      aspectRatio: ratio,
      unlockItemId: r.optString('unlock_item'),
      areas: [for (final a in r.objects('areas')) RoomArea.fromJson(a)],
    );
  }

  /// Stable id.
  final String id;

  /// Display name.
  final String name;

  /// Description.
  final String description;

  /// Theme label (bedroom, playroom, garden, garage...).
  final String theme;

  /// Asset id of the background. It is drawn stretched to the room box.
  final String backgroundAssetId;

  /// Width divided by height of the room canvas.
  final double aspectRatio;

  /// Placement areas.
  final List<RoomArea> areas;

  /// Item whose ownership unlocks the room.
  final String? unlockItemId;

  /// JSON form.
  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'description': description,
    'theme': theme,
    'background': backgroundAssetId,
    'aspect_ratio': aspectRatio,
    if (unlockItemId != null) 'unlock_item': unlockItemId,
    'areas': [for (final a in areas) a.toJson()],
  };
}

/// A tap behavior of a placed object.
class InteractionSpec {
  /// Creates a spec.
  const InteractionSpec({this.preset = 'bounce', this.message = ''});

  /// Parses `{preset, message}`.
  factory InteractionSpec.fromJson(JsonReader r) => InteractionSpec(
    preset: r.oneOf('preset', const [
      'none',
      'bounce',
      'wiggle',
      'spin',
      'pulse',
    ], fallback: 'none'),
    message: r.optString('message') ?? '',
  );

  /// Animation preset to play.
  final String preset;

  /// Text to show.
  final String message;
}

/// How an item can be placed. Stored under `attributes.place`.
class PlaceSpec {
  /// Creates a spec.
  const PlaceSpec({
    required this.areaKinds,
    required this.width,
    this.interaction,
  });

  /// Parses a spec.
  factory PlaceSpec.fromJson(JsonReader r) {
    final w = r.optNum('width', 0.1);
    if (w <= 0 || w > 1) {
      throw ConfigException('${r.path}.width', 'must be in (0, 1]');
    }
    final kinds = r.strings('areas');
    if (kinds.isEmpty) {
      throw ConfigException('${r.path}.areas', 'needs at least one area kind');
    }
    final i = r.object('interaction');
    return PlaceSpec(
      areaKinds: kinds,
      width: w,
      interaction: i == null ? null : InteractionSpec.fromJson(i),
    );
  }

  /// The spec of [item], or null when it cannot be placed.
  static PlaceSpec? of(ItemDefinition item) {
    final raw = item.attributes['place'];
    return raw == null
        ? null
        : PlaceSpec.fromJson(JsonReader.of(raw, 'item[${item.id}].place'));
  }

  /// Area kinds the item may stand in.
  final List<String> areaKinds;

  /// Width as a fraction of the room width. Height follows the asset ratio.
  final double width;

  /// Optional tap behavior.
  final InteractionSpec? interaction;

  /// Floor-like items touch the area with their bottom edge; others use the
  /// center. Only `floor` is bottom anchored.
  bool get bottomAnchored =>
      areaKinds.length == 1 && areaKinds.first == 'floor';
}
