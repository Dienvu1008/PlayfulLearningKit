# Changelog

All packages in this repository share one version.

## 0.2.0 (Phase 09), breaking

- **Breaking:** `kit.backup.export`, `restore`, `pushTo` and `restoreFrom` now require a guardian. The default `DenyAllGuardian` refuses them. Pass `guardian:` to `PlayfulConfiguration` or `PlayfulBootstrap`. `PlayfulLearningKit.apiVersion` is now 2.
- **Breaking:** `ProfileSnapshot.export` and `ProfileSnapshot.restore` moved to `exportProfileSnapshot` and `restoreProfileSnapshot` in `package:playful_core/storage_admin.dart`, which `playful_kit` does not re-export.
- **Breaking (repository implementers):** `PlayfulRepository.deleteProfile`. Profile-owned records can no longer be written for a profile that does not exist.
- New: `kit.profiles.delete` (guardian required, atomic, removes everything the profile owns).
- New: database schema 2 with cascading foreign keys. Existing databases upgrade automatically on first open. Orphaned rows move to `orphan_records`.
- Fixed: `InMemoryRepository` transactions were not serialized; a rollback could undo another transaction's writes.
- Changed: default ScoringConfig.effortPoints is 0 (was 10); retries no longer score higher than first-try success. Demo rules reward persistence with a capped XP rule.
- New: XpRule.maxPerActivityPerDay (max_per_activity_per_day) to stop XP farming by repetition.
- New: local_date event attribute, PlayfulEvent.activityDay, PlayfulEvent.localDateOf, eport(localDate:). Active days follow the child's calendar day.
- Fixed: a 3D viewer that fell back to 2D, or was removed while loading, kept a GL context and ticker alive.
- Fixed: Learning Demo showed the Room tab twice; tapping the second one selected a page that did not exist.
- Fixed: opening a database from a newer build no longer changes its journal mode before refusing it.

Upgrading from 0.1.0: add a guardian if you use backup, and open your database once with 0.2.0 (it migrates in place). Content packs with `min_kit_api: 1` still load.

## 0.1.0 (Phases 01-08)

Initial alpha.
