# Risk Register

| ID | Risk | Likelihood | Impact | Mitigation |
|----|------|-----------|--------|------------|
| R1 | No 3D library works well on both Android and Windows | High | Medium | 3D optional. Evaluate by running on both. 2D fallback always available. |
| R2 | `sqlite3` native build hook fails on a target platform | Low | High | Verified at runtime on Windows and the Android emulator (Phase 09), and in an external Git consumer. Repository interface permits alternates. |
| R3 | Rule configuration schema changes break existing content | Medium | Medium | `schema_version` on every JSON document, migration tests. |
| R4 | Reward rules accidentally create manipulative mechanics | Low | High | Config validation rejects negative XP. No random rewards in API. Review in ADR 0006. |
| R5 | License undecided blocks reuse | Certain | Medium | Pending owner decision. See docs/LICENSING.md. |
| R6 | Asset provenance gaps | Medium | High | Validator requires license and creator fields. Only original demo assets. |
| R7 | Hardware 3D performance cannot be measured in this environment | High | Medium | Windows release measured on a GPU; Android measured only on a software-rendered emulator and labelled as such. No device claims. |
| R8 | Newer Flutter stable deprecates `package:flutter/material.dart` in favor of `package:material_ui` (seen on CI's latest stable) | Certain | Low | CI pinned to Flutter 3.47.2. Plan a migration to `material_ui` before moving the pin. |
| R9 | `three_js_angle_renderer` 0.0.2 starts its ticker after disposal and disposes uninitialized scenes | Occurred | Medium | Worked around in `ModelViewer3D`; covered by `fallback_test`. Re-check on every three_js upgrade. |
| R10 | Physical Android devices behave differently from the emulator (GPU drivers, memory, storage speed) | Medium | High | Run `android_runtime_test` and the release benchmark on low-end and mid-range phones before wide rollout. |
| R11 | Consumer apps ship a guardian check a child can pass (one-tap dialog) | Medium | High | `docs/PRIVACY.md` sets the bar; default denies. Review each consumer's implementation. |
| R12 | Scoring rules not validated by educators | Certain | Medium | Rules are data; `docs/SCORING.md` documents rationale. Owner to arrange review. |
| R13 | A consumer pins a branch instead of a tag and receives breaking changes | Medium | Medium | Integration guide requires tag or SHA and a committed lock file. |
