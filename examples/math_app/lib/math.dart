import 'dart:math' as math;

/// One arithmetic question.
class MathQuestion {
  /// Creates a question.
  const MathQuestion(this.prompt, this.answer, this.options);

  /// For example `7 + 5`.
  final String prompt;

  /// Right answer.
  final int answer;

  /// Shuffled choices including [answer].
  final List<int> options;
}

/// Difficulty labels reported to the kit. The kit treats them as plain text
/// configured in its scoring rules.
enum MathLevel {
  /// Sums up to 10.
  easy,

  /// Sums and differences up to 50.
  medium,

  /// Two digit sums and differences, and small products.
  hard,
}

/// Builds a deterministic set of questions for [level] from [seed], so tests
/// and replays see the same exercise.
List<MathQuestion> buildQuestions(
  MathLevel level, {
  int count = 5,
  int seed = 1,
}) {
  final rng = math.Random(seed * 31 + level.index);
  final out = <MathQuestion>[];
  while (out.length < count) {
    int a, b, answer;
    String op;
    switch (level) {
      case MathLevel.easy:
        a = rng.nextInt(6) + 1;
        b = rng.nextInt(5) + 1;
        op = '+';
        answer = a + b;
      case MathLevel.medium:
        a = rng.nextInt(30) + 10;
        b = rng.nextInt(20) + 1;
        if (rng.nextBool()) {
          op = '+';
          answer = a + b;
        } else {
          op = '-';
          answer = a - b;
        }
      case MathLevel.hard:
        final kind = rng.nextInt(3);
        if (kind == 0) {
          a = rng.nextInt(60) + 20;
          b = rng.nextInt(40) + 10;
          op = '+';
          answer = a + b;
        } else if (kind == 1) {
          a = rng.nextInt(60) + 40;
          b = rng.nextInt(30) + 10;
          op = '-';
          answer = a - b;
        } else {
          a = rng.nextInt(8) + 2;
          b = rng.nextInt(8) + 2;
          op = '×';
          answer = a * b;
        }
    }
    final wrong = <int>{};
    while (wrong.length < 3) {
      final delta = rng.nextInt(9) - 4;
      final w = answer + (delta == 0 ? 5 : delta);
      if (w != answer && w >= 0) wrong.add(w);
    }
    final options = [answer, ...wrong]..shuffle(rng);
    out.add(MathQuestion('$a $op $b', answer, options));
  }
  return out;
}
