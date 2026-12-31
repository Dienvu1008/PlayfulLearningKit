import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:three_js/three_js.dart' as three;

/// Frame timing measured over the last second.
class ViewerStats {
  /// Creates stats.
  const ViewerStats({
    this.fps = 0,
    this.avgFrameMs = 0,
    this.worstFrameMs = 0,
    this.frames = 0,
  });

  /// Frames per second.
  final double fps;

  /// Mean frame time in milliseconds.
  final double avgFrameMs;

  /// Slowest frame in the window, in milliseconds.
  final double worstFrameMs;

  /// Total frames drawn since the viewer started.
  final int frames;

  @override
  String toString() =>
      '${fps.toStringAsFixed(0)} fps, ${avgFrameMs.toStringAsFixed(1)} ms avg, '
      '${worstFrameMs.toStringAsFixed(1)} ms worst';
}

/// Lifecycle of a viewer.
enum ViewerPhase {
  /// Creating the GPU context and parsing the model.
  loading,

  /// Showing the model.
  ready,

  /// Could not show the model. See [ViewerController.error].
  failed,
}

/// Counts live viewers so tests and apps can verify that resources are
/// released.
abstract final class ViewerTracker {
  static int _created = 0;
  static int _disposed = 0;

  /// Viewers created so far.
  static int get created => _created;

  /// Viewers disposed so far.
  static int get disposed => _disposed;

  /// Viewers currently alive.
  static int get live => _created - _disposed;
}

/// Talks to a [ModelViewer3D]: state, clips, stats.
class ViewerController extends ChangeNotifier {
  ViewerPhase _phase = ViewerPhase.loading;
  Object? _error;
  List<String> _clips = const [];
  String? _playing;
  ViewerStats _stats = const ViewerStats();
  void Function(String?)? _play;

  /// Current phase.
  ViewerPhase get phase => _phase;

  /// Failure reason when [phase] is [ViewerPhase.failed].
  Object? get error => _error;

  /// Names of the animation clips in the model.
  List<String> get clips => _clips;

  /// Clip currently playing, if any.
  String? get playing => _playing;

  /// Latest frame statistics.
  ViewerStats get stats => _stats;

  /// Plays the clip [name] in a loop, or stops all clips when null.
  void play(String? name) => _play?.call(name);

  void _ready(List<String> clips, void Function(String?) play) {
    _phase = ViewerPhase.ready;
    _clips = clips;
    _play = play;
    notifyListeners();
  }

  void _fail(Object e) {
    _phase = ViewerPhase.failed;
    _error = e;
    notifyListeners();
  }

  void _setPlaying(String? n) {
    _playing = n;
    notifyListeners();
  }

  void _setStats(ViewerStats s) {
    _stats = s;
    notifyListeners();
  }
}

/// Interactive viewer for a GLB model: orbit with mouse or touch, zoom,
/// animation clips, frame statistics. If anything goes wrong the [fallback]
/// is shown instead, so the screen is never blank.
class ModelViewer3D extends StatefulWidget {
  /// Creates a viewer.
  const ModelViewer3D({
    super.key,
    required this.loadBytes,
    required this.fallback,
    this.controller,
    this.autoRotate = false,
    this.autoPlay,
    this.maxBytes = 5 * 1024 * 1024,
    this.backgroundColor = 0xFFEEF2FF,
  });

  /// Supplies the GLB bytes.
  final Future<Uint8List> Function() loadBytes;

  /// Shown while loading fails or the model is rejected.
  final Widget Function(BuildContext context, Object error) fallback;

  /// Optional controller.
  final ViewerController? controller;

  /// Spin the camera slowly around the model.
  final bool autoRotate;

  /// Clip to start with once loaded.
  final String? autoPlay;

  /// Models larger than this are refused before parsing.
  final int maxBytes;

  /// Background color as 0xAARRGGBB.
  final int backgroundColor;

  @override
  State<ModelViewer3D> createState() => _ModelViewer3DState();
}

class _ModelViewer3DState extends State<ModelViewer3D> {
  late final three.ThreeJS _three;
  late final ViewerController _controller;
  late final bool _ownsController;
  three.OrbitControls? _orbit;
  three.AnimationMixer? _mixer;
  three.Object3D? _root;
  List<three.AnimationClip> _clips = const [];
  three.AnimationAction? _action;
  Object? _error;
  var _disposed = false;

  // Frame statistics.
  var _frames = 0;
  var _windowFrames = 0;
  var _windowSeconds = 0.0;
  var _worst = 0.0;

  @override
  void initState() {
    super.initState();
    ViewerTracker._created++;
    _ownsController = widget.controller == null;
    _controller = widget.controller ?? ViewerController();
    _three = three.ThreeJS(
      settings: three.Settings(
        clearColor: widget.backgroundColor & 0xFFFFFF,
        antialias: true,
        enableShadowMap: false,
      ),
      // Called right after three_js starts its ticker. three_js 0.3 starts it
      // even when the viewer was disposed or setup failed meanwhile, so stop
      // it here.
      onSetupComplete: () {
        if (_disposed) {
          _three.ticker?.dispose();
          _three.ticker = null;
          return;
        }
        if (_error != null) {
          _releaseGpu();
          return;
        }
        if (mounted) setState(() {});
      },
      setup: _setup,
    );
  }

