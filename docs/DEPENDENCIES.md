# Third-party dependencies

Resolved versions on 2026-12-31 (`pubspec.lock`). Licenses were read from each package's LICENSE file in the pub cache.

| Package | Version | License | Used by | Why |
|---------|---------|---------|---------|-----|
| crypto | 3.0.8 | BSD-3-Clause | playful_core, content tool | SHA-256 payload hashes and asset hashes |
| sqlite3 | 3.9.5 | MIT (bundles SQLite, public domain) | playful_storage_sqlite | Local database, native library through build hooks |
| flutter_svg | 2.6.0 | MIT | playful_flutter | SVG stickers and art |
| path | 1.9.1 | BSD-3-Clause | playful_flutter, content tool | Safe path joining |
| path_provider | 2.1.7 | BSD-3-Clause | playful_flutter | App support directory for the database |
| xml | 6.6.1 | MIT | content tool (dev tooling only) | SVG safety checks |
| three_js | 0.3.1 (+ three_js_* sub-packages) | MIT | playful_render_3d (optional) | GLB loading and rendering |
| flutter_angle | 0.4.6 | MIT | via three_js | ANGLE GL context (Direct3D 11 on Windows) |
| test, lints, flutter_test, integration_test | dev only | BSD-3-Clause | tests | |

No dependency is GPL, AGPL or otherwise copyleft. Apps that do not need 3D leave out `playful_render_3d`, which removes three_js and ANGLE from their build.

Build requirements outside pub: Android SDK CMake 3.31.4 for `flutter_angle`. The CI workflow installs it.
