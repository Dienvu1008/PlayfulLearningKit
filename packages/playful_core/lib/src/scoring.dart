import 'event.dart';
import 'json_reader.dart';

/// Configuration for the activity score (0..100).
///
/// Time and speed are deliberately not inputs. All parts are optional points
/// added together and clamped to 0..100.
class ScoringConfig {
  /// Creates a configuration.
  const ScoringConfig({
    this.completionPoints = 40,
    this.accuracyPoints = 40,
    this.difficultyPoints = const {'easy': 0, 'medium': 5, 'hard': 10},
    this.effortPoints = 0,
    this.effortMinAttempts = 2,
  });

  /// Parses `scoring` from JSON; absent keys use defaults.
  factory ScoringConfig.fromJson(JsonReader r) {
    final diff = r.freeMap('difficulty_points');
    final c = ScoringConfig(
      completionPoints: r.optInt('completion_points', 40),
      accuracyPoints: r.optInt('accuracy_points', 40),
      effortPoints: r.optInt('effort_points', 0),
      effortMinAttempts: r.optInt('effort_min_attempts', 2),
      difficultyPoints: diff.isEmpty
          ? const {'easy': 0, 'medium': 5, 'hard': 10}
          : {
              for (final e in diff.entries)
                e.key: e.value is int
                    ? e.value as int
                    : throw ConfigException(
                        '${r.path}.difficulty_points.${e.key}',
                        'expected int',
                      ),
            },
    );
    final all = [
      c.completionPoints,
      c.accuracyPoints,
      c.effortPoints,
      ...c.difficultyPoints.values,
    ];
    if (all.any((v) => v < 0)) {
      throw ConfigException(r.path, 'scoring points must not be negative');
    }
    return c;
  }

  /// Points for a completed activity.
  final int completionPoints;

  /// Points at accuracy 1.0, scaled linearly.
  final int accuracyPoints;

  /// Bonus points by difficulty label.
  final Map<String, int> difficultyPoints;

  /// Points added to the activity score after several attempts. Defaults to
  /// 0 and is discouraged: it makes a retry score higher than the same result
  /// on the first try. Reward persistence with a capped XP rule instead (see
  /// docs/SCORING.md).
  final int effortPoints;

  /// Attempts needed to earn [effortPoints].
  final int effortMinAttempts;

  /// JSON form.
  Map<String, Object?> toJson() => {
    'completion_points': completionPoints,
    'accuracy_points': accuracyPoints,
    'difficulty_points': difficultyPoints,
    'effort_points': effortPoints,
    'effort_min_attempts': effortMinAttempts,
  };
}

/// Result of scoring one event.
class ActivityScore {
  /// Creates a score.
  const ActivityScore(this.value, this.parts);

  /// 0..100.
  final int value;

  /// Contribution of each component, for explanation in UIs.
  final Map<String, int> parts;
}

/// Computes [ActivityScore] from event attributes. Pure and deterministic.
class ScoringEngine {
  /// Creates an engine.
  const ScoringEngine(this.config);

  /// Active configuration.
  final ScoringConfig config;

  /// Scores [event].
  ActivityScore score(PlayfulEvent event) {
    final a = event.attributes;
    final parts = <String, int>{};
    if (a['completed'] == true) parts['completion'] = config.completionPoints;
    final accuracy = a['accuracy'];
    if (accuracy is num) {
      parts['accuracy'] = (accuracy * config.accuracyPoints).round();
    }
    final difficulty = a['difficulty'];
    if (difficulty is String && a['completed'] == true) {
      final bonus = config.difficultyPoints[difficulty];
      if (bonus != null && bonus > 0) parts['difficulty'] = bonus;
    }
    final attempts = a['attempts'];
    if (config.effortPoints > 0 &&
        attempts is int &&
        attempts >= config.effortMinAttempts &&
        a['completed'] == true) {
      parts['effort'] = config.effortPoints;
    }
    final total = parts.values.fold<int>(0, (s, v) => s + v);
    return ActivityScore(total.clamp(0, 100), Map.unmodifiable(parts));
  }
}
