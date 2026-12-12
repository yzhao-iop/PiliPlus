/// Global timing controls for the package's morph animations.
///
/// Every `GlassMenu`, `GlassPopover`, `GlassConfirmationDialog` and
/// `GlassModalSheet` reads [durationScale] when it starts an open or close, so
/// an app can expose one speed setting for all of them without rebuilding any
/// widget. This file is a PiliPlus addition to the vendored package; the
/// upstream package has no equivalent knob.
abstract final class GlassMotion {
  /// Multiplier applied to every morph's duration.
  ///
  /// `1.0` keeps the calibrated iOS 27 springs (the open settles in ~420 ms at
  /// `MorphSpeed.normal`). Values above 1 stretch the animation and values
  /// below 1 shorten it. `0` collapses the morph into a single frame, so the
  /// platter simply appears or disappears with no animation.
  static double durationScale = 1.0;
}
