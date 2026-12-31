import 'package:flutter/material.dart';
import 'package:playful_flutter/playful_flutter.dart';
import 'package:playful_kit/playful_kit.dart';

import 'activities.dart';

void main() => runApp(const LearningDemoApp());

/// "Learning Demo" consumer app. It owns the learning content and UI; rewards,
/// inventory and the gallery come from PlayfulLearningKit.
class LearningDemoApp extends StatefulWidget {
  /// Creates the app. [repository] and [databasePath] are for tests.
  const LearningDemoApp({super.key, this.repository, this.databasePath});

  /// Storage override.
  final PlayfulRepository? repository;

  /// Database file override.
  final String? databasePath;

  @override
  State<LearningDemoApp> createState() => _LearningDemoAppState();
}

class _LearningDemoAppState extends State<LearningDemoApp> {
  var _reduceMotion = false;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Learning Demo',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF6C4DF0)),
      useMaterial3: true,
      materialTapTargetSize: MaterialTapTargetSize.padded,
    ),
    home: PlayfulBootstrap(
      appId: 'learning_demo',
      profileId: 'local_kid',
      profileName: 'Mai',
      loadPack: () => ContentPack.fromBundle('playful_demo_pack'),
      repository: widget.repository,
      databasePath: widget.databasePath,
      preferences: PlayfulPreferences(reduceMotion: _reduceMotion),
      builder: (context) => HomeShell(
        reduceMotion: _reduceMotion,
        onReduceMotion: (v) => setState(() => _reduceMotion = v),
      ),
    ),
  );
}

/// Two tabs: learning activities and the gallery.
class HomeShell extends StatefulWidget {
  /// Creates the shell.
  const HomeShell({
    super.key,
    required this.reduceMotion,
    required this.onReduceMotion,
  });

  /// Current setting.
  final bool reduceMotion;

  /// Called when the user toggles motion.
  final ValueChanged<bool> onReduceMotion;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  var _tab = 0;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      toolbarHeight: 72,
      title: const SizedBox(width: 320, child: LevelBar()),
      actions: [
        Tooltip(
          message: 'Reduce motion',
          child: Switch(
            value: widget.reduceMotion,
            onChanged: widget.onReduceMotion,
          ),
        ),
        const SizedBox(width: 8),
      ],
    ),
    body: RewardListener(
      child: IndexedStack(
        index: _tab,
        children: const [
          ActivitiesPage(),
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
        NavigationDestination(icon: Icon(Icons.school), label: 'Learn'),
        NavigationDestination(
          icon: Icon(Icons.collections_bookmark),
          label: 'Gallery',
        ),
        NavigationDestination(icon: Icon(Icons.pets), label: 'Friends'),
        NavigationDestination(icon: Icon(Icons.bed), label: 'Room'),
        NavigationDestination(icon: Icon(Icons.bed), label: 'Room'),
      ],
    ),
  );
}
