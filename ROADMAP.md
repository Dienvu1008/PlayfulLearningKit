# Roadmap

Maturity labels are defined in [PROJECT_STATUS.md](PROJECT_STATUS.md).

| Phase | Scope | State |
|-------|-------|-------|
| 00 to 08 | Architecture, gamification, collectibles, content tooling, characters, rooms, 3D, two consumer apps, hardening | Done (0.1.0) |
| 09 | Integration readiness, data integrity, guardian authorization, scoring audit, Android runtime, 3D performance, CI, Git consumers | Done (0.2.0), except hardware verification |

## Next (proposed, not started)

1. Physical Android device run of `android_runtime_test` and the release benchmark (low-end and mid-range phones).
2. Owner license decision; then a public release.
3. Educator review of `docs/SCORING.md`.
4. First real consumer integration (separate repository, pinned to `v0.2.0`).
5. Longer memory soak for the 3D viewer; decide whether to keep three_js or move to flutter_scene when the Flutter SDK pin moves (R1, R8).
6. Optional: encrypted database (SQLCipher) for apps that need it.
