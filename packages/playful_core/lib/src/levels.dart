import 'dart:math' as math;

import 'json_reader.dart';

/// Where a profile stands within the level ladder.
class LevelProgress {
  /// Creates a progress snapshot.
  const LevelProgress({
    required this.level,
    required this.xp,
    required this.levelStartXp,
    required this.nextLevelXp,
  });

  /// Current level, starting at 1.
  final int level;

  /// Total XP.
  final int xp;

  /// XP at which [level] began.
  final int levelStartXp;

  /// XP at which the next level begins, or null at max level.
  final int? nextLevelXp;

  /// True at the highest level.
  bool get isMax => nextLevelXp == null;

  /// XP earned within the current level.
  int get xpIntoLevel => xp - levelStartXp;

  /// XP needed to reach the next level, or 0 at max.
  int get xpToNext => nextLevelXp == null ? 0 : nextLevelXp! - xp;

  /// 0..1 progress to the next level; 1 at max.
  double get fraction =>
      nextLevelXp == null ? 1 : xpIntoLevel / (nextLevelXp! - levelStartXp);
}

/// Maps XP to levels. Implementations must be monotonic.
abstract class LevelCurve {
  /// Const constructor.
  const LevelCurve();

  /// Parses `{"type": "thresholds"|"polynomial", ...}`.
  factory LevelCurve.fromJson(JsonReader r) {
    switch (r.oneOf('type', ['thresholds', 'polynomial'])) {
      case 'thresholds':
        return ThresholdLevelCurve.fromJson(r);
      default:
        return PolynomialLevelCurve.fromJson(r);
    }
  }

  /// Total XP required to reach [level] (level 1 requires 0).
  int xpForLevel(int level);

  /// Highest reachable level, or null when unbounded.
  int? get maxLevel;

  /// Level reached with [xp] total.
  int levelForXp(int xp) {
    var level = 1;
    while ((maxLevel == null || level < maxLevel!) &&
        xp >= xpForLevel(level + 1)) {
      level++;
    }
    return level;
  }

  /// Progress snapshot for [xp].
  LevelProgress progress(int xp) {
    final level = levelForXp(xp);
    final isMax = maxLevel != null && level >= maxLevel!;
    return LevelProgress(
      level: level,
      xp: xp,
      levelStartXp: xpForLevel(level),
      nextLevelXp: isMax ? null : xpForLevel(level + 1),
    );
  }

  /// JSON form.
  Map<String, Object?> toJson();
}

/// Explicit XP threshold per level. `thresholds[0]` must be 0.
class ThresholdLevelCurve extends LevelCurve {
  /// Creates a curve from strictly increasing [thresholds].
  ThresholdLevelCurve(List<int> thresholds)
    : thresholds = List.unmodifiable(thresholds) {
    if (thresholds.isEmpty || thresholds.first != 0) {
      throw ConfigException('levels.thresholds', 'first threshold must be 0');
    }
    for (var i = 1; i < thresholds.length; i++) {
      if (thresholds[i] <= thresholds[i - 1]) {
        throw ConfigException(
          'levels.thresholds[$i]',
          'must be greater than the previous',
        );
      }
    }
  }

  /// Parses thresholds.
  factory ThresholdLevelCurve.fromJson(JsonReader r) {
    final raw = r.map['thresholds'];
    if (raw is! List || raw.any((e) => e is! int)) {
      throw ConfigException('${r.path}.thresholds', 'expected list of ints');
    }
    return ThresholdLevelCurve(raw.cast<int>());
  }

  /// XP at which each level begins; index 0 is level 1.
  final List<int> thresholds;

  @override
  int? get maxLevel => thresholds.length;

  @override
  int xpForLevel(int level) =>
      thresholds[level.clamp(1, thresholds.length) - 1];

  @override
  Map<String, Object?> toJson() => {
    'type': 'thresholds',
    'thresholds': thresholds,
  };
}

/// `xp(level) = round(base * (level - 1) ^ exponent)`, optionally capped.
class PolynomialLevelCurve extends LevelCurve {
  /// Creates a curve.
  PolynomialLevelCurve({this.base = 100, this.exponent = 1.5, this.maxLevel}) {
    if (base <= 0 || exponent < 1) {
      throw ConfigException(
        'levels',
        'base must be > 0 and exponent >= 1 to stay monotonic',
      );
    }
  }

  /// Parses a curve.
  factory PolynomialLevelCurve.fromJson(JsonReader r) => PolynomialLevelCurve(
    base: r.optInt('base', 100),
    exponent: r.optNum('exponent', 1.5),
    maxLevel: r.has('max_level') ? r.integer('max_level') : null,
  );

  /// XP for level 2.
  final int base;

  /// Growth exponent.
  final double exponent;

  @override
  final int? maxLevel;

  @override
  int xpForLevel(int level) =>
      level <= 1 ? 0 : (base * math.pow(level - 1, exponent)).round();

  @override
  Map<String, Object?> toJson() => {
    'type': 'polynomial',
    'base': base,
    'exponent': exponent,
    if (maxLevel != null) 'max_level': maxLevel,
  };
}
