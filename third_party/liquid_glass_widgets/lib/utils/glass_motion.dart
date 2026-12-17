/// Global timing controls for the package's morph animations.
///
/// Every `GlassMenu`, `GlassPopover`, `GlassConfirmationDialog` and
/// `GlassModalSheet` reads [durationScale] when it starts an open or close, so
/// an app can expose one speed setting for all of them without rebuilding any
/// widget. This file is a PiliPlus addition to the vendored package; the
/// upstream package has no equivalent knob. PiliPlus sets it once in `main`
/// through `MotionClock.packageScaleFor(Pref.glassMotionScale)`, so the app's
/// route-based motion and these morphs share one normalized clock.
abstract final class GlassMotion {
  /// Multiplier applied to every morph's duration.
  ///
  /// `1.0` keeps the calibrated iOS 27 springs (the open settles in ~420 ms at
  /// `MorphSpeed.normal`, ~319 ms at [MorphSpeed.fast]). Values above 1
  /// stretch the animation and values below 1 shorten it. `0` collapses the
  /// morph into a single frame, so the platter simply appears or disappears
  /// with no animation.
  static double durationScale = 1.0;

  /// The base duration of one glass overlay morph — a context menu, a sheet,
  /// a dialog or a publish page — before [durationScale] is applied.
  ///
  /// 333 ms is the package's 450 ms anchored spring window at
  /// `MorphSpeed.fast` (450 / 1.35). The app runs every popover and menu at
  /// that speed, and their spring settles in ~319 ms, so a route-based surface
  /// that opens in 333 ms reads as the same motion instead of the ~575 ms
  /// native-parity menu route it used to play.
  static const Duration morphDuration = Duration(milliseconds: 333);

  /// The base duration of a closing anchored menu — the package's 480 ms close
  /// spring window at `MorphSpeed.fast` (480 / 1.35).
  static const Duration menuCloseDuration = Duration(milliseconds: 356);

  /// The base duration of a bottom-rise surface — a modal sheet or a publish
  /// page — before [durationScale] is applied.
  static const Duration bottomRiseDuration = morphDuration;

  /// The base duration of a glass dialog — a platter that grows out of the
  /// touch that opened it — before [durationScale] is applied.
  static const Duration dialogRiseDuration = morphDuration;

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
