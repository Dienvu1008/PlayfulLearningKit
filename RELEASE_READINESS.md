# Release Readiness

**Verdict: not ready for a public release.** It is ready for internal use and integration trials in the owner's own apps on Windows. These blockers remain:

| Blocker | Why | Who |
|---------|-----|-----|
| License not chosen | No `LICENSE`. Code and the original demo art are all-rights-reserved by default. See `docs/LICENSING.md`. | Owner |
| Android runtime not verified | Every Android build passes, locally and in CI. An emulator run was tried but not finished: the shared emulator was unstable ("system died") and another project's work was using it. | Needs a free device or a stable emulator |
| 3D performance not measured in release mode or on devices | Debug Windows ran at about 12 fps. | Next step |

## Acceptance checklist (Phase 08)

| Criterion | Status |
|-----------|--------|
| Critical tests pass | Yes at 9da1861: 205 unit and widget tests plus 2 Windows integration tests (see TEST_REPORT.md). |
| Android build succeeds | Yes, debug APKs for all three apps, locally and in CI. Release APK of the Learning Demo is 20.2 MB (x64). |
| Windows build succeeds | Yes. Native integration tests pass for the Learning Demo and the 3D viewer. |
| Core works offline | Yes. No network code exists in the kit. |
| 2D fallback functional | Yes. Tested for unsupported platforms, a switched-off 3D renderer, and a broken model. |
| Supported 3D has real platform verification | Windows yes (screenshot and frame counts). Android no. |
| No known critical bugs | None known. |
| Public APIs documented | Yes. Doc comments on every public member, enforced by the `public_member_api_docs` lint in core. Plus `docs/INTEGRATION.md`. |
| A new developer can build and run from docs | README "Build and test" and "Run" sections. The setup gotchas are documented (CMake 3.31.4, `kotlin.incremental=false`, running tests from package folders). |

## Audits

**Dependencies.** See `docs/DEPENDENCIES.md`. All runtime dependencies are MIT or BSD-3-Clause and compatible with any license choice. Dependabot is on for pub and GitHub Actions.

**Assets.** All 37 asset files are original. They were authored for this project by `tool/gen_*` scripts and hand-written SVG. Provenance is recorded per asset and checked by the validator. Their license is pending too, so the validator reports 37 warnings.

**Privacy.** Data stays on the device. A profile holds a nickname, progress and cosmetic choices. The kit has no analytics, ads, accounts or network code, and sync is an interface only. Not yet built: a guardian gate before export or push, and a profile delete API.

**Child-safety rules.** These are enforced by code and tests:
- XP is never negative, and config with negative XP is rejected.
- There are no random rewards.
- Rarity is a label only.
- Streaks never reset: `days.active` only counts up.
- Speed is not a scoring input.
- Wrong answers still earn participation XP.

**Security.**
- Pack paths cannot leave the pack folder.
- SVGs with scripts, event handlers or external references are rejected.
- Model size is capped before parsing.
- All SQL uses bound parameters.
- No secrets exist in the repo.
