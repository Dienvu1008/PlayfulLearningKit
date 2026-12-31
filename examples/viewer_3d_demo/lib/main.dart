import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:playful_flutter/playful_flutter.dart';
import 'package:playful_render_3d/playful_render_3d.dart';

import 'bench.dart';

/// --dart-define=PLK_BENCH=true runs the release benchmark (lib/bench.dart).
void main() => runApp(
  const bool.fromEnvironment('PLK_BENCH')
      ? const BenchApp()
      : const ViewerDemoApp(),
);

/// Demonstrates [ModelViewer3D], [Renderer3D] and the 2D fallback.
class ViewerDemoApp extends StatelessWidget {
  /// Creates the app. [controller] lets tests observe the viewer.
  const ViewerDemoApp({super.key, this.controller, this.startSimple = false});

  /// Start in simple (2D) mode. Used by tests that cannot create a GPU view.
  final bool startSimple;

  /// Optional controller used by the main viewer.
  final ViewerController? controller;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: '3D Viewer Demo',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF6C4DF0)),
      useMaterial3: true,
    ),
    home: ViewerPage(controller: controller, startSimple: startSimple),
  );
}

/// Single page with the viewer and its controls.
class ViewerPage extends StatefulWidget {
  /// Creates the page.
  const ViewerPage({super.key, this.controller, this.startSimple = false});

  /// Start in simple (2D) mode.
  final bool startSimple;

  /// Optional controller.
  final ViewerController? controller;

  @override
  State<ViewerPage> createState() => _ViewerPageState();
}

class _ViewerPageState extends State<ViewerPage> {
  late final Future<ContentPack> _pack = ContentPack.fromBundle(
    'playful_demo_pack',
  );
  late final ViewerController _controller =
      widget.controller ?? ViewerController();
  late var _simple = widget.startSimple;
  var _spin = true;
  var _broken = false;
  var _key = 0;

  @override
  void dispose() {
    if (widget.controller == null) _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final support = Viewer3DSupport.check();
    return Scaffold(
      appBar: AppBar(title: const Text('3D Viewer Demo')),
      body: FutureBuilder<ContentPack>(
        future: _pack,
        builder: (context, snap) {
          if (snap.hasError) return Center(child: Text('${snap.error}'));
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final pack = snap.data!;
          final item = pack.catalog.item('character_bolt')!;
          final model = pack.catalog.asset('asset_model_bolt')!;
          final base = pack.catalog.asset('asset_char_bolt')!;

          Widget twoD(BuildContext c, [Object? why]) => Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              SizedBox(
                width: 220,
                height: 220,
                child: pack.resolver.image(c, base, semanticLabel: item.name),
              ),
              if (why != null)
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: Text(
                    'Showing the picture instead. ($why)',
                    key: const ValueKey('fallback-reason'),
                    textAlign: TextAlign.center,
                  ),
                ),
            ],
          );

          final Widget view = _simple || !support.supported
              ? twoD(context, support.supported ? null : support.reason)
              : ModelViewer3D(
                  key: ValueKey('v$_key$_broken'),
                  controller: _broken ? null : _controller,
                  autoRotate: _spin,
                  loadBytes: _broken
                      ? () async => Uint8List.fromList(List.filled(64, 7))
                      : () => pack.resolver.loadBytes(model),
                  fallback: (c, e) =>
                      twoD(c, 'the 3D model could not be shown'),
                );

          return Column(
            children: [
              Expanded(child: Center(child: view)),
              ListenableBuilder(
                listenable: _controller,
                builder: (context, _) => Padding(
                  padding: const EdgeInsets.all(12),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      for (final c in _controller.clips)
                        FilledButton.tonal(
                          onPressed: () => _controller.play(c),
                          child: Text(c),
                        ),
                      OutlinedButton(
                        onPressed: () => _controller.play(null),
                        child: const Text('Stop'),
                      ),
                      FilterChip(
                        label: const Text('Spin'),
                        selected: _spin,
                        onSelected: (v) => setState(() {
                          _spin = v;
                          _key++;
                        }),
                      ),
                      FilterChip(
                        label: const Text('Simple graphics'),
                        selected: _simple,
                        onSelected: (v) => setState(() => _simple = v),
                      ),
                      TextButton(
                        onPressed: () => setState(() {
                          _broken = !_broken;
                          _key++;
                        }),
                        child: Text(
                          _broken ? 'Use real model' : 'Try a broken model',
                        ),
                      ),
                      Text(
                        key: const ValueKey('stats'),
                        '${_controller.phase.name} | ${_controller.stats}',
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