  Future<void> _setup() async {
    // Scene and camera first: three_js disposes them unconditionally, so they
    // must exist even if loading fails below.
    final t = _three;
    t.scene = three.Scene();
    t.camera = three.PerspectiveCamera(40, t.width / t.height, 0.05, 200);
    try {
      final bytes = await widget.loadBytes();
      if (bytes.length > widget.maxBytes) {
        throw StateError(
          'Model is ${bytes.length} bytes, the limit is ${widget.maxBytes}',
        );
      }
      if (_disposed) return;
      t.scene.add(three.AmbientLight(0xffffff, 0.35));
      final key = three.DirectionalLight(0xffffff, 0.9)
        ..position.setValues(3, 6, 5);
      t.scene.add(key);
      final fill = three.DirectionalLight(0xbcd0ff, 0.3)
        ..position.setValues(-4, 2, -3);
      t.scene.add(fill);

      final gltf = await three.GLTFLoader().fromBytes(bytes);
      if (gltf == null) throw StateError('The model could not be read');
      if (_disposed) return;
      final root = gltf.scene;
      _root = root;
      t.scene.add(root);

      final box = three.BoundingBox().setFromObject(root);
      final size = box.getSize(three.Vector3.zero());
      final center = box.getCenter(three.Vector3.zero());
      root.position.sub(center);
      final radius = size.length / 2;
      if (!radius.isFinite || radius <= 0) {
        throw StateError('The model has no visible geometry');
      }
      t.camera.position.setValues(0, radius * 0.35, radius * 2.8);
      t.camera.lookAt(three.Vector3.zero());

      final orbit = three.OrbitControls(t.camera, t.globalKey)
        ..enableDamping = true
        ..autoRotate = widget.autoRotate
        ..autoRotateSpeed = 2.0
        ..minDistance = radius * 0.8
        ..maxDistance = radius * 8;
      _orbit = orbit;

      _clips = gltf.animations ?? const [];
      if (_clips.isNotEmpty) _mixer = three.AnimationMixer(root);

      t.addAnimationEvent((dt) {
        orbit.update();
        _mixer?.update(dt);
        _trackFrame(dt);
      });

      _controller._ready([for (final c in _clips) c.name], _play);
      final start = widget.autoPlay;
      if (start != null) _play(start);
    } catch (e) {
      _error = e;
      _controller._fail(e);
      if (mounted && !_disposed) setState(() {});
    }
  }

  void _play(String? name) {
    final mixer = _mixer;
    if (mixer == null) return;
    _action?.stop();
    _action = null;
    if (name != null) {
      final clip = _clips.where((c) => c.name == name).firstOrNull;
      if (clip == null) return;
      _action = mixer.clipAction(clip)
        ?..reset()
        ..play();
    }
    _controller._setPlaying(name);
  }

  void _trackFrame(double dt) {
    final ms = dt * 1000;
    _frames++;
    _windowFrames++;
    _windowSeconds += dt;
    if (ms > _worst) _worst = ms;
    if (_windowSeconds >= 1.0) {
      _controller._setStats(
        ViewerStats(
          fps: _windowFrames / _windowSeconds,
          avgFrameMs: _windowSeconds * 1000 / _windowFrames,
          worstFrameMs: _worst,
          frames: _frames,
        ),
      );
      _windowFrames = 0;
      _windowSeconds = 0;
      _worst = 0;
    }
  }

  void _releaseModel() {
    _action?.stop();
    _mixer?.stopAllAction();
    _orbit?.dispose();
    final root = _root;
    if (root != null) {
      root.traverse((o) {
        try {
          final dyn = o as dynamic;
          dyn.geometry?.dispose();
          final m = dyn.material;
          if (m is List) {
            for (final x in m) {
              x?.dispose();
            }
          } else {
            m?.dispose();
          }
        } on Object {
          // Objects without geometry or material are skipped.
        }
      });
      root.removeFromParent();
    }
  }

  var _gpuReleased = false;

  /// Frees the model, the GL context and the ticker. Idempotent. Used on
  /// failure (so a fallback does not keep a GPU view alive) and on dispose.
  void _releaseGpu() {
    if (_gpuReleased) return;
    _gpuReleased = true;
    try {
      _releaseModel();
    } finally {
      _three.dispose();
      _three.ticker?.dispose();
      _three.ticker = null;
      three.loading.clear();
    }
  }

  /// Whether the GPU resources have been released (for tests).
  @visibleForTesting
  bool get gpuReleased => _gpuReleased;

  @override
  void dispose() {
    _disposed = true;
    try {
      _releaseGpu();
    } finally {
      ViewerTracker._disposed++;
      if (_ownsController) _controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final err = _error;
    if (err != null) return widget.fallback(context, err);
    return Semantics(
      label: '3D model. Drag to turn it around.',
      child: ClipRect(child: _three.build()),
    );
  }
}
