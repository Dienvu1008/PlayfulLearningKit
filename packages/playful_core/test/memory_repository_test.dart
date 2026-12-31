import 'package:playful_core/playful_core.dart';
import 'package:playful_core/testing.dart';

void main() {
  runRepositoryContract('in-memory', () async => InMemoryRepository());
}
