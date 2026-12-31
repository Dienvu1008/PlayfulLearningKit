import 'dart:async';
import 'dart:convert';

import 'package:playful_core/playful_core.dart';
import 'package:playful_core/storage_admin.dart';
import 'package:playful_storage_sqlite/playful_storage_sqlite.dart';

import 'guardian.dart';
import 'views.dart';

/// Everything needed to start the kit.
class PlayfulConfiguration {
  /// Creates a configuration.
  ///
  /// [appId] identifies the consumer app in events it submits. [repository]
  /// is where data is stored; use [PlayfulLearningKit.openLocal] for a file.
  PlayfulConfiguration({
    required this.appId,
    required this.repository,
    required this.gamification,
    ContentCatalog? catalog,
    this.clock,
    this.guardian = const DenyAllGuardian(),
  }) : catalog = catalog ?? ContentCatalog.empty();

  /// Parses JSON text for the rules and the catalog.
  factory PlayfulConfiguration.fromJsonText({
    required String appId,
    required PlayfulRepository repository,
    required String gamificationJson,
    String? catalogJson,
    DateTime Function()? clock,
    GuardianAuthorizer guardian = const DenyAllGuardian(),
  }) => PlayfulConfiguration(
    guardian: guardian,
    appId: appId,
    repository: repository,
    gamification: GamificationConfig.fromJson(
      (jsonDecode(gamificationJson) as Map).cast<String, Object?>(),
    ),
    catalog: catalogJson == null
        ? null
        : ContentCatalog.fromJson(
            (jsonDecode(catalogJson) as Map).cast<String, Object?>(),
          ),
    clock: clock,
  );

  /// Identifier of the consumer app, snake_case.
  final String appId;

  /// Storage backend.
  final PlayfulRepository repository;

  /// Scoring, XP, rewards and achievements.
  final GamificationConfig gamification;

  /// Items and collections.
  final ContentCatalog catalog;

  /// Time source, mainly for tests.
  final DateTime Function()? clock;

  /// Approves export, restore, deletion and sync. Defaults to
  /// [DenyAllGuardian], which refuses them all.
  final GuardianAuthorizer guardian;
}

/// Entry point for consumer apps.
///
/// ```dart
/// final kit = await PlayfulLearningKit.initialize(configuration: config);
/// await kit.profiles.ensure('kid_1', displayName: 'Mai');
/// final result = await kit.events.submit(PlayfulEvent(...));
/// ```
class PlayfulLearningKit {
  PlayfulLearningKit._(this.configuration, this._processor)
    : _characterEngine = CharacterEngine(
        repository: configuration.repository,
        catalog: configuration.catalog,
        clock: configuration.clock,
      ),
      _roomEngine = RoomEngine(
        repository: configuration.repository,
        catalog: configuration.catalog,
        clock: configuration.clock,
      ) {
    profiles = ProfileApi._(this);
    events = EventApi._(this);
    progress = ProgressApi._(this);
    achievements = AchievementApi._(this);
    inventory = InventoryApi._(this);
    collections = CollectionApi._(this);
    characters = CharacterApi._(this);
    rooms = RoomApi._(this);
    backup = BackupApi._(this);
  }

  /// Version of this public API. Changes only with breaking changes.
  ///
  /// History: 1 (Phases 01-08). 2 (Phase 09): backup, restore and sync
  /// require a guardian; `profiles.delete` added.
  static const apiVersion = 2;

  /// Starts the kit. Throws [ConfigurationProblem] when the rules refer to
  /// items that the catalog does not contain.
  static Future<PlayfulLearningKit> initialize({
    required PlayfulConfiguration configuration,
  }) async {
    final validator = EventValidator.typePattern;
    if (!validator.hasMatch(configuration.appId)) {
      throw ArgumentError.value(
        configuration.appId,
        'appId',
        'must be snake_case, 2-64 chars, start with a letter',
      );
    }
    final processor = EventProcessor(
      repository: configuration.repository,
      config: configuration.gamification,
      catalog: configuration.catalog,
      clock: configuration.clock,
    );
    return PlayfulLearningKit._(configuration, processor);
  }

