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
