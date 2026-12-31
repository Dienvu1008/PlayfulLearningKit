import 'models.dart';

/// Storage contract used by every engine.
///
/// Implementations must make [transaction] atomic: if the action throws, no
/// change made inside it may remain. [tryAddGrant] must be atomic and unique
/// per `(profileId, key)`.
abstract class PlayfulRepository {
  /// Runs [action] atomically.
  Future<T> transaction<T>(Future<T> Function() action);

  /// Profile by id.
  Future<Profile?> getProfile(String id);

  /// Inserts or replaces a profile.
  Future<void> saveProfile(Profile profile);

  /// Deletes the profile [id] and every record it owns (events, XP ledger,
  /// counters, activity history, achievements, grants, inventory and
  /// documents) atomically. Returns false, changing nothing, when the profile
  /// does not exist. Records of other profiles are never touched.
  Future<bool> deleteProfile(String id);

  /// All profiles ordered by creation time.
  Future<List<Profile>> listProfiles();

  /// Stored event for `(sourceApp, eventId)`.
  Future<EventRecord?> getEventRecord(String sourceApp, String eventId);

  /// Stores an event. Fails if the key already exists.
  Future<void> addEventRecord(EventRecord record);

  /// Most recent events of a profile, newest first.
  Future<List<EventRecord>> listEventRecords(
    String profileId, {
    int limit = 100,
  });

  /// Appends to the XP ledger.
  Future<void> addXpTransaction(XpTransaction t);

  /// XP ledger of a profile, newest first.
  Future<List<XpTransaction>> listXpTransactions(
    String profileId, {
    int limit = 100,
  });

  /// All counters of a profile.
  Future<Map<String, int>> getCounters(String profileId);

  /// Sets one counter.
  Future<void> setCounter(String profileId, String key, int value);

  /// Activity history or null.
  Future<ActivityProgress?> getActivityProgress(
    String profileId,
    String activityId,
  );

  /// All activity history of a profile.
  Future<List<ActivityProgress>> listActivityProgress(String profileId);

  /// Inserts or replaces activity history.
  Future<void> saveActivityProgress(ActivityProgress p);

  /// Achievement record or null.
  Future<AchievementRecord?> getAchievement(
    String profileId,
    String achievementId,
  );

  /// Inserts or replaces an achievement record.
  Future<void> saveAchievement(AchievementRecord r);

  /// All achievement records of a profile.
  Future<List<AchievementRecord>> listAchievements(String profileId);

  /// Records a grant. Returns false, changing nothing, if the key exists.
  Future<bool> tryAddGrant(GrantRecord g);

  /// All grants of a profile, oldest first.
  Future<List<GrantRecord>> listGrants(String profileId);

  /// Inventory entry or null.
  Future<InventoryEntry?> getInventoryEntry(String profileId, String itemId);

  /// Inserts or replaces an inventory entry.
  Future<void> saveInventoryEntry(InventoryEntry e);

  /// Inventory of a profile ordered by acquisition time.
  Future<List<InventoryEntry>> listInventory(String profileId);

  /// Stores a JSON document (characters, room layouts, preferences).
  Future<void> putDocument(
    String profileId,
    String kind,
    String id,
    Map<String, Object?> json,
  );

  /// Reads a document.
  Future<Map<String, Object?>?> getDocument(
    String profileId,
    String kind,
    String id,
  );

  /// All documents of a kind keyed by id.
  Future<Map<String, Map<String, Object?>>> listDocuments(
    String profileId,
    String kind,
  );

  /// Deletes a document.
  Future<void> deleteDocument(String profileId, String kind, String id);

  /// Releases resources.
  Future<void> close();
}

/// Thrown when an event id is reused with different content.
class EventConflictException implements Exception {
  /// Creates the exception.
  EventConflictException(this.sourceApp, this.eventId);

  /// App that sent the event.
  final String sourceApp;

  /// Reused id.
  final String eventId;

  @override
  String toString() =>
      'EventConflictException: event "$eventId" from "$sourceApp" was already '
      'processed with different content';
}
