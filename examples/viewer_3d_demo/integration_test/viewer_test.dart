import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:playful_render_3d/playful_render_3d.dart';
import 'package:viewer_3d_demo/main.dart';

/// Runs the real GPU path: model loading, rendering, animation, fallback and
/// disposal. Requires a platform where [Viewer3DSupport] is supported.
void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  Future<void> pumpFor(WidgetTester t, Duration d) async {
    final end = DateTime.now().add(d);
    while (DateTime.now().isBefore(end)) {
      await t.pump(const Duration(milliseconds: 50));
      await Future<void>.delayed(const Duration(milliseconds: 16));
    }
  }

  Future<void> waitFor(
    WidgetTester t,
    bool Function() ok, {
    int seconds = 30,
  }) async {
    final end = DateTime.now().add(Duration(seconds: seconds));
    while (!ok() && DateTime.now().isBefore(end)) {
      await pumpFor(t, const Duration(milliseconds: 250));
    }
  }

  testWidgets('load, render, animate, fall back and dispose', (tester) async {
    expect(
      Viewer3DSupport.check().supported,
      isTrue,
      reason: Viewer3DSupport.check().reason,
    );
    final controller = ViewerController();
    final before = ViewerTracker.live;

    await tester.pumpWidget(ViewerDemoApp(controller: controller));
    await waitFor(tester, () => controller.phase != ViewerPhase.loading);
    expect(controller.phase, ViewerPhase.ready, reason: '${controller.error}');
    expect(controller.clips, ['wave', 'nod']);
    expect(ViewerTracker.live, before + 1);

    controller.play('wave');
    await pumpFor(tester, const Duration(seconds: 3));
    expect(controller.playing, 'wave');
    final stats = controller.stats;
    // ignore: avoid_print
    print('VIEWER_STATS $stats frames=${stats.frames}');
    expect(
      stats.frames,
      greaterThan(20),
      reason: 'the render loop should be running',
    );
    expect(stats.fps, greaterThan(5));

    // The window must actually show a model: sample the center for variety.
    final shot = await _capture(tester);
    expect(shot, isNotNull);
    final colors = await _distinctColors(shot!);
    // ignore: avoid_print
    print('VIEWER_DISTINCT_COLORS $colors');
    expect(
      colors,
      greaterThan(40),
      reason: 'a rendered model has shading; a blank view has almost no colors',
    );

    controller.play('nod');
    await pumpFor(tester, const Duration(milliseconds: 600));
    expect(controller.playing, 'nod');
    controller.play(null);
    expect(controller.playing, isNull);

    // A broken model must fall back to the 2D picture.
    await tester.tap(find.text('Try a broken model'));
    await pumpFor(tester, const Duration(seconds: 3));
    expect(find.byKey(const ValueKey('fallback-reason')), findsOneWidget);

    // Dispose everything.
    await tester.pumpWidget(const SizedBox());
    await pumpFor(tester, const Duration(milliseconds: 500));
    expect(
      ViewerTracker.live,
      before,
      reason: 'all viewers should be released',
    );
    binding.reportData = {'viewer_stats': stats.toString(), 'colors': colors};
  });
}

Future<ui.Image?> _capture(WidgetTester tester) async {
  // The 3D view is a platform texture, which a Flutter-level image capture does
  // not include on every platform, so capture the screen through the OS.
  return _screenshotWindows();
}

Future<ui.Image?> _screenshotWindows() async {
  if (!Platform.isWindows) return null;
  final dir = Directory.systemTemp.createTempSync('plk_shot_');
  final png = '${dir.path}\\shot.png';
  final ps1 = File('${dir.path}\\shot.ps1');
  ps1.writeAsStringSync('''
Add-Type -AssemblyName System.Windows.Forms,System.Drawing
Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public class WinRect {
  [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
  [StructLayout(LayoutKind.Sequential)] public struct RECT { public int Left, Top, Right, Bottom; }
}
"@
\$p = Get-Process viewer_3d_demo -ErrorAction SilentlyContinue | Where-Object { \$_.MainWindowHandle -ne 0 } | Select-Object -First 1
if (-not \$p) { exit 2 }
\$r = New-Object WinRect+RECT
[WinRect]::GetWindowRect(\$p.MainWindowHandle, [ref]\$r) | Out-Null
\$w = \$r.Right - \$r.Left; \$h = \$r.Bottom - \$r.Top
\$b = New-Object System.Drawing.Bitmap \$w, \$h
\$g = [System.Drawing.Graphics]::FromImage(\$b)
\$g.CopyFromScreen(\$r.Left, \$r.Top, 0, 0, \$b.Size)
\$b.Save('$png')
''');
  final r = await Process.run('powershell', [
    '-NoProfile',
    '-ExecutionPolicy',
    'Bypass',
    '-File',
    ps1.path,
  ]);
  if (r.exitCode != 0 || !File(png).existsSync()) {
    // ignore: avoid_print
    print('screenshot failed (${r.exitCode}): ${r.stderr}');
    return null;
  }
  final out = File('build/viewer_shot.png');
  out.parent.createSync(recursive: true);
  out.writeAsBytesSync(File(png).readAsBytesSync());
  final codec = await ui.instantiateImageCodec(File(png).readAsBytesSync());
  return (await codec.getNextFrame()).image;
}

Future<int> _distinctColors(ui.Image img) async {
  final data = (await img.toByteData())!;
  final seen = <int>{};
  final w = img.width, h = img.height;
  // Sample the central area where the model is drawn.
  for (var y = h ~/ 5; y < h * 3 ~/ 5; y += 3) {
    for (var x = w ~/ 4; x < w * 3 ~/ 4; x += 3) {
      final o = (y * w + x) * 4;
      seen.add(
        data.getUint8(o) << 16 |
            data.getUint8(o + 1) << 8 |
            data.getUint8(o + 2),
      );
    }
  }
  return seen.length;
}
