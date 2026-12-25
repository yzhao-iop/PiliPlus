import 'package:PiliPlus/common/widgets/glass_surface.dart' show GlassEffect;
import 'package:liquid_glass_widgets/utils/glass_motion.dart' show GlassMotion;

/// One duration scale for every opening motion in the app.
///
/// PiliPlus has a single user-facing speed setting, `Pref.glassMotionScale`
/// (the "动画速度" row in the liquid glass settings). Its shipped default,
/// `1.5`, is the reference tempo: the effective multiplier every motion is
/// calibrated against is `setting / [referenceScale]`, so the default maps to
/// `1.0`, `0` collapses every motion to a snap, and other values stretch or
/// shorten all of them together.
///
/// [packageScaleFor] is that mapping. `main` hands its result to
/// [GlassMotion.durationScale], which the package's morph controllers read,
/// and [durationScale] reads the same field for the primitives in
/// `lib/common/motion`. Both the package morphs (popovers, menus, context
/// menus, morphing dialogs) and the app's route-based motion (dialogs, sheets,
/// routed sheets, publish panels) therefore run on one clock. Transient
/// popups share the `Springs.popupOpen` (400 ms) and `Springs.popupClose`
/// (360 ms) profile at every size; page pushes keep their separate 300 ms
/// route spring. While the glass effect is off the setting is disabled in the
/// UI, so custom motion runs at `1.0` and the stock Material paths stay
/// untouched.
abstract final class MotionClock {
  /// The shipped value of `Pref.glassMotionScale` and the tempo the nominal
  /// spring durations and curves are calibrated at.
  static const double referenceScale = 1.5;

  /// The maximum multiplier accepted by the package's morph clock.
  static const double maxClockScale = 4.0;

  /// Pure scale mapping, kept separate so it can be tested without storage.
  static double scaleFor({
    required double glassClockScale,
    required bool glassActive,
  }) {
    if (!glassActive) return 1.0;
    if (glassClockScale <= 0) return 0.0;
    return (glassClockScale / referenceScale).clamp(
      0.0,
      maxClockScale / referenceScale,
    );
  }

  /// Effective duration multiplier handed to the package's morph clock
  /// (`GlassMotion.durationScale`) for the user's `Pref.glassMotionScale`.
  ///
  /// Using the same mapping as [scaleFor] keeps package morphs and route
  /// motion at the same physical duration; assigning the raw setting instead
  /// stretched popovers and menus 1.5x longer than dialogs and sheets.
  static double packageScaleFor(double glassMotionScale) => scaleFor(
    glassClockScale: glassMotionScale,
    glassActive: true,
  );

  /// Current multiplier for the app's motion primitives.
  ///
  /// `GlassMotion.durationScale` already holds the effective multiplier set
  /// through [packageScaleFor], so it is read as-is here.
  static double get durationScale {
    if (!GlassEffect.isActive) return 1.0;
    final scale = GlassMotion.durationScale;
    if (scale <= 0.0) return 0.0;
    return scale.clamp(0.0, maxClockScale / referenceScale);
  }

  /// Whether custom motion should jump straight to its end state.
  static bool get isInstant => durationScale <= 0.0;

  /// Scales a nominal duration by [durationScale]; zero stays zero.
  static Duration scale(Duration base) {
    if (base == Duration.zero) return Duration.zero;
    final scale = durationScale;
    if (scale <= 0.0) return Duration.zero;
    if (scale == 1.0) return base;
    return base * scale;
  }

  /// Scales a nominal duration with an explicit scale value.
  static Duration scaleBy(Duration base, double scale) {
    if (base == Duration.zero) return Duration.zero;
    if (scale <= 0.0) return Duration.zero;
    if (scale == 1.0) return base;
    return base * scale;
  }
}
