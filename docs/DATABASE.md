# Database

`playful_storage_sqlite` stores everything in one SQLite file. The schema version is `PRAGMA user_version`.

## Migration history (production)

| Version | Released | Change |
|---------|----------|--------|
| 1 | 9da1861 and earlier | Initial 9 tables. **No foreign keys.** |
| 2 | Phase 09 | Every profile-owned table (`events`, `xp_ledger`, `counters`, `activity_progress`, `achievements`, `grants`, `inventory`, `documents`) gets `FOREIGN KEY (profile_id) REFERENCES profiles(id) ON DELETE CASCADE`. Tables are rebuilt in place. Rows that point to a missing profile are moved to `orphan_records` (table name, profile id, row as JSON), not dropped. |

Migration 1 is frozen: `schema_v2_test.dart` checks its SHA-256. Never edit a released migration; append a new one.

## How migrations run

1. Read `user_version`. If it is higher than this build knows, throw `DatabaseTooNewException` **before writing anything**. A test checks the file is byte-identical afterwards.
2. Enable WAL, then switch foreign key enforcement off (SQLite ignores that pragma inside a transaction, and table rebuilds need it off).
3. Run each pending migration in its own `BEGIN IMMEDIATE` transaction. Before commit, run `PRAGMA foreign_key_check`; any violation rolls the migration back.
4. Switch foreign key enforcement on for normal use.

## Integrity rules

- Profile-owned records cannot be written for a profile that does not exist. Both `SqliteRepository` (by foreign key) and `InMemoryRepository` (by check) refuse. This is part of the repository contract tests.
- `saveProfile` is an UPSERT. `INSERT OR REPLACE` must never be used on `profiles`: REPLACE deletes the old row and would cascade-delete everything the profile owns. A contract test guards this.
- `deleteProfile(id)` deletes the profile row inside a transaction and the cascade removes every owned row. If any part fails, nothing is deleted (tested with a trigger that aborts mid-cascade).
- Transactions are serialized per repository. A rollback only undoes its own writes.

## Evidence

| Test | What it proves |
|------|----------------|
| `schema_v2_test.dart`: real v1 upgrade | A v1 store built by the full event pipeline (2 profiles, 6 events, ledger, grants, inventory, achievements, room and character documents) plus one orphan row is upgraded. Every row of every real profile is identical before and after, the orphan is in `orphan_records`, `foreign_key_check` is empty, idempotency still works, new ledger entries sort after migrated ones, and deletion cascades. |
| `schema_v2_test.dart`: other cases | Fresh store has 8 cascading foreign keys; unknown-profile writes refused; mid-cascade failure rolls back; newer DB untouched byte-for-byte; a faulty migration that leaves broken references is rolled back. |
| Repository contract (both stores) | Empty profile deletion, unknown profile deletion, full profile deletion with a second profile untouched, re-registering a deleted id, deletion rolled back by an outer failing transaction, profile update keeps owned rows. |
| `migration_test.dart` | The migration **runner** with synthetic scripts (not production migrations). |
