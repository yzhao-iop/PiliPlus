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
    this.hideSpring,
  });

  final bool visible;
  final Widget child;
  final Offset offset;
  final MotionSpring spring;

  /// Spring used when [visible] turns false; defaults to [spring]. Lets a
  /// surface enter crisply but leave on a softer, slower spring.
  final MotionSpring? hideSpring;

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
      hideSpring: hideSpring,
      child: child,
    );
  }
}

/// Follows a continuously changing [target] with a spring instead of moving
/// a fraction in lockstep with a scroll position.
///
/// [target] is expressed as a fraction of the child's size along [offset],
/// like [FractionalTranslation]: `0` keeps the child in place and `1` moves it
/// a full size along [offset]. Moving toward `1` uses [hideSpring] so a
/// dismissal trails the scroll smoothly, while moving back toward `0` uses
/// [spring]. The output is clamped to `[0, 1]` so a rebound never lifts the
/// child past its resting edge. When motion is disabled the translation is
/// applied directly with no ticker.
class SpringFractionalTranslation extends StatelessWidget {
  const SpringFractionalTranslation({
    super.key,
    required this.target,
    required this.child,
    this.offset = const Offset(0, 1),
    this.spring = Springs.dock,
    this.hideSpring = Springs.dockHide,
  });

  final double target;
  final Widget child;
  final Offset offset;
  final MotionSpring spring;
  final MotionSpring hideSpring;

  @override
  Widget build(BuildContext context) {
    final clamped = target.clamp(0.0, 1.0);
    if (isMotionDisabled(context)) {
      return FractionalTranslation(
        translation: Offset(offset.dx * clamped, offset.dy * clamped),
        child: child,
      );
    }
    return _SpringFractionalTranslationBody(
      target: clamped,
      offset: offset,
      spring: spring,
      hideSpring: hideSpring,
      child: child,
    );
  }
}

class _SpringFractionalTranslationBody extends StatefulWidget {
  const _SpringFractionalTranslationBody({
    required this.target,
    required this.offset,
    required this.spring,
    required this.hideSpring,
    required this.child,
  });

  final double target;
  final Offset offset;
  final MotionSpring spring;
  final MotionSpring hideSpring;
  final Widget child;

  @override
  State<_SpringFractionalTranslationBody> createState() =>
      _SpringFractionalTranslationBodyState();
}

class _SpringFractionalTranslationBodyState
    extends State<_SpringFractionalTranslationBody>
    with SingleTickerProviderStateMixin {
  late final SpringFollower _follower = SpringFollower(
    vsync: this,
    value: widget.target,
  );

  @override
  void didUpdateWidget(_SpringFractionalTranslationBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.target != oldWidget.target) {
      _follower.animateTo(
        widget.target,
        spring: widget.target > oldWidget.target
            ? widget.hideSpring
            : widget.spring,
      );
    }
  }

  @override
  void dispose() {
    _follower.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _follower,
      child: widget.child,
      builder: (context, child) {
        final t = _follower.value.clamp(0.0, 1.0);
        return FractionalTranslation(
          translation: Offset(widget.offset.dx * t, widget.offset.dy * t),
          child: child,
        );
      },
    );
  }
}

class _SpringSlideBody extends StatefulWidget {
  const _SpringSlideBody({
    required this.visible,
    required this.child,
    required this.offset,
    required this.spring,
    required this.hideSpring,
  });

  final bool visible;
  final Widget child;
  final Offset offset;
  final MotionSpring spring;
  final MotionSpring? hideSpring;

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
        spring: widget.visible
            ? widget.spring
            : (widget.hideSpring ?? widget.spring),
        velocity: _controller.velocity,
      );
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
