import 'package:PiliPlus/common/motion/reduced_motion.dart';
import 'package:PiliPlus/common/motion/springs.dart';
import 'package:flutter/widgets.dart';

/// Slides [child] in and out with a spring instead of a fixed-duration
/// tween, preserving momentum if [visible] flips mid-flight.
///
/// [offset] is expressed as a fraction of the child's size (like
/// [FractionalTranslation] / `SlideTransition`), defaulting to fully below.
/// When motion is disabled there is no ticker: the child is either left in
/// place ([visible]) or moved to [offset] directly.
class SpringSlide extends StatelessWidget {
  const SpringSlide({
    super.key,
    required this.visible,
    required this.child,
    this.offset = const Offset(0, 1),
    this.spring = Springs.dock,
  });

  final bool visible;
  final Widget child;
  final Offset offset;
  final MotionSpring spring;

  @override
  Widget build(BuildContext context) {
    if (isMotionDisabled(context)) {
      if (visible) return child;
      return FractionalTranslation(translation: offset, child: child);
    }
    return _SpringSlideBody(
      visible: visible,
      offset: offset,
      spring: spring,
      child: child,
    );
  }
}

class _SpringSlideBody extends StatefulWidget {
  const _SpringSlideBody({
    required this.visible,
    required this.child,
    required this.offset,
    required this.spring,
  });

  final bool visible;
  final Widget child;
  final Offset offset;
  final MotionSpring spring;

  @override
  State<_SpringSlideBody> createState() => _SpringSlideBodyState();
}

class _SpringSlideBodyState extends State<_SpringSlideBody>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController.unbounded(
    vsync: this,
    value: widget.visible ? 1.0 : 0.0,
  );

  @override
  void didUpdateWidget(_SpringSlideBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.visible != oldWidget.visible) {
      _controller.springTo(
        widget.visible ? 1.0 : 0.0,
        spring: widget.spring,
        velocity: _controller.velocity,
      );
    }
    if (widget.spring != oldWidget.spring) {
      // Next transition picks up the new token.
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      child: widget.child,
      builder: (context, child) {
        final t = _controller.value;
        // 0 = fully hidden at offset, 1 = in place. A small spring overshoot
        // moves slightly past the resting edge and settles back.
        final translation = Offset(
          widget.offset.dx * (1.0 - t),
          widget.offset.dy * (1.0 - t),
        );
        return FractionalTranslation(
          translation: translation,
          child: child,
        );
      },
    );
  }
}
