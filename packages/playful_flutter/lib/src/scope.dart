import 'package:flutter/material.dart';
import 'package:playful_kit/playful_kit.dart';

import 'asset_resolver.dart';
import 'renderer.dart';

/// Accessibility and comfort preferences.
class PlayfulPreferences {
  /// Creates preferences.
  const PlayfulPreferences({
    this.reduceMotion = false,
    this.soundEnabled = true,
  });

  /// Disable celebratory motion.
  final bool reduceMotion;

  /// Whether optional sound feedback may play.
  final bool soundEnabled;
}

/// Provides the kit, the active profile and presentation services to widgets.
class PlayfulScope extends InheritedWidget {
  /// Creates a scope.
  const PlayfulScope({
    super.key,
    required this.kit,
    required this.profileId,
    required this.resolver,
    required this.renderers,
    this.preferences = const PlayfulPreferences(),
    required super.child,
  });

  /// The initialized SDK.
  final PlayfulLearningKit kit;

  /// Active profile.
  final String profileId;

  /// Asset resolver of the loaded pack.
  final AssetResolver resolver;

  /// Renderers tried in order.
  final RendererRegistry renderers;

  /// Comfort settings.
  final PlayfulPreferences preferences;

  /// Returns [child] wrapped in a scope with the same values. Use it for
  /// routes and dialogs, which live under the Navigator and so outside this
  /// scope.
  Widget rewrap(Widget child) => PlayfulScope(
    kit: kit,
    profileId: profileId,
    resolver: resolver,
    renderers: renderers,
    preferences: preferences,
    child: child,
  );

  /// Nearest scope. Throws if none exists.
  static PlayfulScope of(BuildContext context) {
    final s = context.dependOnInheritedWidgetOfExactType<PlayfulScope>();
    assert(
      s != null,
      'No PlayfulScope found. Wrap your app in PlayfulBootstrap.',
    );
    return s!;
  }

  /// Whether motion should be reduced, combining the app setting with the
  /// platform accessibility setting.
  bool motionReduced(BuildContext context) =>
      preferences.reduceMotion || MediaQuery.of(context).disableAnimations;

  @override
  bool updateShouldNotify(PlayfulScope old) =>
      kit != old.kit ||
      profileId != old.profileId ||
      resolver != old.resolver ||
      preferences.reduceMotion != old.preferences.reduceMotion;
}

/// Runs [query] now and again whenever the kit reports changes.
class KitQuery<T> extends StatefulWidget {
  /// Creates a query widget.
  const KitQuery({super.key, required this.query, required this.builder});

  /// Asynchronous read.
  final Future<T> Function(PlayfulLearningKit kit, String profileId) query;

  /// Builds from the latest data.
  final Widget Function(BuildContext context, T data) builder;

  @override
  State<KitQuery<T>> createState() => _KitQueryState<T>();
}

class _KitQueryState<T> extends State<KitQuery<T>> {
  T? _data;
  Object? _error;
  var _loaded = false;
  var _generation = 0;
  PlayfulScope? _scope;
  Object? _sub;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final scope = PlayfulScope.of(context);
    if (!identical(scope.kit, _scope?.kit) ||
        scope.profileId != _scope?.profileId) {
      (_sub as dynamic)?.cancel();
      _scope = scope;
      _sub = scope.kit.changes.listen((_) => _reload());
      _reload();
    }
  }

  Future<void> _reload() async {
    final scope = _scope!;
    final gen = ++_generation;
    try {
      final data = await widget.query(scope.kit, scope.profileId);
      if (!mounted || gen != _generation) return;
      setState(() {
        _data = data;
        _error = null;
        _loaded = true;
      });
    } catch (e) {
      if (!mounted || gen != _generation) return;
      setState(() {
        _error = e;
        _loaded = true;
      });
    }
  }

  @override
  void dispose() {
    (_sub as dynamic)?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return Center(child: Text('Something went wrong: $_error'));
    }
    if (!_loaded) return const Center(child: CircularProgressIndicator());
    return widget.builder(context, _data as T);
  }
}
