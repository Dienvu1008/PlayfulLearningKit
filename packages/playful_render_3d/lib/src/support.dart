import 'dart:io' show Platform;

/// Whether the 3D viewer is expected to work here.
///
/// Support is declared per platform only for platforms that were actually
/// exercised: Windows (integration test with a real window) and Android (build
/// verified, not yet run on a device). Everything else reports unsupported so
/// apps fall back to 2D instead of showing a blank view.
class Viewer3DSupport {
  const Viewer3DSupport._(this.supported, this.reason);

  /// True when a viewer may be created.
  final bool supported;

  /// Human readable explanation.
  final String reason;

  /// Result for the current platform.
  static Viewer3DSupport check() {
    if (Platform.isWindows) {
      return const Viewer3DSupport._(
        true,
        'Windows (Direct3D 11 through ANGLE)',
      );
    }
    if (Platform.isAndroid) {
      return const Viewer3DSupport._(true, 'Android (OpenGL ES through ANGLE)');
    }
    return Viewer3DSupport._(
      false,
      '3D viewing is not enabled on ${Platform.operatingSystem}',
    );
  }
}
