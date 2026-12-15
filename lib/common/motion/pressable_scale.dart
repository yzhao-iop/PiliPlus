import 'dart:async';

import 'package:PiliPlus/common/motion/reduced_motion.dart';
import 'package:PiliPlus/common/motion/springs.dart';
import 'package:flutter/gestures.dart' show kTouchSlop;
import 'package:flutter/widgets.dart';

/// Adds a spring press dip/bounce to any child without joining the gesture
/// arena.
///
/// A [Listener] observes raw pointer events instead of a [GestureDetector],
/// so taps, long presses and scroll drags in the child are untouched and a
/// scrolling list never waits on this widget. The dip starts after
/// [pressDelay] and is cancelled as soon as the pointer travels past
/// [kTouchSlop] (a scroll/drag) or a second finger lands. On release the scale
/// springs back from the current velocity, which gives short taps a visible
/// pop and long taps a calm return.
///
/// When motion is disabled (system reduce motion, "关闭" speed or
/// [enabled] false) the child is returned directly: no wrapper, no ticker,
/// no timer.
class PressableScale extends StatelessWidget {
  const PressableScale({
    super.key,
    required this.child,
    this.pressedScale = 0.96,
    this.alignment = Alignment.center,
    this.enabled = true,
    this.pressDelay = const Duration(milliseconds: 45),
    this.pressSpring = Springs.snappy,
    this.releaseSpring = Springs.jelly,
  });

  final Widget child;

  /// Scale reached while pressed. Cards use ~0.96, rows ~0.985.
  final double pressedScale;

  final Alignment alignment;
  final bool enabled;

  /// How long the pointer must stay down before the dip starts, so a quick
  /// scroll flick does not flash a scale change.
  final Duration pressDelay;

  final MotionSpring pressSpring;
  final MotionSpring releaseSpring;

  @override
  Widget build(BuildContext context) {
    if (!enabled || isMotionDisabled(context)) return child;
    return _PressableScaleBody(
      pressedScale: pressedScale,
      alignment: alignment,
      pressDelay: pressDelay,
      pressSpring: pressSpring,
      releaseSpring: releaseSpring,
      child: child,
    );
  }
}

class _PressableScaleBody extends StatefulWidget {
  const _PressableScaleBody({
    required this.child,
    required this.pressedScale,
    required this.alignment,
    required this.pressDelay,
    required this.pressSpring,
    required this.releaseSpring,
  });

  final Widget child;
  final double pressedScale;
  final Alignment alignment;
  final Duration pressDelay;
  final MotionSpring pressSpring;
  final MotionSpring releaseSpring;

  @override
  State<_PressableScaleBody> createState() => _PressableScaleBodyState();
}

class _PressableScaleBodyState extends State<_PressableScaleBody>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController.unbounded(
    vsync: this,
    value: 1.0,
  );
  Timer? _delayTimer;
  int? _pointer;
  Offset _downPosition = Offset.zero;
  bool _dipped = false;

  void _handleDown(PointerDownEvent event) {
    if (_pointer != null) {
      // Multi-touch: never play the press on a pinch/second finger.
      _cancelPending(reset: true);
      return;
    }
    _pointer = event.pointer;
    _downPosition = event.position;
    _dipped = false;
    _delayTimer?.cancel();
    _delayTimer = Timer(widget.pressDelay, () {
      if (!mounted || _pointer != event.pointer) return;
      _dipped = true;
      _controller.springTo(widget.pressedScale, spring: widget.pressSpring);
    });
  }

  void _handleMove(PointerMoveEvent event) {
    if (event.pointer != _pointer) return;
    if ((event.position - _downPosition).distance > kTouchSlop) {
      _cancelPending(reset: true);
    }
  }

  void _handleUp(PointerEvent event) {
    if (event.pointer != _pointer) return;
    _release();
  }

  void _cancelPending({required bool reset}) {
    _delayTimer?.cancel();
    _delayTimer = null;
    _pointer = null;
    if (reset && (_dipped || _controller.value != 1.0)) {
      _release();
    }
  }

  void _release() {
    _delayTimer?.cancel();
    _delayTimer = null;
    _pointer = null;
    final wasDipped = _dipped;
    _dipped = false;
    if (!wasDipped && !_controller.isAnimating && _controller.value == 1.0) return;
    if (!mounted) return;
    _controller.springTo(
      1.0,
      spring: widget.releaseSpring,
      velocity: _controller.velocity,
    );
  }

  @override
  void dispose() {
    _delayTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.deferToChild,
      onPointerDown: _handleDown,
      onPointerMove: _handleMove,
      onPointerUp: _handleUp,
      onPointerCancel: _handleUp,
      child: AnimatedBuilder(
        animation: _controller,
        child: widget.child,
        builder: (context, child) {
          return Transform.scale(
            scale: _controller.value,
            alignment: widget.alignment,
            child: child,
          );
        },
      ),
    );
  }
}
