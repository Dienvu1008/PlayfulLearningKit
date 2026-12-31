# Release Readiness (0.2.0, Phase 09)

**Internal integration: ready.** The owner's own apps can depend on `v0.2.0` through Git (`docs/INTEGRATION.md`), on Windows and Android, with the limits below.

**Public release: not ready.** The blockers:

| Blocker | Who |
|---------|-----|
| No license chosen. Code and demo art are all rights reserved. | Owner |
| Not run on a physical Android device (emulator only). | Needs a device |
| Scoring rules not reviewed by educators. | Owner or educators |
| Content for real apps does not exist yet (the demo pack is placeholder art with a pending license). | Content team |

## Phase 09 acceptance

| Requirement | Status |
|-------------|--------|
| Foreign keys, real append-only migration, data preserved | Done. Schema 2; v1 upgrade preserves every row; orphans quarantined; migration 1 frozen by hash. |
| Transactional profile deletion, no orphans, rollback on failure | Done. Tested on both stores, including a mid-cascade fault. |
| Newer database never modified by an older app | Done. Byte-identical check. A defect where the journal mode was changed before refusing was fixed. |
| Guardian contract, SDK-enforced, deny by default | Done. `GuardianAuthorizer`, `DenyAllGuardian`; unguarded functions not exported by the SDK. |
| Scoring audit and regression tests | Done. Attempts bonus removed from score; daily caps; local days. Tests fail against the old rules. |
| Android runtime | Done on an emulator (locally and in CI). Not done on hardware. |
| 3D release performance | Measured on Windows (GPU) and the Android emulator (software). See `docs/PERFORMANCE.md`. |
| CI | Every suite, content validation, Windows integration, 2D fallback, Android builds and emulator runtime gate merges. The GPU render test is labelled hardware-dependent and informational. |
| Integration docs, Git pinning | Done and verified with an external consumer. |

## Privacy and safety checks

- The kit has no network code, analytics, ads or accounts.
- Export, restore, delete and sync need a guardian.
- No negative XP, no randomness, no streak penalty, no speed scoring.
- Repeatable XP is capped per activity per day.
- The SQLite file is not encrypted; the kit relies on the OS sandbox (`docs/PRIVACY.md`).
