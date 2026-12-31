# Project Status

Version 0.2.0 (Phase 09). Labels: Designed, Implemented, Unit tested, Integration tested, Platform verified, Hardware verified, Experimental, Blocked.

"Platform verified" means run on that operating system (desktop or emulator). "Hardware verified" means run on a physical consumer device of that platform.

| Area | Status | Evidence |
|------|--------|----------|
| Event contract v1, validation, idempotency, golden hash | Unit tested | `basics_test`, `ecosystem_test` |
| Scoring, XP rules with daily caps, levels, local active days | Unit tested, audited (Phase 09) | `scoring_audit_test`, `docs/SCORING.md` |
| Achievements, reward rules, collections, no duplicate grants | Unit tested | `processor_test`, `scoring_audit_test` |
| Repository contract (both stores): serialized transactions, rollback isolation, ownership, deletion | Unit tested | `playful_core/lib/testing.dart` |
| SQLite schema 2: cascading foreign keys, orphan quarantine, UPSERT profiles | Unit tested; real v1→v2 upgrade tested; Windows and Android emulator platform verified | `schema_v2_test`, `docs/DATABASE.md` |
| Migration runner | Unit tested with synthetic scripts | `migration_test` |
| Guardian authorization (export, restore, delete, sync), deny by default | Unit and integration tested | `guardian_test`, `docs/PRIVACY.md` |
| Profile deletion API (`kit.profiles.delete`) | Unit and integration tested | `guardian_test`, contract tests |
| Backup and restore, `SyncTransport` interface | Integration tested (no real transport) | `ecosystem_test`, `guardian_test` |
| Flutter widgets: gallery, characters, room, celebrations | Widget tested | `playful_flutter/test` |
| Learning Demo, Math Demo | Widget tested; Learning Demo integration tested on Windows and Android emulator | `persistence_test`, `android_runtime_test`, `navigation_test` |
| Android runtime (first launch, events, process-kill restart, character and room restore, gallery, background and foreground, DB integrity) | **Platform verified** on Android 14 x86_64 emulator, locally and in CI. **Not hardware verified** | `android_runtime_test` |
| 2D fallback without 3D | Platform verified on Windows and Android emulator | `fallback_test` |
| 3D viewer | Windows platform verified (GPU and CI software adapter). Android emulator runs at about 24 fps (software). Not hardware verified on Android | `viewer_test`, `docs/PERFORMANCE.md` |
| Git-based consumer integration | Verified with an external project pinned to a commit | `docs/INTEGRATION.md` |
| Content tooling | Unit tested, runs in CI | `tools/content_tool/test` |
| iOS, macOS, Linux, Web | Not built or tested | |

License: pending owner decision (all rights reserved). The repository is publicly visible, which does not make it open source.
