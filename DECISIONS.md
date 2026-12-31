# Architecture Decision Records

Each ADR is short. Status values: Accepted, Superseded, Proposed.

## ADR 0001: Dart pub workspace, no Melos
**Status:** Accepted.
Dart 3.13 supports native pub workspaces (`workspace:` in root `pubspec.yaml`, `resolution: workspace` in members). One `pub get` resolves everything. Melos adds a tool and its dependency tree for features (scripts, filtering) that plain shell scripts cover at this size. Revisit if CI affected-package filtering becomes costly.

## ADR 0002: SQLite via `sqlite3` package directly, not Drift
**Status:** Accepted (verified by tests on Windows; Android build verified, runtime status in PROJECT_STATUS.md).
Candidates: `drift` 2.36 (code generation, typed queries), `sqlite3` 3.9.5 (thin binding, native library bundled through build hooks, MIT). The schema is small and partly document-shaped. Direct SQL keeps the persistence package pure Dart, makes transactions explicit, and avoids `build_runner`. Cost: hand-written SQL and mapping, mitigated by a repository contract test suite that runs against both the in-memory and SQLite implementations.

## ADR 0003: Pure Dart domain with async repository interface
**Status:** Accepted.
Engines depend on `PlayfulRepository` with `Future` methods and a `transaction` wrapper, even though SQLite is synchronous, so other backends (IndexedDB, remote) remain possible.

## ADR 0004: Event idempotency key is `(sourceApp, eventId)` plus payload hash
**Status:** Accepted.
Replay of the same event returns the stored result. Reuse of an id with different content is a conflict error, never silently ignored.

## ADR 0005: Rules are data, evaluated by generic condition and metric primitives
**Status:** Accepted.
Achievements and reward rules use conditions over event attributes and named profile counters. No subject-specific code exists in core. Apps extend by defining new event types and attributes in configuration.

## ADR 0006: Child-safety constraints are architectural
**Status:** Accepted.
XP values are validated non-negative at config load. No random reward API exists. Rarity is a label with no effect on grant logic. Streak-style achievements count cumulative distinct days and never reset.

## ADR 0007: three_js for the optional 3D viewer
**Status:** Accepted (Windows platform verified, Android build verified only).
Evaluated (pub.dev data and docs, December 2026):

| Candidate | Finding |
|-----------|---------|
| `flutter_scene` 0.25 | Most capable, but needs Flutter 3.47.6 or newer and Flutter GPU switched on in the platform runners. This machine has 3.47.2 and shares its SDK with other projects, so it was not upgraded. Revisit when the SDK pin moves. |
| `flutter_3d_controller` 3.0 | WebView based (model-viewer). Windows support is labelled beta and needs extra tooling (NuGet, WebView2). |
| `model_viewer_plus`, `o3d`, `babylonjs_viewer` | WebView plugins without Windows support. |
| `three_js` 0.3.1 (MIT) | Pure Dart plus ANGLE. Documents Windows (Direct3D 11) and Android. GLB loader, animation mixer, orbit controls. Works with Flutter 3.47.2. |

Chosen: `three_js`. Test evidence: a native Windows integration test loads the GLB, plays clips, measures frames, captures the window, falls back for a broken model and checks disposal. Android: debug APK builds (needs CMake 3.31.4 in the SDK and `kotlin.incremental=false` when pub cache and project are on different drives). Known upstream issues listed by the package: tone mapping on Windows, morph targets on some Android devices. The viewer is a separate package so apps that do not need 3D do not pull ANGLE.

## ADR 0008: Foreign keys with cascade, orphans quarantined, UPSERT for profiles
**Status:** Accepted (Phase 09).
Schema 1 had no foreign keys, so profile data could be orphaned and there was no safe way to delete a profile. Schema 2 rebuilds every profile-owned table with `ON DELETE CASCADE`. Alternatives: manual per-table deletes (easy to miss a table when tables are added later) or soft delete (keeps children's data after a guardian asked for removal). Cascade makes deletion complete by construction. Existing rows with no profile are moved to `orphan_records` instead of being dropped, because the kit must never silently discard data. `saveProfile` became an UPSERT, because `INSERT OR REPLACE` would trigger the cascade. `InMemoryRepository` enforces the same ownership rule so tests behave like production. Details: `docs/DATABASE.md`.

## ADR 0009: Guardian authorization in the SDK, deny by default, apiVersion 2
**Status:** Accepted (Phase 09).
Export, restore, deletion and sync act on a child's entire record, so they need an adult's approval. Putting that check in UI widgets would let any other code path skip it. The SDK therefore calls a `GuardianAuthorizer` supplied by the consumer app before each of these operations and refuses with `GuardianDeniedException` if it does not approve. The default is `DenyAllGuardian`, so an app that forgets to configure one fails closed. The kit asks on every call (no cached approvals) so apps fully control prompt frequency. The unguarded functions moved to `package:playful_core/storage_admin.dart`, which the SDK does not re-export. This breaks the 0.1 backup API, so the API version moves from 1 to 2 and the packages to 0.2.0 (pre-1.0, minor bump for a breaking change). Limit: the app owns the repository object, so code with direct repository access is trusted.

## ADR 0010: Score measures the result; persistence and participation go to capped XP
**Status:** Accepted (Phase 09).
The Phase 09 audit found that the attempts bonus inside the activity score made a retry score higher than the same first-try result, and that uncapped participation XP could be farmed by opening and leaving an activity. The score now depends only on completion, accuracy and difficulty (default `effort_points` 0). Persistence earns a small XP bonus. Participation, improvement and persistence rules carry a per-activity daily cap, tracked in profile counters inside the event transaction so caps are deterministic and replay-safe. Days are the child's local date when the app sends `local_date`. Rationale and tests: `docs/SCORING.md`. Not validated by educators.

## ADR 0011: Relative path dependencies inside the repository; consumers pin Git tags
**Status:** Accepted (Phase 09).
Kit packages declared each other as `any` (hosted). A consumer depending on `packages/playful_kit` through Git therefore failed: pub looked for `playful_storage_sqlite` on pub.dev (reproduced with an external project). Packages now use `path:` dependencies relative to the repository. In the workspace they resolve as workspace members; for a Git consumer pub resolves them inside the same checkout. Verified with a fresh project outside the repository pinned to a commit. Alternatives: publishing to pub.dev (needs a license decision) or a private package server (infrastructure). Consumers pin a tag (`v0.2.0`) or SHA and commit `pubspec.lock`.
