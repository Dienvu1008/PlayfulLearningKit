import 'package:playful_core/playful_core.dart';

/// XP and level of a profile, ready for display.
class ProgressSnapshot {
  /// Creates a snapshot.
  const ProgressSnapshot(this.profile, this.level);

  /// The profile record.
  final Profile profile;

  /// Level details computed with the active level curve.
  final LevelProgress level;

  /// Total XP.
  int get xp => profile.xp;
}

/// An achievement definition with the profile's progress.
class AchievementStatus {
  /// Creates a status.
  const AchievementStatus(this.definition, this.record);

  /// Static definition.
  final AchievementDefinition definition;

  /// Stored record, null when no progress exists yet.
  final AchievementRecord? record;

  /// Current state.
  AchievementState get state => record?.state ?? AchievementState.locked;

  /// Counter value, capped at the threshold for display.
  int get progress => (record?.progress ?? 0).clamp(0, definition.threshold);

  /// 0..1 completion.
  double get fraction => progress / definition.threshold;

  /// When it was unlocked.
  DateTime? get unlockedAt => record?.unlockedAt;
}

/// An owned item with its definition.
class InventoryItem {
  /// Creates an item view.
  const InventoryItem(this.definition, this.entry);

  /// Static definition.
  final ItemDefinition definition;

  /// Ownership record.
  final InventoryEntry entry;
}

/// A collection with the profile's completion state.
class CollectionStatus {
  /// Creates a status.
  const CollectionStatus({
    required this.definition,
    required this.items,
    required this.ownedItemIds,
    this.completedAt,
  });

  /// Static definition.
  final CollectionDefinition definition;

  /// Item definitions in collection order.
  final List<ItemDefinition> items;

  /// Ids of items the profile owns.
  final Set<String> ownedItemIds;

  /// When the collection was completed.
  final DateTime? completedAt;

  /// Number of owned items.
  int get ownedCount => items.where((i) => ownedItemIds.contains(i.id)).length;

  /// Number of items in the collection.
  int get totalCount => items.length;

  /// Whether every item is owned.
  bool get isComplete => ownedCount == totalCount && totalCount > 0;

  /// 0..1 completion.
  double get fraction => totalCount == 0 ? 0 : ownedCount / totalCount;
}

/// A character and whether the profile has unlocked it.
class CharacterStatus {
  /// Creates a status.
  const CharacterStatus(this.definition, this.owned);

  /// Static definition.
  final CharacterDefinition definition;

  /// Whether the unlock item is in the inventory.
  final bool owned;
}

/// A character instance with its outfit resolved to item definitions.
class CharacterView {
  /// Creates a view.
  const CharacterView(this.definition, this.instance, this.equipped);

  /// Static definition.
  final CharacterDefinition definition;

  /// Stored state.
  final CharacterInstance instance;

  /// Worn items by slot. Items missing from the catalog are left out of this
  /// view but stay in storage.
  final Map<String, ItemDefinition> equipped;
}

/// A placed object with its item definition.
class PlacedObject {
  /// Creates a placed object.
  const PlacedObject(this.placement, this.item);

  /// Position data.
  final Placement placement;

  /// What it is.
  final ItemDefinition item;
}

/// A room with its saved objects.
class RoomView {
  /// Creates a view.
  const RoomView(this.definition, this.layout, this.objects);

  /// Static definition.
  final RoomDefinition definition;

  /// Stored layout.
  final RoomLayout layout;

  /// Objects whose items exist in the catalog, in the order added.
  final List<PlacedObject> objects;
}
