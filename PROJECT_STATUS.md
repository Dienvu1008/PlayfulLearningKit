# Project Status

Labels: Designed, Implemented, Unit tested, Integration tested, Platform verified, Hardware verified, Experimental, Blocked.

| Area | Status | Evidence |
|------|--------|----------|
| Architecture docs, ADRs, risk register | Designed | `ARCHITECTURE.md`, `DECISIONS.md` |
| Event contract v1, validation, idempotency | Unit tested | `playful_core/test`, `docs/EVENT_CONTRACT.md` |
| Activity scoring, XP ledger, levels | Unit tested | `playful_core/test` |
| Achievements (counter based), reward rules, grant keys | Unit tested | `playful_core/test/processor_test.dart` |
| Item catalog, inventory, collections (logic) | Unit tested | `processor_test.dart`, `playful_kit/test` |
| In-memory and SQLite repositories | Unit tested, Windows platform verified | shared contract suite, restart test |
| SDK facade `playful_kit` | Integration tested (Dart VM, real SQLite file, restart) | `playful_kit/test/vertical_slice_test.dart` |
| Flutter widgets: LevelBar, RewardListener, Gallery, item detail | Widget tested | `playful_flutter/test` (6 tests) |
| Learning Demo app, first vertical slice | Integration tested on Windows desktop (real SQLite, app restart) | `examples/learning_app/integration_test` |
| Android | Build verified for all 3 apps (debug, plus a 20.2 MB x64 release APK of the Learning Demo). A release APK **installed successfully** on an Android 14 emulator. Running the app and integration tests was **not completed**: the emulator was unstable and in use by another project | CI `Android debug build` job |
| Content packs: manifest, loader (bundle and folder), validator CLI, sync, HTML preview | Unit tested (22 tool tests, 6 loader tests). Validator runs in CI | 	ools/content_tool/test, playful_flutter/test/content_pack_test.dart |
| Thumbnail generation, asset caching beyond Flutter defaults | Not done | thumbnails are the vector assets themselves |
| Characters, wardrobe, compatibility rules, animations (presets, fallback), persistence | Unit tested (20 engine tests), SDK tested with SQLite restart, widget tested (9), rendering checked with real SVGs | `character_engine_test.dart`, `vertical_slice_test.dart`, `characters_ui_test.dart`, `visual_render_test.dart` |
| Rooms: catalog, placement rules with snapping, normalized layouts, persistence, drag/tap/nudge UI, interactions | Unit tested (24 engine tests), SDK tested with SQLite restart, widget tested (6), Windows integration tested (restore after restart) | `room_engine_test.dart`, `room_ui_test.dart`, `integration_test/persistence_test.dart` |
| GLB inspection and budgets (validator, `inspect` command) | Unit tested (12 tests) | `tools/content_tool/test/glb_test.dart` |
| 3D viewer (three_js): load, orbit, clips, stats, fallback, disposal | Windows: platform verified by native integration test with captured screenshot. Android: builds, **not run** (no device). Release-mode and device performance: **not measured** | `examples/viewer_3d_demo/integration_test`, `docs/RENDERING.md` |
| Second consumer app (Math Demo), shared kit, source preserved, origin ownership | Widget tested (2), kit integration tested with a shared SQLite file | `examples/math_app/test`, `ecosystem_test.dart` |
| Backup, restore, sync interface (`ProfileSnapshot`, `SyncTransport`) | Integration tested (round trip, conflict refusal, transport double). No real transport shipped | `ecosystem_test.dart` |
| Wire and API compatibility guards (golden event hash, API surface test) | Unit tested | `ecosystem_test.dart` |
| Migration runner (rollback on failure, newer DB refused) | Unit tested with a **synthetic** test migration. The production schema was version 1 only until Phase 09 | `migration_test.dart` |

License: pending owner decision.
