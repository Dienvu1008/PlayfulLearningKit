import 'repository.dart';
import 'snapshot.dart';

/// Reads everything about [profileId] from [repo]. Returns null for an
/// unknown profile. Runs in one transaction so the copy is consistent.
///
/// This is a storage-level function without any authorization. Consumer apps
/// use `kit.backup.export`, which asks the guardian first.
Future<ProfileSnapshot?> exportProfileSnapshot(
  PlayfulRepository repo,
  String profileId, {
  DateTime? now,
}) => repo.transaction(() async {
  final p = await repo.getProfile(profileId);
  if (p == null) return null;
  final ledger = await repo.listXpTransactions(profileId, limit: 1 << 30);
  final events = await repo.listEventRecords(profileId, limit: 1 << 30);
  return ProfileSnapshot(
    exportedAt: (now ?? DateTime.now()).toUtc(),
    profile: p,
    events: events.reversed.toList(),
    xpLedger: ledger.reversed.toList(),
    grants: await repo.listGrants(profileId),
    inventory: await repo.listInventory(profileId),
    achievements: await repo.listAchievements(profileId),
    activities: await repo.listActivityProgress(profileId),
    counters: await repo.getCounters(profileId),
    documents: {
      for (final k in ProfileSnapshot.documentKinds)
        k: await repo.listDocuments(profileId, k),
    },
  );
});

/// Writes [snapshot] into [repo] as a new profile.
///
/// Refuses (throws [SnapshotConflictException], changing nothing) if the
/// profile already exists, so a restore can never overwrite or silently
/// merge into existing progress. No authorization: apps use
/// `kit.backup.restore`, which asks the guardian first.
Future<void> restoreProfileSnapshot(
  PlayfulRepository repo,
  ProfileSnapshot snapshot,
) => repo.transaction(() async {
  final profile = snapshot.profile;
  if (await repo.getProfile(profile.id) != null) {
    throw SnapshotConflictException(
      'Profile "${profile.id}" already exists in this store. '
      'Restore into an empty store or choose another profile id.',
    );
  }
  await repo.saveProfile(profile);
  for (final e in snapshot.events) {
    await repo.addEventRecord(e);
  }
  for (final x in snapshot.xpLedger) {
    await repo.addXpTransaction(x);
  }
  for (final g in snapshot.grants) {
    await repo.tryAddGrant(g);
  }
  for (final i in snapshot.inventory) {
    await repo.saveInventoryEntry(i);
  }
  for (final a in snapshot.achievements) {
    await repo.saveAchievement(a);
  }
  for (final a in snapshot.activities) {
    await repo.saveActivityProgress(a);
  }
  for (final c in snapshot.counters.entries) {
    await repo.setCounter(profile.id, c.key, c.value);
  }
  for (final k in snapshot.documents.entries) {
    for (final d in k.value.entries) {
      await repo.putDocument(profile.id, k.key, d.key, d.value);
    }
  }
});
