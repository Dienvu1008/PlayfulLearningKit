import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:path_provider/path_provider.dart';
import 'package:playful_flutter/playful_flutter.dart';
import 'package:playful_render_3d/playful_render_3d.dart';

/// Self-running benchmark for release builds (`--dart-define=PLK_BENCH=true`).
/// Writes `plk_bench.json` to the app support directory, then exits.
class BenchApp extends StatefulWidget {
  /// Creates the benchmark app.
  const BenchApp({super.key});

  @override
  State<BenchApp> createState() => _BenchAppState();
}

class _Frames {
  final build = <double>[];
  final raster = <double>[];
  final total = <double>[];
  void add(List<FrameTiming> ts) {
    for (final t in ts) {
      build.add(t.buildDuration.inMicroseconds / 1000);
      raster.add(t.rasterDuration.inMicroseconds / 1000);
      total.add(t.totalSpan.inMicroseconds / 1000);
    }
  }

  static double _pct(List<double> v, double p) {
    if (v.isEmpty) return 0;
    final s = [...v]..sort();
    return s[((s.length - 1) * p).round()];
  }

  Map<String, Object?> summary(double seconds) => {
    'frames': total.length,
    'fps': double.parse((total.length / seconds).toStringAsFixed(1)),
    'build_ms_p50': _pct(build, .5),
    'raster_ms_p50': _pct(raster, .5),
    'raster_ms_p90': _pct(raster, .9),
    'raster_ms_p99': _pct(raster, .99),
    'total_ms_p50': _pct(total, .5),
    'total_ms_p90': _pct(total, .9),
    'total_ms_p99': _pct(total, .99),
    'total_ms_max': total.isEmpty ? 0 : total.reduce((a, b) => a > b ? a : b),
    'over_16ms_pct': total.isEmpty
        ? 0
        : double.parse(
            (100 * total.where((t) => t > 16.7).length / total.length)
                .toStringAsFixed(1),
          ),
  };
}

class _BenchAppState extends State<BenchApp> {
  ContentPack? _pack;
  Widget _stage = const SizedBox();
  final _log = <String, Object?>{};

  int _rssMb() => (ProcessInfo.currentRss / (1024 * 1024)).round();

  @override
  void initState() {
    super.initState();
    unawaited(_run());
  }

  Future<_Frames> _measure(Duration d) async {
    final f = _Frames();
    void cb(List<FrameTiming> t) => f.add(t);
    SchedulerBinding.instance.addTimingsCallback(cb);
    final end = DateTime.now().add(d);
    // Keep frames coming even for static content.
    while (DateTime.now().isBefore(end)) {
      SchedulerBinding.instance.scheduleFrame();
      await Future<void>.delayed(const Duration(milliseconds: 8));
    }
    SchedulerBinding.instance.removeTimingsCallback(cb);
    return f;
  }

  Future<void> _show(Widget w) async {
    setState(() => _stage = w);
    await Future<void>.delayed(const Duration(milliseconds: 300));
  }

  File? _file;

  Future<void> _save(Map<String, Object?> out, String step) async {
    out['last_step'] = step;
    if (_file == null) {
      final dir = await getApplicationSupportDirectory();
      await dir.create(recursive: true);
      _file = File('${dir.path}${Platform.pathSeparator}plk_bench.json');
      // ignore: avoid_print
      print('PLK_BENCH_FILE ${_file!.path}');
    }
    _file!.writeAsStringSync(const JsonEncoder.withIndent('  ').convert(out));
  }

  Future<void> _run() async {
    final out = <String, Object?>{
      'platform':
          '${Platform.operatingSystem} ${Platform.operatingSystemVersion}',
      'mode': const bool.fromEnvironment('dart.vm.product')
          ? 'release'
          : 'debug/profile',
      'support': Viewer3DSupport.check().reason,
    };
    try {
      final pack = await ContentPack.fromBundle('playful_demo_pack');
      _pack = pack;
      final model = pack.catalog.asset('asset_model_bolt')!;
      final base = pack.catalog.asset('asset_char_bolt')!;
      out['rss_mb_start'] = _rssMb();
      await _save(out, 'pack loaded');

      // 2D baseline.
      await _show(
        Center(
          child: Builder(
            builder: (c) =>
                pack.resolver.image(c, base, width: 300, height: 300),
          ),
        ),
      );
      out['2d'] = (await _measure(const Duration(seconds: 5))).summary(5);
      await _save(out, '2d measured');

      // 3D: load time, then 10 s of frames with an animation playing.
      final controller = ViewerController();
      final sw = Stopwatch()..start();
      await _show(
        ModelViewer3D(
          key: const ValueKey('bench'),
          controller: controller,
          autoRotate: true,
          autoPlay: 'wave',
          loadBytes: () => pack.resolver.loadBytes(model),
          fallback: (_, e) => Text('fallback: $e'),
        ),
      );
      while (controller.phase == ViewerPhase.loading &&
          sw.elapsed < const Duration(seconds: 30)) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      out['3d_phase'] = controller.phase.name;
      out['3d_error'] = controller.error?.toString();
      out['3d_load_ms'] = sw.elapsedMilliseconds;
      await _save(out, '3d loaded');
      if (controller.phase == ViewerPhase.ready) {
        out['3d'] = (await _measure(const Duration(seconds: 10))).summary(10);
        out['3d_viewer_stats'] = controller.stats.toString();
      }
      out['rss_mb_with_3d'] = _rssMb();
      await _show(const SizedBox());
      controller.dispose();

      // Resource release: mount and unmount 20 times.
      final rss = <int>[];
      for (var i = 0; i < 20; i++) {
        final c = ViewerController();
        await _show(
          ModelViewer3D(
            key: ValueKey('cycle$i'),
            controller: c,
            loadBytes: () => pack.resolver.loadBytes(model),
            fallback: (_, e) => const SizedBox(),
          ),
        );
        final t = Stopwatch()..start();
        while (c.phase == ViewerPhase.loading &&
            t.elapsed < const Duration(seconds: 30)) {
          await Future<void>.delayed(const Duration(milliseconds: 20));
        }
        await Future<void>.delayed(const Duration(milliseconds: 500));
        await _show(const SizedBox());
        c.dispose();
        await Future<void>.delayed(const Duration(milliseconds: 500));
        rss.add(_rssMb());
        out['cycle_rss_mb'] = rss;
        await _save(out, 'cycle $i');
      }
      out['cycle_rss_mb'] = rss;
      out['viewers_created'] = ViewerTracker.created;
      out['viewers_live_after'] = ViewerTracker.live;
    } catch (e, s) {
      out['error'] = '$e\n$s';
      // ignore: avoid_print
      print('PLK_BENCH_ERROR $e');
    }
    _log.addAll(out);
    await _save(out, 'done');
    // ignore: avoid_print
    print('PLK_BENCH ${jsonEncode(_log)}');
    await Future<void>.delayed(const Duration(milliseconds: 300));
    exit(0);
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    home: Scaffold(body: _pack == null ? const SizedBox() : _stage),
  );
}
