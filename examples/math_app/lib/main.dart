import 'package:flutter/material.dart';
import 'package:playful_flutter/playful_flutter.dart';
import 'package:playful_kit/playful_kit.dart';

import 'math.dart';

void main() => runApp(const MathDemoApp());

/// "Math Demo" consumer app. It uses exactly the same kit, widgets and content
/// pack as Learning Demo; only the activities and the app id differ.
class MathDemoApp extends StatelessWidget {
  /// Creates the app. [repository] and [databasePath] are for tests.
  const MathDemoApp({super.key, this.repository, this.databasePath});

  /// Storage override.
  final PlayfulRepository? repository;

  /// Database file override.
  final String? databasePath;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Math Demo',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF00897B)),
      useMaterial3: true,
    ),
    home: PlayfulBootstrap(
      appId: 'math_demo',
      profileId: 'local_kid',
      profileName: 'Mai',
      loadPack: () => ContentPack.fromBundle('playful_demo_pack'),
      repository: repository,
      databasePath: databasePath,
      builder: (_) => const MathHome(),
    ),
  );
}

/// Tabs: practice, gallery, friends, room.
class MathHome extends StatefulWidget {
  /// Creates the shell.
  const MathHome({super.key});

  @override
  State<MathHome> createState() => _MathHomeState();
}

class _MathHomeState extends State<MathHome> {
  var _tab = 0;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      toolbarHeight: 72,
      title: const SizedBox(width: 320, child: LevelBar()),
    ),
    body: RewardListener(
      child: IndexedStack(
        index: _tab,
        children: const [
          PracticePage(),
          GalleryPage(categories: {'sticker', 'badge'}),
          CharactersPage(),
          RoomPage(),
        ],
      ),
    ),
    bottomNavigationBar: NavigationBar(
      selectedIndex: _tab,
      onDestinationSelected: (i) => setState(() => _tab = i),
      destinations: const [
        NavigationDestination(icon: Icon(Icons.calculate), label: 'Practice'),
        NavigationDestination(
          icon: Icon(Icons.collections_bookmark),
          label: 'Gallery',
        ),
        NavigationDestination(icon: Icon(Icons.pets), label: 'Friends'),
        NavigationDestination(icon: Icon(Icons.bed), label: 'Room'),
      ],
    ),
  );
}

var _eventCounter = 0;
final _attempts = <MathLevel, int>{};
var _sessionCompleted = 0;

/// Unique id for a user action. Real apps persist it with the pending event.
String _newId() =>
    'math_${DateTime.now().microsecondsSinceEpoch}_${_eventCounter++}';

/// Math practice by level. Reports `exercise_completed` after each quiz and
/// `goal_completed` after every third quiz.
class PracticePage extends StatelessWidget {
  /// Creates the page.
  const PracticePage({super.key});

  Future<void> _run(BuildContext context, MathLevel level) async {
    final attempt = _attempts[level] = (_attempts[level] ?? 0) + 1;
    final accuracy = await Navigator.of(context).push<double>(
      MaterialPageRoute(
        builder: (_) => MathQuizPage(level: level, seed: attempt),
      ),
    );
    if (accuracy == null || !context.mounted) return;
    final scope = PlayfulScope.of(context);
    await scope.kit.events.report(
      eventId: _newId(),
      eventType: 'exercise_completed',
      profileId: scope.profileId,
      activityId: 'math_${level.name}',
      completed: true,
      accuracy: accuracy,
      difficulty: level.name,
      attempts: attempt,
      localDate: PlayfulEvent.localDateOf(DateTime.now()),
    );
    _sessionCompleted++;
    if (_sessionCompleted % 3 == 0) {
      await scope.kit.events.report(
        eventId: _newId(),
        eventType: 'goal_completed',
        profileId: scope.profileId,
        activityId: 'daily_goal',
        completed: true,
        localDate: PlayfulEvent.localDateOf(DateTime.now()),
        extra: {'goal': 'three_exercises'},
      );
    }
  }

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      for (final (level, title, hint) in const [
        (MathLevel.easy, 'Add up to 10', 'A gentle start'),
        (MathLevel.medium, 'Add and subtract to 50', 'Going further'),
        (MathLevel.hard, 'Big numbers and times tables', 'A real challenge'),
      ])
        Card(
          child: ListTile(
            minVerticalPadding: 16,
            leading: const Icon(Icons.calculate, size: 36),
            title: Text(title),
            subtitle: Text(hint),
            trailing: const Icon(Icons.play_circle_fill, size: 36),
            onTap: () => _run(context, level),
          ),
        ),
    ],
  );
}

/// Five multiple-choice questions. Wrong answers show the right one; no timer.
class MathQuizPage extends StatefulWidget {
  /// Creates the quiz.
  const MathQuizPage({super.key, required this.level, this.seed = 1});

  /// Level to practice.
  final MathLevel level;

  /// Seed for the questions.
  final int seed;

  @override
  State<MathQuizPage> createState() => _MathQuizPageState();
}

class _MathQuizPageState extends State<MathQuizPage> {
  late final _questions = buildQuestions(widget.level, seed: widget.seed);
  var _index = 0;
  var _correct = 0;
  int? _picked;

  @override
  Widget build(BuildContext context) {
    final q = _questions[_index];
    final last = _index + 1 == _questions.length;
    return Scaffold(
      appBar: AppBar(
        title: Text('Question ${_index + 1} of ${_questions.length}'),
      ),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '${q.prompt} = ?',
              style: Theme.of(context).textTheme.displaySmall,
            ),
            const SizedBox(height: 24),
            for (final o in q.options)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: FilledButton.tonal(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(56),
                    backgroundColor: _picked == null
                        ? null
                        : o == q.answer
                        ? Colors.green.shade200
                        : o == _picked
                        ? Colors.orange.shade100
                        : null,
                  ),
                  onPressed: _picked != null
                      ? null
                      : () => setState(() {
                          _picked = o;
                          if (o == q.answer) _correct++;
                        }),
                  child: Text(
                    '$o',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
              ),
            if (_picked != null) ...[
              Text(
                _picked == q.answer
                    ? 'Yes! Well done.'
                    : 'Good try! The answer is ${q.answer}.',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 12),
              FilledButton(
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(56),
                ),
                onPressed: () {
                  if (last) {
                    Navigator.of(context).pop(_correct / _questions.length);
                  } else {
                    setState(() {
                      _index++;
                      _picked = null;
                    });
                  }
                },
                child: Text(last ? 'Finish' : 'Next'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
