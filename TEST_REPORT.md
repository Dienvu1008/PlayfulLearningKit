# Test Report

Environment: Windows 11, Flutter 3.47.2 / Dart 3.13.2. Dart package tests must run from inside the package directory so native build hooks (sqlite3) execute.

## Milestone 2: SDK, Flutter widgets, Learning Demo

| Command | Result |
|---------|--------|
| `dart test` in `packages/playful_core` | 48 passed |
| `dart test` in `packages/playful_storage_sqlite` | 15 passed |
| `dart test` in `packages/playful_kit` | 5 passed |
| `flutter test` in `packages/playful_flutter` | 6 passed |
| `flutter test` in `examples/learning_app` | 1 passed |
| `flutter test integration_test -d windows` in `examples/learning_app` | 1 passed (native Windows app, real SQLite file, simulated restart) |
| `flutter analyze` (whole workspace) | no issues |
| `dart format --set-exit-if-changed .` | no changes |
| `flutter build apk --debug` | success, 161.7 MB debug APK, `libsqlite3.so` present for arm64-v8a, armeabi-v7a, x86_64 |

Total automated tests: 76 (75 unit/widget + 1 integration).

Not tested: Android runtime (no device or emulator), accessibility with a screen reader, performance.

## Milestone 3: content tooling (Phase 03)

| Command | Result |
|---------|--------|
| `dart test` in `tools/content_tool` | 22 passed |
| `flutter test` in `packages/playful_flutter` | 12 passed (6 added for external pack loading) |
| `dart test` in core / sqlite / kit | 48 / 15 / 5 passed |
| `flutter test` in `examples/learning_app` | 1 passed |
| `dart run bin/playful_content.dart validate ../../content/demo_pack` | 0 errors, 7 warnings (license pending) |
| `flutter analyze` | no issues |

Total automated tests: 104 (103 unit/widget + 1 integration, integration not re-run in this milestone).

Local note: after Windows or Android builds, `flutter test` in the app can fail with a shader "Vulkan" stage error from a stale build cache. `flutter clean` in the app fixes it. CI is unaffected.
## Milestone 4: characters and customization (Phase 04)

| Suite | Result |
|-------|--------|
| playful_core | 68 passed |
| playful_storage_sqlite | 15 passed |
| playful_kit | 6 passed |
| tools/content_tool | 22 passed |
| playful_flutter | 22 passed (includes real-SVG render check of 6 wearables on 2 characters) |
| examples/learning_app | 1 passed |
| flutter analyze | no issues |

Total: 134 automated tests. Windows integration test not re-run locally this milestone (CI runs it). Characters are 2D only; interactions are limited to animation presets.

## Milestone 5: rooms (Phase 05)

| Suite | Result |
|-------|--------|
| playful_core | 92 passed |
| playful_kit | 7 passed |
| playful_flutter | 29 passed |
| examples/learning_app widget test | 1 passed |
| Windows integration test (native app, real SQLite, restart restores room) | 1 passed |
| flutter analyze | no issues |

## Milestone 6: 3D (Phase 06)

| Suite | Result |
|-------|--------|
| tools/content_tool | 34 passed (12 new GLB tests) |
| playful_render_3d | 5 passed |
| examples/viewer_3d_demo widget test | 1 passed |
| examples/viewer_3d_demo integration test, Windows desktop | 1 passed. Loaded 108-triangle GLB, 2 clips, 38 frames in the measured window, about 12 fps (debug build), screenshot showed the shaded model, broken model fell back to 2D, viewer count returned to baseline |
| Android debug APK of the 3D demo | built. Needs CMake 3.31.4 in the SDK and ``kotlin.incremental=false``. Not run on a device |
| playful_core / sqlite / kit / flutter / learning_app | 92 / 15 / 7 / 29 / 1 passed |
| flutter analyze | no issues |

Total automated tests: 184 (183 unit/widget, plus 3 integration tests run on Windows across the learning and viewer apps are counted separately: learning persistence 1, viewer 1).

## Milestone 7: ecosystem (Phase 07)

| Suite | Result |
|-------|--------|
| playful_core | 92 passed |
| playful_storage_sqlite | 20 passed (5 migration tests) |
| playful_kit | 21 passed (compat, ownership, backup, milestones) |
| tools/content_tool | 34 passed |
| playful_flutter | 29 passed |
| playful_render_3d | 5 passed |
| learning_app / math_app / viewer_3d_demo widget tests | 1 / 2 / 1 passed |
| flutter analyze | no issues |

## Phase 09 (0.2.0), recounted by running every suite

Earlier milestone totals in this file were per-milestone snapshots, not running totals. This section replaces them as the current figure.

### Unit and widget tests (CI run 52963732179, commit 360bf64; identical locally)

| Suite | Tests |
|-------|-------|
| packages/playful_core | 102 |
| packages/playful_storage_sqlite | 36 |
| packages/playful_kit | 44 |
| tools/content_tool | 34 |
| packages/playful_flutter | 29 |
| packages/playful_render_3d | 5 |
| examples/learning_app | 2 |
| examples/math_app | 3 |
| examples/viewer_3d_demo | 1 |
| **Total** | **256**, all passing on Ubuntu and Windows |

### Integration tests on real platforms

| Test | Windows (local) | Windows (CI) | Android 14 emulator (local, isolated AVD `plk_phase09`) | Android emulator (CI) |
|------|-----------------|--------------|------------------------|-----------------------|
| learning_app `persistence_test` (1) | pass | pass | n/a | n/a |
| learning_app `android_runtime_test` write + verify, process killed between (2) | n/a | n/a | pass (normal and 480x854 screens) | pass |
| viewer_3d_demo `fallback_test` (5) | pass | pass | pass | pass |
| viewer_3d_demo `viewer_test` (1, GPU) | pass (11 fps debug, 106 colors) | pass, informational (13 fps, 73 colors, software adapter) | not run (asserts a Windows screenshot) | not run |

Android runtime evidence: the restored state equals the written state (XP 808, level 7, 19 items, 42 events, hat equipped, bed at 0.3/0.85). `integrity_check` = ok, 0 foreign key violations, `user_version` 2, WAL. The same XP (808) came out on CI, which confirms deterministic scoring across machines.

### Mutation checks (tests fail when the fix is reverted)

| Test | Reverted to | Result |
|------|-------------|--------|
| `scoring_audit_test` | 9da1861 demo rules | 4 failures |
| `navigation_test` | duplicate Room tab | fails with "duplicate tab: [Learn, Gallery, Friends, Room, Room]" |
| `fallback_test` (Windows) | previous `viewer.dart` | 3 failures |
| Repository contract (in-memory) | unserialized transactions | probe showed lost updates (1 of 20) and a rollback wiping another transaction |

### Not tested

Physical Android devices, iOS, macOS, Linux, Web, screen readers, long memory soak.