  /// Opens a SQLite database file and starts the kit with it.
  static Future<PlayfulLearningKit> openLocal({
    required String appId,
    required String databasePath,
    required GamificationConfig gamification,
    ContentCatalog? catalog,
  }) => initialize(
    configuration: PlayfulConfiguration(
      appId: appId,
      repository: SqliteRepository.open(databasePath),
      gamification: gamification,
      catalog: catalog,
    ),
  );

  /// The configuration used.
  final PlayfulConfiguration configuration;
  final EventProcessor _processor;
  final CharacterEngine _characterEngine;
  final RoomEngine _roomEngine;
  final _results = StreamController<EventResult>.broadcast();
  final _changes = StreamController<void>.broadcast();

  /// Profile registration and lookup.
  late final ProfileApi profiles;

  /// Event submission.
  late final EventApi events;

  /// XP and levels.
  late final ProgressApi progress;

  /// Achievements.
  late final AchievementApi achievements;

  /// Inventory.
  late final InventoryApi inventory;

  /// Collections.
  late final CollectionApi collections;

  /// Characters and customization.
  late final CharacterApi characters;

  /// Rooms and decoration.
  late final RoomApi rooms;

  /// Export, restore and optional sync of a profile.
  late final BackupApi backup;

  /// Content definitions in use.
  ContentCatalog get catalog => configuration.catalog;

  /// Every newly processed event result (not replays). Use it to show reward
  /// animations.
  Stream<EventResult> get results => _results.stream;

  /// Fires after any change to stored data. Use it to refresh views.
  Stream<void> get changes => _changes.stream;

  /// Called by sibling engines (characters, rooms) after they write data.
  void notifyChanged() => _changes.add(null);

  PlayfulRepository get _repo => configuration.repository;

  DateTime _now() => (configuration.clock ?? () => DateTime.now().toUtc())();

  /// Asks the guardian; throws [GuardianDeniedException] unless approved.
  /// An authorizer that throws counts as a denial.
  Future<void> _authorize(
    ProtectedOperation op,
    String profileId, {
    String? profileName,
    String? detail,
  }) async {
    final request = GuardianRequest(
      operation: op,
      profileId: profileId,
      appId: configuration.appId,
      profileName: profileName,
      detail: detail,
    );
    bool approved;
    try {
      approved = await configuration.guardian.authorize(request);
    } catch (e) {
      throw GuardianDeniedException(request, e);
    }
    if (!approved) throw GuardianDeniedException(request);
  }

  /// Closes streams and storage.
  Future<void> close() async {
    await _results.close();
    await _changes.close();
    await _repo.close();
  }
}

/// Profile registration.
class ProfileApi {
  ProfileApi._(this._kit);
  final PlayfulLearningKit _kit;

  /// Returns the profile [id], creating it when it does not exist.
  Future<Profile> ensure(String id, {required String displayName}) =>
      _kit._repo.transaction(() async {
        final existing = await _kit._repo.getProfile(id);
        if (existing != null) return existing;
        final now = _kit._now();
        final p = Profile(
          id: id,
          displayName: displayName,
          originApp: _kit.configuration.appId,
          createdAt: now,
          updatedAt: now,
        );
        await _kit._repo.saveProfile(p);
        _kit._changes.add(null);
        return p;
      });

  /// Profile by id.
  Future<Profile?> get(String id) => _kit._repo.getProfile(id);

  /// All local profiles.
  Future<List<Profile>> list() => _kit._repo.listProfiles();

  /// Permanently deletes profile [id] and everything it owns, atomically.
  /// Returns false when the profile does not exist. Requires
  /// [ProtectedOperation.deleteProfile]; throws [GuardianDeniedException]
  /// otherwise, deleting nothing.
  Future<bool> delete(String id) async {
    final p = await _kit._repo.getProfile(id);
    await _kit._authorize(
      ProtectedOperation.deleteProfile,
      id,
      profileName: p?.displayName,
    );
    final deleted = await _kit._repo.deleteProfile(id);
    if (deleted) _kit._changes.add(null);
    return deleted;
  }
}

/// Event submission.
class EventApi {
  EventApi._(this._kit);
  final PlayfulLearningKit _kit;

