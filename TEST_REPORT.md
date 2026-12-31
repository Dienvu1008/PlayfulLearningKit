# Test Report

All commands run on Windows 11, Flutter 3.47.2 / Dart 3.13.2. Package tests must be run from inside the package directory so that native build hooks (sqlite3) execute.

| Milestone | Package | Result |
|-----------|---------|--------|
| 1 | playful_core | 38 passed |
| 2 | playful_core | 48 passed (adds repository contract for in-memory) |
| 2 | playful_storage_sqlite | 15 passed (contract, restart persistence, newer-schema refusal, concurrency) |
| 2 | playful_kit | 5 passed (demo pack, vertical slice with restart, collection completion, two apps) |
| 2 | `dart analyze` (whole workspace) | no issues |
