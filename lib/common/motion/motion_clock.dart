import 'package:PiliPlus/common/widgets/glass_surface.dart'
    show GlassEffect;
import 'package:liquid_glass_widgets/utils/glass_motion.dart'
    show GlassMotion;

/// One duration scale for the app's own motion primitives.
///
/// PiliPlus has a single user-facing speed setting, `Pref.glassMotionScale`
/// (the "动画速度" row in the liquid glass settings), which reaches the
/// package's morphs through [GlassMotion.durationScale]. The shipped default
/// is `1.5`: the package's 333 ms overlay window then settles in ~500 ms, and
/// that value is the reference tempo the app is calibrated against.
///
/// The primitives in `lib/common/motion` use nominal durations calibrated at
/// that reference tempo. Dividing [GlassMotion.durationScale] by
/// [referenceScale] makes the default setting map to `1.0` (nominal
/// durations), `0` collapse every custom motion to a snap, and other values
/// stretch or shorten them in step with the glass morphs. While the glass
/// effect is off the setting is disabled in the UI, so custom motion runs at
/// `1.0` and the stock Material paths stay untouched.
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

  /// Current multiplier for the app's motion primitives.
  static double get durationScale => scaleFor(
    glassClockScale: GlassMotion.durationScale,
    glassActive: GlassEffect.isActive,
  );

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
