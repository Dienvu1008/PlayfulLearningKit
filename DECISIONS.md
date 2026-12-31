# Architecture Decision Records

Each ADR is short. Status values: Accepted, Superseded, Proposed.

## ADR 0001: Dart pub workspace, no Melos
**Status:** Accepted.
Dart 3.13 supports native pub workspaces (`workspace:` in root `pubspec.yaml`, `resolution: workspace` in members). One `pub get` resolves everything. Melos adds a tool and its dependency tree for features (scripts, filtering) that plain shell scripts cover at this size. Revisit if CI affected-package filtering becomes costly.

## ADR 0002: SQLite via `sqlite3` package directly, not Drift
**Status:** Accepted (verified by tests on Windows; Android verified in Phase 08).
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

## ADR 0007: 3D renderer selection deferred to Phase 06
**Status:** Proposed.
Candidates: `flutter_scene` (Flutter GPU, requires Impeller), `three_js`, `flutter_3d_controller` and `model_viewer_plus` (WebView based). Selected only after a platform test on Android and Windows. Domain model stays renderer-independent.
