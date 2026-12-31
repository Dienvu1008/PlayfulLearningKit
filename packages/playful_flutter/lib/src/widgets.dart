import 'dart:async';

import 'package:flutter/material.dart';
import 'package:playful_kit/playful_kit.dart';

import 'scope.dart';

/// Shows an item through the registered renderers, with a safe fallback.
class ItemImage extends StatelessWidget {
  /// Creates an item image.
  const ItemImage({
    super.key,
    required this.item,
    this.size,
    this.locked = false,
  });

  /// Item to show.
  final ItemDefinition item;

  /// Square size; null fills the available space.
  final double? size;

  /// Draw as a dark silhouette (item not owned yet).
  final bool locked;

  @override
  Widget build(BuildContext context) {
    final scope = PlayfulScope.of(context);
    final catalog = scope.kit.catalog;
    final renderer = scope.renderers.pick(item, catalog);
    Widget child = renderer == null
        ? const Icon(Icons.image_not_supported_outlined)
        : renderer.build(
            context,
            item: item,
            catalog: catalog,
            resolver: scope.resolver,
            size: size,
          );
    if (locked) {
      child = ExcludeSemantics(
        child: ColorFiltered(
          colorFilter: const ColorFilter.mode(
            Color(0xFF8A8FA3),
            BlendMode.srcATop,
          ),
          child: Opacity(opacity: 0.45, child: child),
        ),
      );
    }
    return child;
  }
}

/// XP and level for the active profile.
class LevelBar extends StatelessWidget {
  /// Creates the bar.
  const LevelBar({super.key});

  @override
  Widget build(BuildContext context) => KitQuery<ProgressSnapshot?>(
    query: (kit, id) => kit.progress.of(id),
    builder: (context, snap) {
      if (snap == null) return const SizedBox.shrink();
      final l = snap.level;
      final theme = Theme.of(context);
      final label = l.isMax
          ? 'Level ${l.level}, maximum level, ${snap.xp} XP'
          : 'Level ${l.level}, ${l.xpToNext} XP to next level';
      return Semantics(
        label: label,
        child: ExcludeSemantics(
          child: Row(
            children: [
              CircleAvatar(
                radius: 22,
                backgroundColor: theme.colorScheme.primaryContainer,
                child: Text(
                  '${l.level}',
                  style: theme.textTheme.titleLarge?.copyWith(
                    color: theme.colorScheme.onPrimaryContainer,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: LinearProgressIndicator(
                        value: l.fraction,
                        minHeight: 14,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text('${snap.xp} XP', style: theme.textTheme.labelLarge),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

/// Shows a celebration dialog when an event earns something new.
///
/// Place it below the app's `Navigator` (for example inside a `Scaffold`).
class RewardListener extends StatefulWidget {
  /// Creates the listener.
  const RewardListener({super.key, required this.child});

  /// App content.
  final Widget child;

  @override
  State<RewardListener> createState() => _RewardListenerState();
}

class _RewardListenerState extends State<RewardListener> {
  StreamSubscription<EventResult>? _sub;
  PlayfulLearningKit? _kit;
  final _queue = <EventResult>[];
  var _showing = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final kit = PlayfulScope.of(context).kit;
    if (!identical(kit, _kit)) {
      _sub?.cancel();
      _kit = kit;
      _sub = kit.results.listen((r) {
        if (_worthCelebrating(r)) {
          _queue.add(r);
          _next();
        }
      });
    }
  }

  static bool _worthCelebrating(EventResult r) =>
      r.newItems.isNotEmpty ||
      r.unlockedAchievements.isNotEmpty ||
      r.completedCollections.isNotEmpty ||
      r.leveledUp;

  Future<void> _next() async {
    if (_showing || _queue.isEmpty || !mounted) return;
    _showing = true;
    final r = _queue.removeAt(0);
    final scope = PlayfulScope.of(context);
    await showDialog<void>(
      context: context,
      builder: (_) => scope.rewrap(RewardDialog(result: r)),
    );
    _showing = false;
    _next();
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// The celebration card for one [EventResult].
class RewardDialog extends StatelessWidget {
  /// Creates the dialog.
  const RewardDialog({super.key, required this.result});

  /// What was earned.
  final EventResult result;

  @override
  Widget build(BuildContext context) {
    final scope = PlayfulScope.of(context);
    final catalog = scope.kit.catalog;
    final config = scope.kit.configuration.gamification;
    final theme = Theme.of(context);
    final items = [
      for (final id in result.newItems)
        if (catalog.item(id) != null) catalog.item(id)!,
    ];
    final achievements = [
      for (final id in result.unlockedAchievements)
        config.achievements.where((a) => a.id == id),
    ].expand((e) => e).toList();
    final reduce = scope.motionReduced(context);

    Widget pop(Widget child) => reduce
        ? child
        : TweenAnimationBuilder<double>(
            tween: Tween(begin: 0.6, end: 1),
            duration: const Duration(milliseconds: 350),
            curve: Curves.easeOutBack,
            builder: (_, v, c) => Transform.scale(scale: v, child: c),
            child: child,
          );

    return AlertDialog(
      title: Semantics(
        header: true,
        child: Text(result.leveledUp ? 'Level ${result.level}!' : 'Great job!'),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (result.xpAwarded > 0)
              Text(
                '+${result.xpAwarded} XP',
                style: theme.textTheme.headlineSmall?.copyWith(
                  color: theme.colorScheme.primary,
                ),
              ),
            const SizedBox(height: 8),
            for (final a in achievements)
              ListTile(
                leading: const Icon(Icons.emoji_events, color: Colors.amber),
                title: Text(a.title),
                subtitle: Text(a.description),
              ),
            if (items.isNotEmpty) const SizedBox(height: 8),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final i in items)
                  pop(
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ItemImage(item: i, size: 96),
                        Text(i.name, style: theme.textTheme.labelLarge),
                      ],
                    ),
                  ),
              ],
            ),
            for (final c in result.completedCollections)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  'Collection complete: ${catalog.collection(c)?.name ?? c}',
                  style: theme.textTheme.titleMedium,
                ),
              ),
          ],
        ),
      ),
      actions: [
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(96, 48)),
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Yay!'),
        ),
      ],
    );
  }
}