  /// Processes [event].
  ///
  /// Safe to retry with the same event id: a repeat returns the stored
  /// result with `replayed: true` and changes nothing.
  /// Throws [InvalidEventException], [UnknownProfileException] or
  /// [EventConflictException].
  Future<EventResult> submit(PlayfulEvent event) async {
    final r = await _kit._processor.process(event);
    if (!r.replayed) {
      _kit._results.add(r);
      _kit._changes.add(null);
    }
    return r;
  }

  /// Convenience for an event from this app's own id.
  ///
  /// When [occurredAt] is omitted the current time is used, so a retry of the
  /// same [eventId] would carry a different timestamp and be rejected as a
  /// conflict. Retry-safe callers must pass a fixed [occurredAt] (store it with
  /// the pending event) or submit a saved [PlayfulEvent] through [submit].
  Future<EventResult> report({
    required String eventId,
    required String eventType,
    required String profileId,
    required String activityId,
    DateTime? occurredAt,
    bool? completed,
    double? accuracy,
    String? difficulty,
    int? attempts,
    String? localDate,
    Map<String, Object?> extra = const {},
  }) => submit(
    PlayfulEvent(
      eventId: eventId,
      eventType: eventType,
      sourceApp: _kit.configuration.appId,
      profileId: profileId,
      activityId: activityId,
      occurredAt: occurredAt ?? _kit._now(),
      attributes: {
        ...extra,
        'completed': ?completed,
        'accuracy': ?accuracy,
        'difficulty': ?difficulty,
        'attempts': ?attempts,
        'local_date': ?localDate,
      },
    ),
  );

  /// Recent processed events of a profile.
  Future<List<EventRecord>> history(String profileId, {int limit = 50}) =>
      _kit._repo.listEventRecords(profileId, limit: limit);
}

/// XP and level reads.
class ProgressApi {
  ProgressApi._(this._kit);
  final PlayfulLearningKit _kit;

  /// XP and level details, or null for an unknown profile.
  Future<ProgressSnapshot?> of(String profileId) async {
    final p = await _kit._repo.getProfile(profileId);
    if (p == null) return null;
    return ProgressSnapshot(
      p,
      _kit.configuration.gamification.levels.progress(p.xp),
    );
  }

  /// XP ledger, newest first.
  Future<List<XpTransaction>> ledger(String profileId, {int limit = 100}) =>
      _kit._repo.listXpTransactions(profileId, limit: limit);
}

/// Achievement reads.
class AchievementApi {
  AchievementApi._(this._kit);
  final PlayfulLearningKit _kit;

  /// Every defined achievement with the profile's progress.
  Future<List<AchievementStatus>> list(String profileId) async {
    final records = {
      for (final r in await _kit._repo.listAchievements(profileId))
        r.achievementId: r,
    };
    return [
      for (final d in _kit.configuration.gamification.achievements)
        AchievementStatus(d, records[d.id]),
    ];
  }
}

/// Inventory reads.
class InventoryApi {
  InventoryApi._(this._kit);
  final PlayfulLearningKit _kit;

  /// Items owned by the profile, oldest first. Entries whose definition is
  /// missing from the catalog (for example a removed pack) are skipped, not
  /// deleted.
  Future<List<InventoryItem>> list(String profileId) async => [
    for (final e in await _kit._repo.listInventory(profileId))
      if (_kit.catalog.item(e.itemId) != null)
        InventoryItem(_kit.catalog.item(e.itemId)!, e),
  ];

  /// Whether the profile owns [itemId].
  Future<bool> owns(String profileId, String itemId) async =>
      await _kit._repo.getInventoryEntry(profileId, itemId) != null;
}

/// Collection reads.
class CollectionApi {
  CollectionApi._(this._kit);
  final PlayfulLearningKit _kit;

  /// All collections with the profile's progress.
  Future<List<CollectionStatus>> list(String profileId) async {
    final owned = {
      for (final e in await _kit._repo.listInventory(profileId)) e.itemId,
    };
    final done = {
      for (final g in await _kit._repo.listGrants(profileId))
        if (g.kind == 'collection') g.key: g.createdAt,
    };
    return [
      for (final c in _kit.catalog.collections)
        CollectionStatus(
          definition: c,
          items: [for (final id in c.itemIds) _kit.catalog.item(id)!],
          ownedItemIds: owned,
          completedAt: done['collection:${c.id}'],
        ),
    ];
  }
}

