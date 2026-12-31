import 'dart:async';
import 'dart:convert';

import 'models.dart';
import 'repository.dart';

/// In-memory [PlayfulRepository] for tests and ephemeral sessions.
///
/// Transactions snapshot all maps (values are immutable) and restore them if
/// the action throws.
class InMemoryRepository implements PlayfulRepository {
  var _profiles = <String, Profile>{};
  var _events = <String, EventRecord>{};
  var _xp = <XpTransaction>[];
  var _counters = <String, Map<String, int>>{};
  var _activities = <String, ActivityProgress>{};
  var _achievements = <String, AchievementRecord>{};
  var _grants = <String, GrantRecord>{};
  var _inventory = <String, InventoryEntry>{};
  var _docs = <String, String>{};

  Future<void> _queue = Future.value();
  static final _inTx = Object();

  /// Transactions are serialized: one runs at a time, so a rollback can only
  /// undo its own writes. Calls made from inside a running transaction join
  /// it (same behavior as the SQLite repository).
  @override
  Future<T> transaction<T>(Future<T> Function() action) {
    if (Zone.current[_inTx] == this) return action();
    final run = _queue.then(
      (_) => runZoned(() => _run(action), zoneValues: {_inTx: this}),
    );
    _queue = run.then((_) {}, onError: (_) {});
    return run;
  }

  Future<T> _run<T>(Future<T> Function() action) async {
    final snap = (
      Map.of(_profiles),
      Map.of(_events),
      List.of(_xp),
      {for (final e in _counters.entries) e.key: Map.of(e.value)},
      Map.of(_activities),
      Map.of(_achievements),
      Map.of(_grants),
      Map.of(_inventory),
      Map.of(_docs),
    );
    try {
      return await action();
    } catch (_) {
      _profiles = snap.$1;
      _events = snap.$2;
      _xp = snap.$3;
      _counters = snap.$4;
      _activities = snap.$5;
      _achievements = snap.$6;
      _grants = snap.$7;
      _inventory = snap.$8;
      _docs = snap.$9;
      rethrow;
    }
  }

  /// Mirrors the SQLite foreign keys: profile-owned records need their profile.
  void _owner(String profileId) {
    if (!_profiles.containsKey(profileId)) {
      throw StateError('FOREIGN KEY: profile "$profileId" does not exist');
    }
  }

  @override
  Future<Profile?> getProfile(String id) async => _profiles[id];

  @override
  Future<void> saveProfile(Profile profile) async =>
      _profiles[profile.id] = profile;

  @override
  Future<bool> deleteProfile(String id) => transaction(() async {
    if (_profiles.remove(id) == null) return false;
    final p = '$id\u0000';
    _events.removeWhere((_, e) => e.profileId == id);
    _xp.removeWhere((t) => t.profileId == id);
    _counters.remove(id);
    _activities.removeWhere((k, _) => k.startsWith(p));
    _achievements.removeWhere((k, _) => k.startsWith(p));
    _grants.removeWhere((k, _) => k.startsWith(p));
    _inventory.removeWhere((k, _) => k.startsWith(p));
    _docs.removeWhere((k, _) => k.startsWith(p));
    return true;
  });

  @override
  Future<List<Profile>> listProfiles() async =>
      _profiles.values.toList()
        ..sort((a, b) => a.createdAt.compareTo(b.createdAt));

  String _ek(String app, String id) => '$app\u0000$id';

  @override
  Future<EventRecord?> getEventRecord(String sourceApp, String eventId) async =>
      _events[_ek(sourceApp, eventId)];

  @override
  Future<void> addEventRecord(EventRecord r) async {
    _owner(r.profileId);
    final k = _ek(r.sourceApp, r.eventId);
    if (_events.containsKey(k)) {
      throw StateError('event $k already stored');
    }
    _events[k] = r;
  }

  @override
  Future<List<EventRecord>> listEventRecords(
    String profileId, {
    int limit = 100,
  }) async {
    final list = _events.values.where((e) => e.profileId == profileId).toList()
      ..sort((a, b) => b.processedAt.compareTo(a.processedAt));
    return list.take(limit).toList();
  }

