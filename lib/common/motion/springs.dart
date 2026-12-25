import 'dart:math' as math;

import 'package:flutter/physics.dart';
import 'package:flutter/widgets.dart';
import 'package:PiliPlus/common/motion/motion_clock.dart';

/// A spring token: a nominal settle window and a bounce amount.
///
/// `duration` is the time by which the motion is within 0.1 % of its target
/// at the reference tempo; `bounce` is `0` for a critically damped spring and
/// approaches `1` for an increasingly underdamped, wobbly one. The two are
/// turned into a physical [SpringDescription] so a controller can run it with
/// [AnimationController.animateWith] and keep its velocity when retargeted.
@immutable
class MotionSpring {
  const MotionSpring(this.duration, this.bounce);

  /// Nominal settle time at [MotionClock.referenceScale].
  final Duration duration;

  /// Bounce amount in `[0, 1)`; `0` is critically damped.
  final double bounce;

  /// Damping ratio derived from [bounce].
  double get dampingRatio => (1.0 - bounce).clamp(0.2, 1.0);

  /// Physical description scaled by [scale] (`1` is nominal).
  ///
  /// Stretching time by `scale` lowers the natural frequency by the same
  /// factor, so stiffness divides by `scale²`.
  SpringDescription description({double scale = 1.0}) {
    final nominalSeconds =
        duration.inMicroseconds / Duration.microsecondsPerSecond;
    final seconds = math.max(nominalSeconds * scale, 0.001);
    final ratio = dampingRatio;
    // ln(1000) / (ratio * seconds): the envelope reaches 0.1 % at the
    // nominal settle window.
    final omega = 6.907755278982137 / (ratio * seconds);
    return SpringDescription.withDampingRatio(
      mass: 1.0,
      stiffness: omega * omega,
      ratio: ratio,
    );
  }

  /// Simulation from [start] to [end] with an optional initial [velocity].
  SpringSimulation simulation({
    required double start,
    required double end,
    double velocity = 0.0,
    double scale = 1.0,
    Tolerance tolerance = const Tolerance(distance: 0.001, velocity: 0.01),
  }) {
    return SpringSimulation(
      description(scale: scale),
      start,
      end,
      velocity,
      tolerance: tolerance,
      snapToEnd: true,
    );
  }
}

/// The app's spring palette, calibrated at the shipped motion tempo.
abstract final class Springs {
  /// Small state changes: press dips, toggles, chips.
  static const snappy = MotionSpring(Duration(milliseconds: 220), 0.0);

  /// General position/opacity changes; critically damped so it never
  /// overshoots text.
  static const smooth = MotionSpring(Duration(milliseconds: 380), 0.0);

  /// Playful settle with a ~7 % overshoot.
  static const bouncy = MotionSpring(Duration(milliseconds: 460), 0.35);

  /// Big jelly rebound for pressed cards/rows.
  static const jelly = MotionSpring(Duration(milliseconds: 520), 0.7);

  /// Press release; a little softer than [jelly] for buttons and rows.
  static const tap = MotionSpring(Duration(milliseconds: 320), 0.6);

  /// Legacy sheet spring (360 ms, 28 % underdamped), kept for API compatibility
  /// and older callers. Transient popup surfaces now share [popupOpen] and
  /// [popupClose] instead, so their speed no longer depends on the family.
  static const sheet = MotionSpring(Duration(milliseconds: 360), 0.28);

  /// One shared entrance for every transient popup surface: dialogs, menus,
  /// popovers, context menus, modal/in-place bottom sheets and routed sheets.
  ///
  /// The spring is underdamped by 24 % so large surfaces settle softly, with
  /// the normalised progress mirrored by `GlassMotion.popupOpenSpring` in the
  /// vendored glass morph controller. Its natural frequency is deliberately
  /// the same for every control: popup shape/size never stretches the clock.
  static const popupOpen = MotionSpring(Duration(milliseconds: 400), 0.24);

  /// One shared retraction for the same popup surfaces.
  ///
  /// Closing is a little shorter and more damped than opening, so dismissal
  /// stays crisp without the snap of a linear shrink. Every popup family uses
  /// this profile (size never changes it); `GlassMotion.popupCloseSpring`
  /// mirrors the same physical description for the vendored morph controller.
  static const popupClose = MotionSpring(Duration(milliseconds: 360), 0.12);

  /// Bottom navigation lens and tab indicator travel.
  static const dock = MotionSpring(Duration(milliseconds: 420), 0.32);

  /// Bottom bar exit: a longer, gentler slide than [dock] so dismissing the
  /// bar does not feel like it snaps away.
  static const dockHide = MotionSpring(Duration(milliseconds: 680), 0.18);

  /// Page push/pop: critically damped at the stock 300 ms route tempo so
  /// switching pages stays as quick as GetX's default transition.
  static const page = MotionSpring(Duration(milliseconds: 300), 0.0);

  /// Hero flight with a subtle ~3 % rebound, matching the stock 300 ms
  /// viewer route window.
  static const hero = MotionSpring(Duration(milliseconds: 300), 0.12);

  /// Press release with a visible but controlled rebound.
  static const press = MotionSpring(Duration(milliseconds: 300), 0.5);
}

/// A [Curve] backed by a spring simulation.
///
/// Usable anywhere Flutter expects a curve (route `AnimationStyle`, implicit
/// animations, Hero rect tweens). The simulation runs at nominal tempo; pair
/// it with a duration scaled by [MotionClock.scale] (normally the spring's
/// own [MotionSpring.duration]) so the single "动画速度" setting governs the
/// whole motion. At `t = 1` it returns exactly `1.0`, even when the
/// underdamped springs overshoot before that.
class SpringCurve extends Curve {
  SpringCurve({this.spring = Springs.smooth, this.velocity = 0.0});

