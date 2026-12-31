import 'catalog.dart';
import 'json_reader.dart';

/// Animation presets a 2D renderer must support. Presets need no assets, so
/// every character can animate. `none` is a still pose.
const animationPresets = ['none', 'bounce', 'wiggle', 'spin', 'pulse'];

/// One named animation of a character (`idle`, `wave`, `celebrate`...).
class CharacterAnimation {
  /// Creates an animation.
  const CharacterAnimation({
    required this.name,
    this.preset = 'none',
    this.durationMs = 800,
    this.loop = false,
  });

  /// Parses an animation.
  factory CharacterAnimation.fromJson(JsonReader r) => CharacterAnimation(
    name: r.string('name'),
    preset: r.oneOf('preset', animationPresets, fallback: 'none'),
    durationMs: r.optInt('duration_ms', 800),
    loop: r.optBool('loop', false),
  );

  /// Animation name.
  final String name;

  /// One of [animationPresets].
  final String preset;

  /// Length of one cycle.
  final int durationMs;

  /// Repeat until replaced.
  final bool loop;

  /// The still pose used when nothing else is available.
  static const still = CharacterAnimation(name: 'idle');

  /// JSON form.
  Map<String, Object?> toJson() => {
    'name': name,
    'preset': preset,
    'duration_ms': durationMs,
    'loop': loop,
  };
}

/// A playable character. It is unlocked by owning [unlockItemId].
class CharacterDefinition {
  /// Creates a definition.
  const CharacterDefinition({
    required this.id,
    required this.name,
    required this.unlockItemId,
    required this.baseAssetId,
    this.description = '',
    this.bodyType = 'standard',
    this.slots = const [],
    this.previewAssetId,
    this.animations = const {},
  });

  /// Parses a definition.
  factory CharacterDefinition.fromJson(JsonReader r) => CharacterDefinition(
    id: r.string('id'),
    name: r.string('name'),
    description: r.optString('description') ?? '',
    unlockItemId: r.string('unlock_item'),
    bodyType: r.optString('body_type') ?? 'standard',
    slots: r.strings('slots'),
    baseAssetId: r.string('base'),
    previewAssetId: r.optString('preview'),
    animations: {
      for (final a in r.objects('animations'))
        a.string('name'): CharacterAnimation.fromJson(a),
    },
  );

  /// Stable id.
  final String id;

  /// Display name.
  final String name;

  /// Short description.
  final String description;

  /// Inventory item whose ownership unlocks this character.
  final String unlockItemId;

  /// Body type used for wearable compatibility.
  final String bodyType;

  /// Slots this character can fill (for example `head`, `face`, `feet`).
  final List<String> slots;

  /// Asset id of the base illustration.
  final String baseAssetId;

  /// Asset id of a card preview; falls back to [baseAssetId].
  final String? previewAssetId;

  /// Animations by name.
  final Map<String, CharacterAnimation> animations;

  static const _fallbacks = {
    'celebrate': 'wave',
    'dance': 'celebrate',
    'play': 'dance',
    'wave': 'idle',
  };

  /// Finds [name], or the nearest defined fallback, or a still pose. Never
  /// returns null, so UI code does not need to check support.
  CharacterAnimation resolveAnimation(String name) {
    var n = name;
    for (var i = 0; i < 8; i++) {
      final a = animations[n];
      if (a != null) return a;
      final next = _fallbacks[n];
      if (next == null) break;
      n = next;
    }
    return animations['idle'] ?? CharacterAnimation.still;
  }

  /// JSON form.
  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'description': description,
    'unlock_item': unlockItemId,
    'body_type': bodyType,
    'slots': slots,
    'base': baseAssetId,
    if (previewAssetId != null) 'preview': previewAssetId,
    'animations': [for (final a in animations.values) a.toJson()],
  };
}

/// How a wearable fits. Stored under `attributes.equip` of an item.
class EquipSpec {
  /// Creates a spec.
  const EquipSpec({
    required this.slot,
    this.bodyTypes = const [],
    this.characterIds = const [],
    this.overlayAssetId,
    this.z = 10,
  });

  /// Parses a spec.
  factory EquipSpec.fromJson(JsonReader r) => EquipSpec(
    slot: r.string('slot'),
    bodyTypes: r.strings('body_types'),
    characterIds: r.strings('characters'),
    overlayAssetId: r.optString('overlay'),
    z: r.optInt('z', 10),
  );

  /// The spec of [item], or null when it is not wearable.
  static EquipSpec? of(ItemDefinition item) {
    final raw = item.attributes['equip'];
    if (raw == null) return null;
    return EquipSpec.fromJson(JsonReader.of(raw, 'item[${item.id}].equip'));
  }

  /// Slot the item occupies.
  final String slot;

  /// Body types it fits; empty means all.
  final List<String> bodyTypes;

  /// Only these characters may wear it; empty means all.
  final List<String> characterIds;

  /// Asset drawn over (or under, when [z] is negative) the base illustration.
  /// It must use the same canvas size as the character base.
  final String? overlayAssetId;

  /// Draw order. Base is 0. Negative draws behind.
  final int z;
}
