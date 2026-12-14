/// Glass surface statistics
///
/// Live count and total area of the standard-quality glass surfaces that are
/// currently compositing — i.e. every [LightweightLiquidGlass] whose
/// `alwaysNeedsCompositing` is true and which therefore pushes a
/// `BackdropFilterLayer` on its next paint.
///
/// Read by the host app's on-device performance probe (step 0 of
/// `docs/glass-performance-plan.md`) to show "how many glass surfaces are
/// alive and how much area they cover" next to frame timings.
///
/// ## Zero production overhead
///
/// Every mutator returns immediately in release builds, so shipped apps pay
/// nothing beyond one `kReleaseMode` check per layout or compositing change.
library;

import 'package:flutter/foundation.dart' show kReleaseMode;

/// Process-wide registry of compositing glass surfaces.
class GlassSurfaceStats {
  GlassSurfaceStats._();

  static int _count = 0;
  static double _area = 0.0;

  /// Number of mounted glass surfaces that push a backdrop layer.
  static int get count => _count;

  /// Total area of those surfaces, in logical pixels squared.
  static double get area => _area;

  /// Records one surface becoming active. Internal — called by the render
  /// object, not by apps.
  static void register(double area) {
    if (kReleaseMode) return;
    _count++;
    _area += area;
  }

  /// Records one surface going away. Internal — called by the render object.
  static void unregister(double area) {
    if (kReleaseMode) return;
    if (_count > 0) _count--;
    _area -= area;
    if (_area < 0.0) _area = 0.0;
  }

  /// Moves one surface's recorded area after a layout or size change.
  static void updateArea(double oldArea, double newArea) {
    if (kReleaseMode) return;
    _area += newArea - oldArea;
    if (_area < 0.0) _area = 0.0;
  }

  /// Clears the registry. Only meaningful between tests or after a hot
  /// restart; a live tree re-registers on its next layout.
  static void reset() {
    if (kReleaseMode) return;
    _count = 0;
    _area = 0.0;
  }
}