  final MotionSpring spring;
  final double velocity;
  final _SimulationCache _cache = _SimulationCache();

  @override
  double transformInternal(double t) {
    if (t <= 0.0) return 0.0;
    if (t >= 1.0) return 1.0;
    final simulation = _cache.simulation ??= spring.simulation(
      start: 0.0,
      end: 1.0,
      velocity: velocity,
    );
    final seconds =
        spring.duration.inMicroseconds / Duration.microsecondsPerSecond;
    return simulation.x(t * seconds);
  }
}

class _SimulationCache {
  SpringSimulation? simulation;
}

/// Ready-made spring curves for the common tokens.
abstract final class MotionCurves {
  static final smooth = SpringCurve(spring: Springs.smooth);
  static final page = SpringCurve(spring: Springs.page);
  static final pageOut = SpringCurve(spring: Springs.smooth);

  /// Legacy sheet/dialog curves. Popup surfaces use [popupOpen] and
  /// [popupClose]; these remain for callers outside the popup families.
  static final sheet = SpringCurve(spring: Springs.sheet);
  static final dialog = SpringCurve(spring: Springs.sheet);
  static final popupOpen = SpringCurve(spring: Springs.popupOpen);
  static final popupClose = SpringCurve(spring: Springs.popupClose);
  static final dock = SpringCurve(spring: Springs.dock);
  static final hero = SpringCurve(spring: Springs.hero);
  static final press = SpringCurve(spring: Springs.press);
}

/// Drives a value with a spring, preserving momentum between retargets.
///
/// Feed it to an [AnimatedBuilder] (or listen directly). Continuous drags
/// call [animateTo] on every update; because the controller's current
/// velocity is passed into the next simulation, the value follows the finger
/// without resetting to zero velocity each frame.
class SpringFollower extends ChangeNotifier {
  SpringFollower({
    required TickerProvider vsync,
    double value = 0.0,
    this.spring = Springs.smooth,
  }) : _controller = AnimationController.unbounded(vsync: vsync, value: value) {
    _controller.addListener(_handleTick);
  }

  final AnimationController _controller;
  MotionSpring spring;

  double get value => _controller.value;

  /// Current velocity in value units per second.
  double get velocity => _controller.velocity;

  bool get isAnimating => _controller.isAnimating;

  void _handleTick() => notifyListeners();

  /// Sets the value immediately, cancelling any running simulation.
  void jumpTo(double value) {
    _controller
      ..stop()
      ..value = value;
    notifyListeners();
  }

  /// Springs toward [target], carrying the current velocity unless [velocity]
  /// is given.
  void animateTo(
    double target, {
    MotionSpring? spring,
    double? velocity,
    double? scale,
  }) {
    final effectiveSpring = spring ?? this.spring;
    final effectiveScale = scale ?? MotionClock.durationScale;
    if (effectiveScale <= 0.0) {
      jumpTo(target);
      return;
    }
    final initialVelocity = velocity ?? _controller.velocity;
    _controller.animateWith(
      effectiveSpring.simulation(
        start: _controller.value,
        end: target,
        velocity: initialVelocity,
        scale: effectiveScale,
      ),
    );
  }

  /// Springs toward [target] only when it differs from the current target.
  void settleTo(double target, {MotionSpring? spring, double? scale}) {
    const tolerance = 0.0005;
    if ((value - target).abs() < tolerance && !isAnimating) return;
    animateTo(target, spring: spring, scale: scale);
  }

  @override
  void dispose() {
    _controller.removeListener(_handleTick);
    _controller.dispose();
    super.dispose();
  }
}

/// Spring helpers for any [AnimationController].
extension AnimationControllerSprings on AnimationController {
  /// Runs the controller toward [target] with [spring], keeping [velocity].
  ///
  /// Returns [TickerFuture.complete] when the motion clock is at zero (the
  /// animation speed setting is "关闭"), snapping to the target instead of
  /// scheduling a ticker. Overshoot is clamped automatically for bounded
  /// controllers; use an unbounded controller to keep the bounce.
  TickerFuture springTo(
    double target, {
    MotionSpring spring = Springs.snappy,
    double velocity = 0.0,
    double? scale,
  }) {
    final effectiveScale = scale ?? MotionClock.durationScale;
    if (effectiveScale <= 0.0) {
      this
        ..stop()
        ..value = target.clamp(lowerBound, upperBound);
      return TickerFuture.complete();
    }
    return animateWith(
      spring.simulation(
        start: value,
        end: target,
        velocity: velocity,
        scale: effectiveScale,
      ),
    );
  }
}

/// A rect tween whose progress follows a spring, for Hero flights.
///
/// Rect edges can overshoot slightly (a couple of percent for [Springs.hero]),
/// which reads as a gentle settle instead of a hard stop.
class SpringRectTween extends RectTween {
  SpringRectTween({
    super.begin,
    super.end,
    MotionSpring spring = Springs.hero,
  }) : _curve = SpringCurve(spring: spring);

  final SpringCurve _curve;

  @override
  Rect? transform(double t) {
    final from = begin;
    final to = end;
    if (from == null || to == null) {
      return super.transform(t);
    }
    return Rect.lerp(from, to, _curve.transform(t));
  }
}
