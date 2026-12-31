/// Public SDK of PlayfulLearningKit.
///
/// Consumer apps import only this library.
library;

export 'package:playful_core/playful_core.dart' hide EventProcessor;
export 'package:playful_storage_sqlite/playful_storage_sqlite.dart'
    show SqliteRepository, DatabaseTooNewException;

export 'src/guardian.dart';
export 'src/playful_learning_kit.dart';
export 'src/views.dart';
