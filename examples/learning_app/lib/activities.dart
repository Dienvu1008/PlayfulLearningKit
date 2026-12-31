import 'package:flutter/material.dart';
import 'package:playful_flutter/playful_flutter.dart';
import 'package:playful_kit/playful_kit.dart';

/// One multiple choice question of the demo spelling exercise.
class Question {
  /// Creates a question.
  const Question(this.prompt, this.options, this.answer);

  /// Question text.
  final String prompt;

  /// Choices.
  final List<String> options;

  /// Index of the right choice.
  final int answer;
}

/// Demo questions. The kit knows nothing about them.
const spellingQuestions = [
  Question('Which letter does "cat" start with?', ['c', 'k', 's'], 0),
  Question('Which letter does "dog" start with?', ['b', 'd', 'g'], 1),
  Question('Which letter does "sun" start with?', ['s', 'z', 'x'], 0),
];

var _counter = 0;

/// Builds a unique event id for a user action. Real apps should persist the
/// id with the pending event so a retry reuses it.
String newEventId() =>
    'evt_${DateTime.now().microsecondsSinceEpoch}_${_counter++}';

/// Learning activities that report events to the kit.
class ActivitiesPage extends StatelessWidget {
  /// Creates the page.
  const ActivitiesPage({super.key});

  Future<void> _report(
    BuildContext context, {
    required String type,
    required String activityId,
    double? accuracy,
    int attempts = 1,
    String difficulty = 'medium',
  }) async {
    final scope = PlayfulScope.of(context);
    await scope.kit.events.report(
      eventId: newEventId(),
      eventType: type,
      profileId: scope.profileId,
      activityId: activityId,
      completed: true,
      accuracy: accuracy,
      difficulty: difficulty,
      attempts: attempts,
      localDate: PlayfulEvent.localDateOf(DateTime.now()),
    );
  }

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      _ActivityCard(
        icon: Icons.spellcheck,
        title: 'Spelling: first letters',
        subtitle: '3 questions',
        onStart: () async {
          final attempts = ++_spellingAttempts;
          final accuracy = await Navigator.of(
            context,
          ).push<double>(MaterialPageRoute(builder: (_) => const QuizPage()));
          if (accuracy != null && context.mounted) {
            await _report(
              context,
              type: 'exercise_completed',
              activityId: 'spelling_first_letters',
              accuracy: accuracy,
              attempts: attempts,
            );
          }
        },
      ),
      _ActivityCard(
        icon: Icons.menu_book,
        title: 'Lesson: Greetings',
        subtitle: 'Read and finish',
        onStart: () => _report(
          context,
          type: 'lesson_completed',
          activityId: 'lesson_greetings',
        ),
      ),
      _ActivityCard(
        icon: Icons.auto_stories,
        title: 'Reading: The little rocket',
        subtitle: 'A short story',
        onStart: () => _report(
          context,
          type: 'reading_activity_completed',
          activityId: 'story_little_rocket',
        ),
      ),
      _ActivityCard(
        icon: Icons.fitness_center,
        title: 'Challenge: hard words',
        subtitle: 'Try something tricky',
        onStart: () => _report(
          context,
          type: 'exercise_completed',
          activityId: 'challenge_hard_words',
          accuracy: 0.6,
          difficulty: 'hard',
        ),
      ),
    ],
  );
}

var _spellingAttempts = 0;

class _ActivityCard extends StatelessWidget {
  const _ActivityCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onStart,
  });
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) => Card(
    child: ListTile(
      minVerticalPadding: 16,
      leading: Icon(icon, size: 36),
      title: Text(title),
      subtitle: Text(subtitle),
      trailing: const Icon(Icons.play_circle_fill, size: 36),
      onTap: onStart,
    ),
  );
}

/// A forgiving quiz. Wrong answers show the right one and move on; there are
/// no timers and no penalties.
class QuizPage extends StatefulWidget {
  /// Creates the quiz.
  const QuizPage({super.key});

  @override
  State<QuizPage> createState() => _QuizPageState();
}

class _QuizPageState extends State<QuizPage> {
  var _index = 0;
  var _correct = 0;
  int? _picked;

  void _pick(int i) {
    if (_picked != null) return;
    setState(() {
      _picked = i;
      if (i == spellingQuestions[_index].answer) _correct++;
    });
  }

  void _next() {
    if (_index + 1 == spellingQuestions.length) {
      Navigator.of(context).pop(_correct / spellingQuestions.length);
    } else {
      setState(() {
        _index++;
        _picked = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final q = spellingQuestions[_index];
    return Scaffold(
      appBar: AppBar(
        title: Text('Question ${_index + 1} of ${spellingQuestions.length}'),
      ),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(q.prompt, style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 24),
            for (var i = 0; i < q.options.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: FilledButton.tonal(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(56),
                    backgroundColor: _picked == null
                        ? null
                        : i == q.answer
                        ? Colors.green.shade200
                        : i == _picked
                        ? Colors.orange.shade100
                        : null,
                  ),
                  onPressed: () => _pick(i),
                  child: Text(
                    q.options[i],
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
              ),
            if (_picked != null) ...[
              Text(
                _picked == q.answer
                    ? 'Yes! Well done.'
                    : 'Good try! The answer is "${q.options[q.answer]}".',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 12),
              FilledButton(
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(56),
                ),
                onPressed: _next,
                child: Text(
                  _index + 1 == spellingQuestions.length ? 'Finish' : 'Next',
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
