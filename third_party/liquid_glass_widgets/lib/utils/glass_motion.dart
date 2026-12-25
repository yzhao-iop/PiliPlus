import 'package:flutter/physics.dart';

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
  /// `1.0` keeps the calibrated springs: `MorphSpeed.normal`/`slow` retain the
  /// upstream iOS 27 tuning, while [MorphSpeed.fast] uses PiliPlus's shared
  /// popup entrance (400 ms) and retraction (360 ms). Values above 1 stretch
  /// the animation and values below 1 shorten it. `0` collapses the morph
  /// into a single frame, so the platter simply appears or disappears with no
  /// animation.
  static double durationScale = 1.0;

  /// The base duration of the upstream interactive context-menu morph, before
  /// [durationScale] is applied. PiliPlus's non-interactive app menus use
  /// [popupOpenDuration] instead, so their route window matches the shared
  /// spring; the interactive drag-open profile keeps this upstream 380 ms
  /// choreography.
  static const Duration morphDuration = Duration(milliseconds: 380);

  /// The base duration of a closing anchored menu — the package's 480 ms close
  /// spring window at `MorphSpeed.fast` (480 / 1.35).
  static const Duration menuCloseDuration = Duration(milliseconds: 356);

  /// The base duration of a bottom-rise surface — a modal sheet or a publish
  /// page — before [durationScale] is applied. Large windows take slightly
  /// longer than small popovers so their weight reads differently.
  static const Duration bottomRiseDuration = Duration(milliseconds: 360);

  /// The base duration of a glass dialog — a platter that grows out of the
  /// touch that opened it — before [durationScale] is applied.
  static const Duration dialogRiseDuration = Duration(milliseconds: 360);

  /// The single popup entrance spring mirrored by PiliPlus's
  /// `Springs.popupOpen` (400 ms, 24 % underdamped). The vendored controller
  /// uses this physical description for [MorphSpeed.fast] instead of a
  /// per-size stretched spring, so popovers, menus and morphing dialogs draw
  /// exactly the same normalized progress at the same elapsed time as routed
  /// dialogs and sheets. Other package speed profiles retain their upstream
  /// calibrations for consumers that explicitly select them.
  static const SpringDescription popupOpenSpring = SpringDescription(
    mass: 1.0,
    stiffness: 516.329239464006,
    damping: 34.538776394910684,
  );

  /// The single popup retraction spring mirrored by `Springs.popupClose`
  /// (360 ms, 12 % underdamped). It is shared by all popup families.
  static const SpringDescription popupCloseSpring = SpringDescription(
    mass: 1.0,
    stiffness: 475.44856506097875,
    damping: 38.37641821656742,
  );

  /// Unscaled nominal duration of the shared popup entrance. Route-based
  /// motion multiplies it by [durationScale]; the physical controller
  /// stretches the mirrored spring by the same factor.
  static const Duration popupOpenDuration = Duration(milliseconds: 400);

  /// Unscaled nominal duration of the shared popup retraction. Route-based
  /// motion multiplies it by [durationScale]; the physical controller
  /// stretches the mirrored spring by the same factor.
  static const Duration popupCloseDuration = Duration(milliseconds: 360);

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
