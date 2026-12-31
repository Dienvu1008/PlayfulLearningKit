# Phase 09 baseline audit

Baseline: `main` at `9da1861`, Flutter 3.47.2 / Dart 3.13.2. Audited 2026-12-31.

## Defects found in code

| ID | Finding | Evidence | Fix |
|----|---------|----------|-----|
| A1 | `InMemoryRepository.transaction` did not serialize. A rollback in one transaction restored a snapshot that wiped writes committed meanwhile by another transaction, and concurrent read-modify-write lost updates (20 increments gave 1). `SqliteRepository` was correct. Production apps use SQLite, but `CharacterEngine`, `RoomEngine` and `EventProcessor` each serialize only themselves, so engines sharing an in-memory store could corrupt each other. | Probe script: counters `{}` instead of `{b: 1}`; `n=1` instead of 20 | Serialized queue with zone-based nesting, same semantics as SQLite. Two new repository contract tests that both stores must pass. |
| A2 | Schema v1 has no foreign keys. `PRAGMA foreign_keys = ON` is set, but no table declares `REFERENCES`, so profile-owned rows can be orphaned. | `migrations.dart`: 9 tables, 0 `REFERENCES` | Migration 2 (Milestone 2). |
| A3 | No API deletes a profile. | Repository interface | Milestone 2. |

## Documentation that overstated evidence

| Document | Claim | Reality | Corrected to |
|----------|-------|---------|--------------|
| ARCHITECTURE.md | "SQLite implementation uses WAL, foreign keys" | FK enforcement on, no FK constraints | States the real schema |
| PROJECT_STATUS.md, ECOSYSTEM.md | "Database migrations (v1 to v2 …)", "tested with a real v1 to v2 upgrade" | The production schema has only ever had version 1. The v2 in `migration_test.dart` is a synthetic `ALTER TABLE` that tests the migration runner, not a shipped migration. | "Migration runner tested with a synthetic migration"; a real migration arrives in Milestone 2 |
| DECISIONS.md ADR 0002 | "Android verified in Phase 08" | Android was build-verified only | "Android build verified; runtime unverified" |
| TEST_REPORT.md | Totals of 76, 104, 184 and 205 in different places, with integration tests counted inconsistently | Per-milestone counts were not cumulative | One recount table per milestone from now on, produced by running every suite |
| RELEASE_READINESS.md | "205 automated tests" | 205 was unit and widget tests only; 2 Windows integration tests are separate | Separate counts |

## CI coverage versus local evidence

| Check | Local | CI before Phase 09 |
|-------|-------|--------------------|
| Format, analyze | yes | yes (format on Ubuntu only) |
| Dart unit tests (core, sqlite, kit, tool) | yes | yes, Ubuntu and Windows |
| Flutter widget tests (5 packages and apps) | yes | yes |
| Content validation | yes | yes |
| Learning Demo Windows integration test | yes | yes |
| 3D viewer Windows integration test | yes | **no**: only `flutter build windows`. Not mentioned anywhere |
| Android builds | 3 apps | 3 apps (debug) |
| Android runtime | no | no |

## Profile lifecycle (as found)

- Create: `profiles.ensure` (idempotent, keeps `origin_app`).
- Read: progress, inventory and so on.
- Export, restore: `kit.backup`, no authorization check.
- Delete: **missing**.