/// Characters: unlocking, selection and customization.
///
/// Compatibility rules live in the engine; check [EquipOutcome.rejection]
/// instead of re-implementing them in UI code.
class CharacterApi {
  CharacterApi._(this._kit);
  final PlayfulLearningKit _kit;

  CharacterEngine get _e => _kit._characterEngine;

  /// Every character in the catalog and whether the profile has unlocked it.
  Future<List<CharacterStatus>> list(String profileId) async {
    final owned = {for (final c in await _e.ownedCharacters(profileId)) c.id};
    return [
      for (final c in _kit.catalog.characters)
        CharacterStatus(c, owned.contains(c.id)),
    ];
  }

  /// A character with its outfit, or null if unknown or locked.
  Future<CharacterView?> view(String profileId, String characterId) async {
    final inst = await _e.instance(profileId, characterId);
    if (inst == null) return null;
    final def = _kit.catalog.character(characterId)!;
    return CharacterView(def, inst, {
      for (final e in inst.equipped.entries)
        if (_kit.catalog.item(e.value) != null)
          e.key: _kit.catalog.item(e.value)!,
    });
  }

  /// The selected character, or the first unlocked one, or null.
  Future<CharacterView?> active(String profileId) async {
    final id = await _e.activeCharacterId(profileId);
    return id == null ? null : view(profileId, id);
  }

  /// Selects a character. Returns false if it is locked or unknown.
  Future<bool> select(String profileId, String characterId) async {
    final ok = await _e.select(profileId, characterId);
    if (ok) _kit._changes.add(null);
    return ok;
  }

  /// Puts an owned wearable on a character.
  Future<EquipOutcome> equip(
    String profileId,
    String characterId,
    String itemId,
  ) async {
    final r = await _e.equip(profileId, characterId, itemId);
    if (r.isOk) _kit._changes.add(null);
    return r;
  }

  /// Takes off the item in [slot].
  Future<EquipOutcome> unequip(
    String profileId,
    String characterId,
    String slot,
  ) async {
    final r = await _e.unequip(profileId, characterId, slot);
    if (r.isOk) _kit._changes.add(null);
    return r;
  }

  /// Owned items that fit the character, optionally for one [slot].
  Future<List<ItemDefinition>> wearables(
    String profileId,
    String characterId, {
    String? slot,
  }) => _e.wearablesFor(profileId, characterId, slot: slot);

  /// Whether [itemId] fits [characterId] (ignores ownership). Null means it
  /// fits.
  EquipRejection? fit(String characterId, String itemId) {
    final c = _kit.catalog.character(characterId);
    final i = _kit.catalog.item(itemId);
    if (c == null) return EquipRejection.unknownCharacter;
    if (i == null) return EquipRejection.unknownItem;
    return _e.fit(c, i);
  }

  /// The animation to play for [name]; always playable.
  CharacterAnimation animation(String characterId, String name) =>
      _e.animation(characterId, name);
}

/// Rooms: entering, decorating and saving layouts.
class RoomApi {
  RoomApi._(this._kit);
  final PlayfulLearningKit _kit;

  RoomEngine get _e => _kit._roomEngine;

  /// Rooms the profile can enter.
  Future<List<RoomDefinition>> list(String profileId) =>
      _e.availableRooms(profileId);

  /// A room with its saved layout, or null if unknown or locked.
  Future<RoomView?> view(String profileId, String roomId) async {
    final def = _kit.catalog.room(roomId);
    if (def == null) return null;
    if (!(await _e.availableRooms(profileId)).any((r) => r.id == roomId)) {
      return null;
    }
    final layout = await _e.layout(profileId, roomId);
    return RoomView(def, layout, [
      for (final p in layout.placements)
        if (_kit.catalog.item(p.itemId) != null)
          PlacedObject(p, _kit.catalog.item(p.itemId)!),
    ]);
  }

  /// Owned items that can still be placed, with copies left.
  Future<Map<ItemDefinition, int>> tray(String profileId, String roomId) =>
      _e.tray(profileId, roomId);

