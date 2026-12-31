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
| `packages/playful_flutter` | Flutter widgets and renderer abstraction |
| `tools/` | Content validator and catalog tooling |
| `examples/` | Demo consumer apps |
| `content/` | Original demo content packs |
| `docs/` | Architecture, ADRs, integration guide |

## Build and test

Requirements: Flutter 3.47+ (Dart 3.13+).

```powershell
flutter pub get          # resolves the whole pub workspace
dart format --set-exit-if-changed .
dart analyze
dart test packages/playful_core
```

Run package tests from inside each package directory (native build hooks only run there):

```powershell
foreach ($p in 'playful_core','playful_storage_sqlite','playful_kit') { Push-Location packages/$p; dart test; Pop-Location }
Push-Location packages/playful_flutter; flutter test; Pop-Location
```n
## Run the Learning Demo

```powershell
cd examples/learning_app
flutter run -d windows            # or an Android device
flutter test integration_test -d windows
```n
See [docs/INTEGRATION.md](docs/INTEGRATION.md) and [docs/EVENT_CONTRACT.md](docs/EVENT_CONTRACT.md).

## Documents

- [ARCHITECTURE.md](ARCHITECTURE.md)
- [ROADMAP.md](ROADMAP.md)
- [DECISIONS.md](DECISIONS.md)
- [RISK_REGISTER.md](RISK_REGISTER.md)
- [CONTRIBUTING.md](CONTRIBUTING.md)
- [AUTONOMOUS_EXECUTION_STATUS.md](AUTONOMOUS_EXECUTION_STATUS.md)
