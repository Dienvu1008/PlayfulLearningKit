/// Storage-level administration without authorization checks: whole-profile
/// export and restore.
///
/// Not re-exported by `package:playful_kit`. Consumer apps use
/// `kit.backup`, which requires a guardian's approval. Import this library
/// only in trusted tooling or tests.
library;

export 'src/snapshot_store.dart';
