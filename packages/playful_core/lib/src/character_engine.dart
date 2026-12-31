import 'catalog.dart';
import 'characters.dart';
import 'repository.dart';

/// Why a wearable could not be equipped.
enum EquipRejection {
  /// The character id is not in the catalog.
  unknownCharacter,

  /// The profile has not unlocked the character.
  characterNotOwned,

  /// The item id is not in the catalog.
  unknownItem,

  /// The profile does not own the item.
  itemNotOwned,

  /// The item has no `equip` data.
  notWearable,

  /// The character has no such slot.
  slotUnsupported,

  /// The item does not fit the character's body type.
  bodyTypeMismatch,

  /// The item is reserved for other characters.
  exclusiveToOtherCharacter,
}

/// Result of an equip or unequip call. Rejections are values, not
/// exceptions, so UIs can explain them to a child.
class EquipOutcome {
  /// Success.
  const EquipOutcome.ok(this.instance, {this.replacedItemId})
    : rejection = null;

  /// Failure.
  const EquipOutcome.rejected(EquipRejection this.rejection)
    : instance = null,
      replacedItemId = null;

  /// Updated instance on success.
  final CharacterInstance? instance;

  /// Why it failed.
  final EquipRejection? rejection;

  /// Item that was in the slot before, if it was replaced.
  final String? replacedItemId;

  /// Whether the change was applied.
  bool get isOk => rejection == null;
}

/// One entry of the customization history.
class CustomizationRecord {
  /// Creates a record.
  const CustomizationRecord({
    required this.at,
    required this.action,
    required this.slot,
    this.itemId,
  });

  /// Parses a stored record.
  factory CustomizationRecord.fromJson(Map<String, Object?> j) =>
      CustomizationRecord(
        at: DateTime.parse(j['at']! as String),
        action: j['action']! as String,
        slot: j['slot']! as String,
        itemId: j['item'] as String?,
      );

  /// Time (UTC).
  final DateTime at;

  /// `equip` or `unequip`.
  final String action;

  /// Slot.
  final String slot;

  /// Item involved.
  final String? itemId;

  /// JSON form.
  Map<String, Object?> toJson() => {
    'at': at.toUtc().toIso8601String(),
    'action': action,
    'slot': slot,
    'item': itemId,
  };
}

/// A profile's own copy of a character: what it wears.
class CharacterInstance {
  /// Creates an instance.
  const CharacterInstance({
    required this.profileId,
    required this.characterId,
    required this.createdAt,
    required this.updatedAt,
    this.equipped = const {},
    this.history = const [],
    this.schemaVersion = currentSchemaVersion,
  });

  /// Parses a stored document.
  factory CharacterInstance.fromJson(
    String profileId,
    Map<String, Object?> j,
  ) => CharacterInstance(
    profileId: profileId,
    characterId: j['character_id']! as String,
    createdAt: DateTime.parse(j['created_at']! as String),
    updatedAt: DateTime.parse(j['updated_at']! as String),
    equipped: (j['equipped'] as Map? ?? const {}).cast<String, String>(),
    history: [
      for (final h in (j['history'] as List? ?? const []))
        CustomizationRecord.fromJson((h as Map).cast<String, Object?>()),
    ],
    schemaVersion: j['schema_version'] as int? ?? currentSchemaVersion,
  );

  /// Latest document schema version.
  static const currentSchemaVersion = 1;

  /// Owner.
  final String profileId;

  /// Character definition id.
  final String characterId;

  /// Creation time (UTC).
  final DateTime createdAt;

  /// Last change (UTC).
  final DateTime updatedAt;

  /// Item id per slot.
  final Map<String, String> equipped;

  /// Most recent changes, oldest first (at most 50).
  final List<CustomizationRecord> history;

  /// Document schema version.
  final int schemaVersion;

  /// JSON form.
  Map<String, Object?> toJson() => {
    'schema_version': schemaVersion,
    'character_id': characterId,
    'created_at': createdAt.toUtc().toIso8601String(),
    'updated_at': updatedAt.toUtc().toIso8601String(),
    'equipped': equipped,
    'history': [for (final h in history) h.toJson()],
  };
}

