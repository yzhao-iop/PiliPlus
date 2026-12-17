import 'dart:math' as math;

/// A spring parameterised by damping ratio and stiffness, matching Compose's
/// `spring(dampingRatio, stiffness, visibilityThreshold)`.
///
/// Unlike [MotionSpring], which derives stiffness from a nominal settle
/// window, some reference motions (KernelSU's floating bottom bar and the
/// WeChat liquid-glass dock ported from it) specify the physical constants
/// directly. This integrator reproduces them with fixed sub-steps so frame
/// drops cannot destabilise the high-stiffness springs.
class DampedSpring {
  DampedSpring({
    required this.dampingRatio,
    required this.stiffness,
    required double visibilityThreshold,
    double initial = 0.0,
  }) : _threshold = visibilityThreshold,
       _value = initial,
       _target = initial;

  double dampingRatio;
  double stiffness;
  final double _threshold;

  double _value;
  double _velocity = 0.0;
  double _target;
  bool _running = false;

  double get value => _value;

  double get velocity => _velocity;

  double get target => _target;

  bool get isRunning => _running;

  /// Changes the spring constants without touching value or velocity.
  ///
  /// Lets a motion press in with the reference stiffness and retract on a
  /// softer spring, so the release settles gently instead of snapping back.
  void retune({double? dampingRatio, double? stiffness}) {
    if (dampingRatio != null) this.dampingRatio = dampingRatio;
    if (stiffness != null) this.stiffness = stiffness;
  }

  /// Changes the target while keeping the current value and velocity.
  void animateTo(double target) {
    if (_target != target) {
      _target = target;
      _running = true;
    }
  }

  /// Sets value and target immediately, clearing any motion.
  void snapTo(double value) {
    _value = value;
    _target = value;
    _velocity = 0.0;
    _running = false;
  }

  /// Advances by [dtSeconds]; returns whether the spring is still running.
  ///
  /// Uses the same clamped sub-step integration as the reference
  /// implementation: at most 64 ms per call and at most 1/240 s per step.
  bool step(double dtSeconds) {
    if (!_running) return false;
    double remaining = math.min(dtSeconds, 0.064);
    final damping = 2.0 * dampingRatio * math.sqrt(stiffness);
    while (remaining > 0.0) {
      final step = math.min(remaining, 1.0 / 240.0);
      remaining -= step;
      final acceleration =
          -stiffness * (_value - _target) - damping * _velocity;
      _velocity += acceleration * step;
      _value += _velocity * step;
    }
    if ((_value - _target).abs() < _threshold &&
        _velocity.abs() < _threshold * 10.0) {
      _value = _target;
      _velocity = 0.0;
      _running = false;
    }
    return _running;
  }
}
