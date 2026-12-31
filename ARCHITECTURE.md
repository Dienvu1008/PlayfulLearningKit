# Architecture

## Goals

Subject-agnostic, offline-first, deterministic, extensible rewards for children's apps. Domain logic never imports Flutter. Rendering never leaks into domain definitions.

## Packages and dependency direction

```
examples/*  ──►  playful_flutter ──►  playful_kit ──►  playful_core
                                          │
                                          └──►  playful_storage_sqlite ──►  playful_core
tools/content_tool ──►  playful_core
```

- `playful_core` (pure Dart). All rules and models. Defines `PlayfulRepository`. Ships an in-memory repository used in unit tests.
- `playful_storage_sqlite` (pure Dart + `sqlite3`). Persistent repository with transactions and schema migrations.
- `playful_kit` (pure Dart). The only API consumer apps need: `PlayfulLearningKit.initialize`, `events.submit`, read APIs. Hides engines and storage.
- `playful_flutter` (Flutter). Widgets (XP bar, gallery, reward toast), image/asset resolution, renderer abstraction.
- `tools/content_tool`. CLI that validates content packs; runs in CI.

Package count is deliberately small. Engines (scoring, rewards, achievements, inventory) live inside `playful_core` as separate libraries with no cross imports except through models. They can be split later if a consumer needs one alone.

## Core model

| Concept | Notes |
|---------|-------|
| `PlayfulEvent` | `eventId`, `eventType`, `schemaVersion`, `sourceApp`, `profileId`, `activityId`, `occurredAt`, `attributes`. JSON round-trippable. |
| `Profile` | Local profile id, display name, XP, level, timestamps, schema version. Owned by the kit, referenced by apps through `profileId`. |
| `GamificationConfig` | Scoring rules, XP rules, level curve, achievement definitions, reward rules. Pure data (JSON). |
| `ContentCatalog` | Items, collections, characters, rooms. Versioned, loaded from content packs. |
| `EventResult` | Outcome of processing one event: score, XP awarded, grants, achievements, status. Persisted for replay. |

## Event processing pipeline

One database transaction per event:

1. Validate event (shape, schema version, known fields).
2. Duplicate check on `(sourceApp, eventId)`. Same id and same payload hash returns the stored result unchanged. Same id with different payload is rejected as a conflict.
3. Ensure profile exists.
4. Compute activity score from attributes (completion, accuracy, difficulty, effort). Speed is never an input.
5. Compute XP from XP rules (participation, completion, effort, improvement bonus). Never negative.
6. Update profile counters, level, activity progress.
7. Evaluate reward rules. Each grant has a deterministic grant key, stored with a unique constraint, so a grant can happen once.
8. Evaluate achievements against counters. Achievement rewards go through the same grant path. Repeats until no new grants (bounded).
9. Persist the `EventResult`.

Any exception rolls back the whole transaction. The event is then not recorded and can be resubmitted.

## Persistence and consistency

Repository interface in `playful_core`. SQLite implementation uses WAL, `user_version` migrations and, from schema 2, foreign keys from every profile-owned table to `profiles` with `ON DELETE CASCADE` (schema 1 had none). Consistency model: single writer per database file, serializable per-event transactions. Future sync (not implemented) appends to the same event and grant logs, which are keyed by globally unique ids, so merges are set unions. Ownership boundary: a profile belongs to one local store; `sourceApp` is recorded on every event but does not partition inventory, so multiple apps share one profile when they share a store.

## Content and assets

Content packs are directories with `manifest.json`, catalog JSON and asset files. Assets are referenced by id and relative path, with hash, license and provenance recorded. Widgets resolve assets through an `AssetResolver`, never by hardcoded path. See `docs/CONTENT_PACKS.md` when added in Phase 03.

## Rendering

`ItemRenderer` abstraction in `playful_flutter`. 2D renderer first (SVG/PNG). 3D is an optional capability behind capability checks, with 2D fallback. See ADRs.

## Responsible design

No negative XP, no streak punishment, no timers, no randomized rewards, no ads, no network by default. Rarity is a descriptive label only. See ADR 0006.

## Phase 09 additions

- **Ownership and lifecycle.** Profile-owned tables reference `profiles` with `ON DELETE CASCADE` (schema 2). Both repositories refuse writes for unknown profiles. `deleteProfile` is atomic.
- **Guardian boundary.** `playful_kit` asks a `GuardianAuthorizer` before export, restore, delete and sync; default denies. Unguarded storage functions live in `package:playful_core/storage_admin.dart`, which the SDK does not export.
- **Transactions.** Both repositories serialize transactions; nested calls join the outer transaction.
- **Packaging.** Kit packages depend on each other by relative path, so a Git dependency on `packages/playful_kit` resolves all of them from one commit.
- **3D lifecycle.** `ModelViewer3D` releases its GL context when it falls back and stops a ticker that three_js starts late.

Details: `docs/DATABASE.md`, `docs/PRIVACY.md`, `docs/SCORING.md`, `docs/PERFORMANCE.md`, `docs/INTEGRATION.md`.