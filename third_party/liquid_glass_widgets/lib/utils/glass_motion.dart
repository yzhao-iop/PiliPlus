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

  /// The base duration of a bottom-rise surface — a modal sheet or a publish
  /// page — before [durationScale] is applied.
  ///
  /// Matches the package's own modal-sheet route at `MorphSpeed.normal`, so a
  /// sheet, a composer and the popovers they sit beside all read as one app.
  static const Duration bottomRiseDuration = Duration(milliseconds: 380);

  /// The base duration of a glass dialog — a platter that grows out of the
  /// touch that opened it — before [durationScale] is applied.
  ///
  /// Matches the package's own confirmation-dialog route at
  /// `MorphSpeed.normal`, so an alert and a menu read as one app.
  static const Duration dialogRiseDuration = Duration(milliseconds: 360);

  /// [base] stretched by [durationScale], for motion that lives on a Flutter
  /// route rather than on a morph controller.
  ///
  /// The clamp matches the morph controllers: `0` collapses the transition to
  /// a single frame, exactly as it does for the popovers.
  static Duration scaleDuration(Duration base) {
    final scale = durationScale.clamp(0.0, 4.0);
    if (scale == 0.0) return Duration.zero;
    if (scale == 1.0) return base;
    return base * scale;
  }
}
