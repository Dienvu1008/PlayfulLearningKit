# Risk Register

| ID | Risk | Likelihood | Impact | Mitigation |
|----|------|-----------|--------|------------|
| R1 | No 3D library works well on both Android and Windows | High | Medium | 3D optional. Evaluate by running on both. 2D fallback always available. |
| R2 | `sqlite3` native build hook fails on a target platform | Low | High | Verified on Windows in tests. Android build in Phase 08. Repository interface permits alternates. |
| R3 | Rule configuration schema changes break existing content | Medium | Medium | `schema_version` on every JSON document, migration tests. |
| R4 | Reward rules accidentally create manipulative mechanics | Low | High | Config validation rejects negative XP. No random rewards in API. Review in ADR 0006. |
| R5 | License undecided blocks reuse | Certain | Medium | Pending owner decision. See docs/LICENSING.md. |
| R6 | Asset provenance gaps | Medium | High | Validator requires license and creator fields. Only original demo assets. |
| R7 | Hardware 3D performance cannot be measured in this environment | High | Medium | Report only what was measured. No Android device performance claims without a device. |
