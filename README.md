# PlayfulLearningKit

A reusable, offline-first gamification, rewards, collectibles, character, gallery and room framework for children's educational apps, written in Dart and Flutter.

A learning app reports a structured, subject-independent event (for example `exercise_completed`). The kit scores it, grants XP, evaluates achievements and reward rules, unlocks collectible items, and stores everything locally. Flutter widgets then show the gallery, characters and rooms.

> **License status: pending.** The owner has not chosen a license. No `LICENSE` file is present and this repository is not open source. See [docs/LICENSING.md](docs/LICENSING.md).

## Status

See [PROJECT_STATUS.md](PROJECT_STATUS.md) for what is designed, implemented, tested and platform verified. Nothing is claimed beyond that file.

## Repository layout

| Path | Purpose |
|------|---------|
| `packages/playful_core` | Pure Dart domain: events, scoring, XP, levels, achievements, rewards, catalog, inventory, collections, repository interfaces, in-memory store |
| `packages/playful_storage_sqlite` | Pure Dart SQLite implementation of the repository interfaces |
| `packages/playful_kit` | Public SDK facade (`PlayfulLearningKit`) that consumer apps depend on |
| `packages/playful_flutter` | Flutter widgets: LevelBar, RewardListener, GalleryPage, CharactersPage, RoomPage, renderer abstraction, content pack loader |
| `packages/playful_render_3d` | Optional GLB viewer (three_js) with 2D fallback |
| `tools/content_tool` | `playful_content validate / sync / preview / inspect` |
| `examples/learning_app`, `examples/math_app` | Two consumer apps sharing the same kit |
| `examples/viewer_3d_demo` | 3D viewer demo |
| `content/` | Original demo content packs |
| `docs/` | Architecture, ADRs, integration guide |

## Build and test

Requirements: Flutter 3.47+ (Dart 3.13+).

```powershell
flutter pub get          # resolves the whole pub workspace
dart format --set-exit-if-changed .
flutter analyze
```

Run package tests from inside each package directory (native build hooks only run there):

```powershell
foreach ($p in 'packages/playful_core','packages/playful_storage_sqlite','packages/playful_kit','tools/content_tool') { Push-Location $p; dart test; Pop-Location }
foreach ($p in 'packages/playful_flutter','packages/playful_render_3d','examples/learning_app','examples/math_app') { Push-Location $p; flutter test; Pop-Location }
```
## Run the demos

Android builds need CMake 3.31.4 in the Android SDK (`sdkmanager "cmake;3.31.4"`).

### Learning Demo

```powershell
cd examples/learning_app
flutter run -d windows            # or an Android device
flutter test integration_test -d windows
```
### Math Demo

```powershell
cd examples/math_app; flutter run -d windows
```

### 3D viewer

```powershell
cd examples/viewer_3d_demo; flutter run -d windows
flutter test integration_test -d windows   # real GPU path
```

Inside each app: Learn/Practice tab reports activities, Gallery tab shows stickers, collections and achievements, Friends tab customizes characters, Room tab decorates the bedroom.

See [docs/INTEGRATION.md](docs/INTEGRATION.md) [docs/EVENT_CONTRACT.md](docs/EVENT_CONTRACT.md), [docs/CONTENT_PACKS.md](docs/CONTENT_PACKS.md), [docs/RENDERING.md](docs/RENDERING.md), [docs/ECOSYSTEM.md](docs/ECOSYSTEM.md).

## Documents

- [ARCHITECTURE.md](ARCHITECTURE.md)
- [ROADMAP.md](ROADMAP.md)
- [DECISIONS.md](DECISIONS.md)
- [RISK_REGISTER.md](RISK_REGISTER.md)
- [CONTRIBUTING.md](CONTRIBUTING.md)
- [AUTONOMOUS_EXECUTION_STATUS.md](AUTONOMOUS_EXECUTION_STATUS.md)