/// Character unlocking, selection and customization rules.
///
/// Ownership comes from the inventory: owning a character's unlock item
/// unlocks it. Compatibility is decided here, never in widgets.
class CharacterEngine {
  /// Creates the engine.
  CharacterEngine({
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

  static const _kind = 'character';
  static const _prefs = 'preferences';
  static const _activeId = 'active_character';
  static const _historyLimit = 50;

  Future<T> _serial<T>(Future<T> Function() action) {
    final run = _tail.then((_) => repository.transaction(action));
    _tail = run.then((_) {}, onError: (_) {});
    return run;
  }

  /// Characters the profile has unlocked, in catalog order.
  Future<List<CharacterDefinition>> ownedCharacters(String profileId) async {
    final owned = {
      for (final e in await repository.listInventory(profileId)) e.itemId,
    };
    return [
      for (final c in catalog.characters)
        if (owned.contains(c.unlockItemId)) c,
    ];
  }

  /// The profile's copy of [characterId], or null when the character is
  /// unknown or not unlocked. A character without stored changes yields a
  /// fresh, unsaved instance.
  Future<CharacterInstance?> instance(
    String profileId,
    String characterId,
  ) async {
    final def = catalog.character(characterId);
    if (def == null) return null;
    if (await repository.getInventoryEntry(profileId, def.unlockItemId) ==
        null) {
      return null;
    }
    final doc = await repository.getDocument(profileId, _kind, characterId);
    if (doc != null) return CharacterInstance.fromJson(profileId, doc);
    final now = _clock();
    return CharacterInstance(
      profileId: profileId,
      characterId: characterId,
      createdAt: now,
      updatedAt: now,
    );
  }

  /// Id of the selected character: the stored choice if it is still
  /// unlocked, otherwise the first unlocked character, otherwise null.
  Future<String?> activeCharacterId(String profileId) async {
    final owned = await ownedCharacters(profileId);
    if (owned.isEmpty) return null;
    final pref = await repository.getDocument(profileId, _prefs, _activeId);
    final chosen = pref?['character_id'];
    if (owned.any((c) => c.id == chosen)) return chosen as String;
    return owned.first.id;
  }

  /// Makes [characterId] the active character. Returns false if it is not
  /// unlocked.
  Future<bool> select(String profileId, String characterId) =>
      _serial(() async {
        if (await instance(profileId, characterId) == null) return false;
        await repository.putDocument(profileId, _prefs, _activeId, {
          'character_id': characterId,
        });
        return true;
      });

  /// Checks catalog-level fit, ignoring ownership. Null means it fits.
  EquipRejection? fit(CharacterDefinition character, ItemDefinition item) {
    final EquipSpec? spec;
    try {
      spec = EquipSpec.of(item);
    } on Object {
      return EquipRejection.notWearable;
    }
    if (spec == null) return EquipRejection.notWearable;
    if (!character.slots.contains(spec.slot)) {
      return EquipRejection.slotUnsupported;
    }
    if (spec.bodyTypes.isNotEmpty &&
        !spec.bodyTypes.contains(character.bodyType)) {
      return EquipRejection.bodyTypeMismatch;
    }
    if (spec.characterIds.isNotEmpty &&
        !spec.characterIds.contains(character.id)) {
      return EquipRejection.exclusiveToOtherCharacter;
    }
    return null;
  }

  /// Owned items that [characterId] can wear, optionally only for [slot].
  Future<List<ItemDefinition>> wearablesFor(
    String profileId,
    String characterId, {
    String? slot,
  }) async {
    final c = catalog.character(characterId);
    if (c == null) return const [];
    final out = <ItemDefinition>[];
    for (final e in await repository.listInventory(profileId)) {
      final item = catalog.item(e.itemId);
      if (item == null || fit(c, item) != null) continue;
      if (slot != null && EquipSpec.of(item)!.slot != slot) continue;
      out.add(item);
    }
    return out;
  }

  /// Puts [itemId] on [characterId]. An item already in that slot is
  /// replaced and reported in [EquipOutcome.replacedItemId].
  Future<EquipOutcome> equip(
    String profileId,
    String characterId,
    String itemId,
  ) => _serial(() async {
    final def = catalog.character(characterId);
    if (def == null) {
      return const EquipOutcome.rejected(EquipRejection.unknownCharacter);
    }
    final current = await instance(profileId, characterId);
    if (current == null) {
      return const EquipOutcome.rejected(EquipRejection.characterNotOwned);
    }
    final item = catalog.item(itemId);
    if (item == null) {
      return const EquipOutcome.rejected(EquipRejection.unknownItem);
    }
    final entry = await repository.getInventoryEntry(profileId, itemId);
    if (entry == null) {
      return const EquipOutcome.rejected(EquipRejection.itemNotOwned);
    }
    final why = fit(def, item);
    if (why != null) return EquipOutcome.rejected(why);

    final slot = EquipSpec.of(item)!.slot;
    final replaced = current.equipped[slot];
    final now = _clock();
    final next = _copy(
      current,
      now,
      {...current.equipped, slot: itemId},
      CustomizationRecord(at: now, action: 'equip', slot: slot, itemId: itemId),
    );
    await repository.putDocument(profileId, _kind, characterId, next.toJson());
    await repository.saveInventoryEntry(entry.copyWith(lastUsedAt: now));
    return EquipOutcome.ok(
      next,
      replacedItemId: replaced == itemId ? null : replaced,
    );
  });

  /// Takes off whatever [characterId] wears in [slot]. Succeeds even if the
  /// slot was already empty.
  Future<EquipOutcome> unequip(
    String profileId,
    String characterId,
    String slot,
  ) => _serial(() async {
    if (catalog.character(characterId) == null) {
      return const EquipOutcome.rejected(EquipRejection.unknownCharacter);
    }
    final current = await instance(profileId, characterId);
    if (current == null) {
      return const EquipOutcome.rejected(EquipRejection.characterNotOwned);
    }
    final old = current.equipped[slot];
    if (old == null) return EquipOutcome.ok(current);
    final now = _clock();
    final next = _copy(
      current,
      now,
      {...current.equipped}..remove(slot),
      CustomizationRecord(at: now, action: 'unequip', slot: slot, itemId: old),
    );
    await repository.putDocument(profileId, _kind, characterId, next.toJson());
    return EquipOutcome.ok(next, replacedItemId: old);
  });

  /// Resolves the animation to play for [name] on [characterId]. Always
  /// returns something playable.
  CharacterAnimation animation(String characterId, String name) =>
      catalog.character(characterId)?.resolveAnimation(name) ??
      CharacterAnimation.still;

  CharacterInstance _copy(
    CharacterInstance c,
    DateTime now,
    Map<String, String> equipped,
    CustomizationRecord record,
  ) {
    final history = [...c.history, record];
    return CharacterInstance(
      profileId: c.profileId,
      characterId: c.characterId,
      createdAt: c.createdAt,
      updatedAt: now,
      equipped: Map.unmodifiable(equipped),
      history: history.length > _historyLimit
          ? history.sublist(history.length - _historyLimit)
          : history,
    );
  }
}
