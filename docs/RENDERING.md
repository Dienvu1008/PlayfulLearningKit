# Rendering

## Layers

- `playful_flutter`: `ItemRenderer` interface, `RendererRegistry`, `Renderer2D` (SVG, PNG, WebP). Always available.
- `playful_render_3d` (optional package): `Renderer3D`, `ModelViewer3D`, `ViewerController`, `ViewerTracker`, `Viewer3DSupport`. Built on `three_js` (ADR 0007).

Domain code never imports a renderer. Items simply list assets; a renderer claims an item if it can show one of its assets.

```dart
RendererRegistry([Renderer3D(), const Renderer2D()])
```

`Renderer3D` declines, and 2D is used, when the platform is not enabled, when the app switches it off (`enabled: false`, for a "simple graphics" setting), when the item has no GLB, or after a model failed to load during the session.

## Safe fallback

`ModelViewer3D` never leaves a blank area. If the file is oversized (default 5 MB), unreadable, has no geometry, or the GPU view fails to start, it calls `fallback` and shows that instead. The demo app proves this with a deliberately broken model.

## Platform status

| Platform | Status |
|----------|--------|
| Windows | Platform verified: native integration test, real window, captured screenshot has a shaded model (`examples/viewer_3d_demo/integration_test`). |
| Android | Debug APK builds. Not run on a device or emulator, so rendering is **not verified**. |
| Others | Disabled by `Viewer3DSupport`; 2D is used. |

## Measured performance (Windows, debug build, integration test)

The demo model has 108 triangles, 4 materials, 2 clips. In a debug build on the development PC the render loop ran at about 12 fps (80 ms per frame, 94 ms worst). That is slow for such a small model and is dominated by debug mode and the ANGLE texture path. A release build measurement and a measurement on a real Android device are still to do, so no performance claim beyond "it runs" is made.

## Budgets (enforced by `playful_content validate`)

| Item | Default limit | Manifest key |
|------|---------------|--------------|
| GLB file size | 5 MB | `budgets.glb_bytes` |
| Triangles in the default scene | 20 000 | `budgets.glb_triangles` |
| Texture side inside a model | 1024 px | `budgets.glb_texture_pixels` |
| Raster image side | 2048 px | `budgets.max_raster_pixels` |

`playful_content inspect model.glb` prints meshes, nodes, materials, triangles, vertices, texture sizes, clip lengths and the world-space size, and reports broken references (missing textures, buffer views past the buffer, animations targeting missing nodes, node cycles, missing external files).

## Lifecycle

Each viewer disposes its animation mixer, orbit controls, geometries, materials and GPU context in `dispose`. `ViewerTracker.live` counts viewers alive, and the integration test asserts it returns to its starting value. Viewers load lazily when built and are not cached across screens. A shared model cache and level of detail are not implemented.

## Not implemented

Texture streaming, LOD switching, a shared GPU cache, 3D characters wearing items (customization stays 2D), per-device capability probing beyond the platform check.
