# 3D performance assessment (Phase 09)

Measured with the self-running benchmark in `examples/viewer_3d_demo/lib/bench.dart`:

```powershell
cd examples/viewer_3d_demo
flutter build windows --release --dart-define=PLK_BENCH=true   # then run the .exe; it exits by itself
flutter build apk --release --target-platform android-x64 --dart-define=PLK_BENCH=true
```

It records Flutter `FrameTiming` for 10 s while the 108-triangle demo model rotates and plays its `wave` clip, the load time, a 5 s 2D baseline, and process RSS over 20 mount/unmount cycles. Raw output is in `docs/evidence/`.

## Results

| | Windows 11, release | Android 14 emulator, release |
|--|--------------------|------------------------------|
| GPU | NVIDIA GeForce RTX 5060 via ANGLE / Direct3D 11 | Software (swiftshader) on the host CPU |
| Model load to first frame | 310 ms | 320 ms |
| 3D frames per second (Flutter frame timings) | 54.7 to 56.6 | 24.2 |
| 3D frame total time p50 / p90 / p99 / max | 10.7 / 17.0 / 18.8 to 21.3 / 25.9 ms | 55 / 70 / 94 / 359 ms |
| 3D frames over 16.7 ms | 11.5 % | 100 % |
| Viewer's own counter | 59 fps, 16.9 ms average | n/a |
| RSS: start, with one 3D view | 95 MB, 137 MB | 169 MB, 194 MB |
| RSS over 20 mount/unmount cycles | 136 to 144 MB | 195 to 206 MB |
| Live viewers after the cycles | 0 of 21 created | 0 of 21 created |

The 2D baseline frame rate (27 and 36 fps) reflects the benchmark's frame-request loop on static content, not a rendering limit. Windows 2D raster time was 0.7 ms (p50).

## What this does and does not show

- On a desktop GPU the viewer runs near the display rate, with about one frame in nine over budget.
- The Android figures come from an emulator rendering in software. They are **not** representative of phones and must not be quoted as device performance. They do show what happens without a usable GPU: the 3D view drops to about 24 fps with constant jank.
- Viewer objects are released: the live count returns to 0. RSS rises by about 8 MB (Windows) and 11 MB (Android) over 20 cycles and flattens in the second half. That is not proof of a leak, nor proof of none. A longer soak test on real devices is still needed.
- No measurement was made on a physical Android device. None was available.

## Defects found and fixed while measuring

- A failed or oversize model kept its GL context and ticker running behind the 2D fallback. A viewer removed during loading could start a ticker after disposal. Cause: `three_js_angle_renderer` 0.0.2 starts its ticker after `setup` without checking for disposal, and disposes the scene unconditionally. `ModelViewer3D` now creates the scene first, releases the GPU view as soon as it falls back, and stops a late ticker in `onSetupComplete`. `integration_test/fallback_test.dart` covers this on Windows and Android. With the previous code, 3 of its 5 tests fail.

## Recommendation

Keep 3D optional and off by default for devices without a capable GPU. Apps should offer a "simple graphics" setting (`Renderer3D(enabled: false)`), and consider enabling 3D only after a short frame-time check on the device. 2D is fully functional on its own: the fallback tests pass on both platforms, and the Learning and Math demos use no 3D at all.
