# Contributing

1. Keep `playful_core` free of Flutter imports.
2. Every rule or engine change needs a unit test. Persistence changes need a contract test that runs on both repositories.
3. Run before committing:
   ```powershell
   dart format .
   dart analyze
   dart test packages/playful_core packages/playful_storage_sqlite packages/playful_kit
   ```
4. Use Conventional Commits (`feat:`, `fix:`, `docs:`, `test:`, `chore:`).
5. Never commit secrets, personal data, or assets without recorded provenance and license.
6. Child-safety rules (ADR 0006) are not negotiable: no negative XP, no random rewards, no punishment mechanics.