  /// Size of [itemId] in room coordinates (fractions of the room).
  ({double w, double h})? footprint(String roomId, String itemId) {
    final r = _kit.catalog.room(roomId);
    final i = _kit.catalog.item(itemId);
    return r == null || i == null || PlaceSpec.of(i) == null
        ? null
        : _e.footprint(r, i);
  }

  Future<PlaceOutcome> _notify(Future<PlaceOutcome> f) async {
    final r = await f;
    if (r.isOk) _kit._changes.add(null);
    return r;
  }

  /// Places an owned item near ([x], [y]) in room coordinates (0..1).
  Future<PlaceOutcome> place(
    String profileId,
    String roomId,
    String itemId,
    double x,
    double y,
  ) => _notify(_e.place(profileId, roomId, itemId, x, y));

  /// Moves a placed object.
  Future<PlaceOutcome> move(
    String profileId,
    String roomId,
    String placementId,
    double x,
    double y,
  ) => _notify(_e.move(profileId, roomId, placementId, x, y));

  /// Replaces a placed object with another owned item.
  Future<PlaceOutcome> replace(
    String profileId,
    String roomId,
    String placementId,
    String newItemId,
  ) => _notify(_e.replace(profileId, roomId, placementId, newItemId));

  /// Removes a placed object.
  Future<void> remove(
    String profileId,
    String roomId,
    String placementId,
  ) async {
    await _e.remove(profileId, roomId, placementId);
    _kit._changes.add(null);
  }

  /// Removes everything from a room.
  Future<void> clear(String profileId, String roomId) async {
    await _e.clear(profileId, roomId);
    _kit._changes.add(null);
  }

  /// Tap behavior of an item.
  InteractionSpec interaction(String itemId) => _e.interaction(itemId);
}

/// Backup, restore and (when an app supplies a transport) sync of profiles.
///
/// Every method asks [PlayfulConfiguration.guardian] first and throws
/// [GuardianDeniedException] (reading and changing nothing) unless a guardian
/// approved. With the default [DenyAllGuardian] all of them are refused.
/// Nothing leaves the device unless the app calls [pushTo] with its own
/// [SyncTransport].
class BackupApi {
  BackupApi._(this._kit);
  final PlayfulLearningKit _kit;

  /// A consistent copy of everything stored for [profileId], or null if the
  /// profile does not exist. Requires [ProtectedOperation.exportProfile].
  Future<ProfileSnapshot?> export(String profileId) async {
    await _kit._authorize(ProtectedOperation.exportProfile, profileId);
    return exportProfileSnapshot(_kit._repo, profileId, now: _kit._now());
  }

  /// Restores [snapshot] as a new profile. Throws [SnapshotConflictException]
  /// if the profile already exists; data is never merged or overwritten.
  /// Requires [ProtectedOperation.restoreProfile].
  Future<void> restore(ProfileSnapshot snapshot) async {
    await _kit._authorize(
      ProtectedOperation.restoreProfile,
      snapshot.profile.id,
      profileName: snapshot.profile.displayName,
      detail: 'snapshot taken ${snapshot.exportedAt.toIso8601String()}',
    );
    await _restore(snapshot);
  }

  Future<void> _restore(ProfileSnapshot snapshot) async {
    await restoreProfileSnapshot(_kit._repo, snapshot);
    _kit._changes.add(null);
  }

  /// Uploads a snapshot of [profileId] through [transport].
  /// Requires [ProtectedOperation.sync] (one approval covers the export).
  Future<void> pushTo(SyncTransport transport, String profileId) async {
    await _kit._authorize(ProtectedOperation.sync, profileId, detail: 'upload');
    final s = await exportProfileSnapshot(
      _kit._repo,
      profileId,
      now: _kit._now(),
    );
    if (s == null) throw StateError('Unknown profile "$profileId"');
    await transport.push(s);
  }

  /// Downloads and restores [profileId] from [transport] into this store.
  /// Returns false when the transport has no copy. Requires
  /// [ProtectedOperation.sync] (one approval covers the restore).
  Future<bool> restoreFrom(SyncTransport transport, String profileId) async {
    await _kit._authorize(
      ProtectedOperation.sync,
      profileId,
      detail: 'download',
    );
    final s = await transport.pull(profileId);
    if (s == null) return false;
    await _restore(s);
    return true;
  }
}