  @override
  Future<void> addXpTransaction(XpTransaction t) async {
    _owner(t.profileId);
    _xp.add(t);
  }

  @override
  Future<List<XpTransaction>> listXpTransactions(
    String profileId, {
    int limit = 100,
  }) async => _xp
      .where((t) => t.profileId == profileId)
      .toList()
      .reversed
      .take(limit)
      .toList();

  @override
  Future<Map<String, int>> getCounters(String profileId) async =>
      Map.of(_counters[profileId] ?? const {});

  @override
  Future<void> setCounter(String profileId, String key, int value) async {
    _owner(profileId);
    (_counters[profileId] ??= {})[key] = value;
  }

  String _ak(String p, String a) => '$p\u0000$a';

  @override
  Future<ActivityProgress?> getActivityProgress(String p, String a) async =>
      _activities[_ak(p, a)];

  @override
  Future<List<ActivityProgress>> listActivityProgress(String profileId) async =>
      _activities.values.where((a) => a.profileId == profileId).toList()
        ..sort((a, b) => a.activityId.compareTo(b.activityId));

  @override
  Future<void> saveActivityProgress(ActivityProgress p) async {
    _owner(p.profileId);
    _activities[_ak(p.profileId, p.activityId)] = p;
  }

  @override
  Future<AchievementRecord?> getAchievement(String p, String a) async =>
      _achievements[_ak(p, a)];

  @override
  Future<void> saveAchievement(AchievementRecord r) async {
    _owner(r.profileId);
    _achievements[_ak(r.profileId, r.achievementId)] = r;
  }

  @override
  Future<List<AchievementRecord>> listAchievements(String profileId) async =>
      _achievements.values.where((a) => a.profileId == profileId).toList();

  @override
  Future<bool> tryAddGrant(GrantRecord g) async {
    _owner(g.profileId);
    final k = _ak(g.profileId, g.key);
    if (_grants.containsKey(k)) return false;
    _grants[k] = g;
    return true;
  }

  @override
  Future<List<GrantRecord>> listGrants(String profileId) async =>
      _grants.values.where((g) => g.profileId == profileId).toList()
        ..sort((a, b) => a.createdAt.compareTo(b.createdAt));

  @override
  Future<InventoryEntry?> getInventoryEntry(String p, String i) async =>
      _inventory[_ak(p, i)];

  @override
  Future<void> saveInventoryEntry(InventoryEntry e) async {
    _owner(e.profileId);
    _inventory[_ak(e.profileId, e.itemId)] = e;
  }

  @override
  Future<List<InventoryEntry>> listInventory(String profileId) async =>
      _inventory.values.where((e) => e.profileId == profileId).toList()
        ..sort((a, b) => a.acquiredAt.compareTo(b.acquiredAt));

  String _dk(String p, String k, String i) => '$p\u0000$k\u0000$i';

  @override
  Future<void> putDocument(
    String profileId,
    String kind,
    String id,
    Map<String, Object?> json,
  ) async {
    _owner(profileId);
    _docs[_dk(profileId, kind, id)] = jsonEncode(json);
  }

  @override
  Future<Map<String, Object?>?> getDocument(
    String profileId,
    String kind,
    String id,
  ) async {
    final s = _docs[_dk(profileId, kind, id)];
    return s == null ? null : (jsonDecode(s) as Map).cast<String, Object?>();
  }

  @override
  Future<Map<String, Map<String, Object?>>> listDocuments(
    String profileId,
    String kind,
  ) async {
    final prefix = '$profileId\u0000$kind\u0000';
    return {
      for (final e in _docs.entries)
        if (e.key.startsWith(prefix))
          e.key.substring(prefix.length): (jsonDecode(e.value) as Map)
              .cast<String, Object?>(),
    };
  }

  @override
  Future<void> deleteDocument(String profileId, String kind, String id) async =>
      _docs.remove(_dk(profileId, kind, id));

  @override
  Future<void> close() async {}
}
