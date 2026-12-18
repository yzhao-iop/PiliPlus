import 'package:PiliPlus/common/motion/reduced_motion.dart';
import 'package:PiliPlus/common/motion/springs.dart';
import 'package:flutter/widgets.dart';

/// Shared engine rect tween for Hero flights: crops the source rect around its
/// centre to the destination's aspect ratio (the existing PiliPlus behaviour).
///
/// The spring easing lives on the [Hero]'s `curve` / `reverseCurve` instead of
/// inside the tween: a tween only sees the raw route animation value, so on a
/// pop it would replay the spring curve backwards (hanging near the start,
/// then rushing into its target). [Hero] flips its reverse curve for us.
RectTween createEndRectTween(Rect? begin, Rect? end) {
  if (begin != null && end != null) {
    final endWidth = end.width;
    final endHeight = end.height;
    // TODO: use real image rect
    final beginRect = Rect.fromLTWH(
      begin.left + (begin.width - endWidth) / 2,
      begin.top + (begin.height - endHeight) / 2,
      endWidth,
      endHeight,
    );
    return RectTween(begin: beginRect, end: end);
  }
  return RectTween(begin: begin, end: end);
}

/// Existing call-site helper: a [Hero] using the spring hero curve in both
/// directions and the cropped rect tween above.
Widget fromHero({required Object tag, required Widget child}) {
  return Hero(
    tag: tag,
    createRectTween: createEndRectTween,
    curve: MotionCurves.hero,
    reverseCurve: MotionCurves.hero.flipped,
    child: child,
  );
}

/// A [Hero] whose flight also morphs the corner radius between source and
/// destination, and disables the flight when motion is reduced.
///
/// [borderRadius] is the radius the resting surface has (usually from
/// [GlassRadii] / `Style.mdRadius` on a card). [preferForFlight] marks the
/// unclipped, full-surface side (e.g. the image viewer) so the in-flight
/// widget can be drawn cleanly inside an animated [ClipRRect] instead of
/// inheriting the thumbnail's static clip.
class MotionHero extends StatelessWidget {
  const MotionHero({
    super.key,
    required this.tag,
    required this.child,
    this.borderRadius = BorderRadius.zero,
    this.preferForFlight = false,
  });

  final Object tag;
  final Widget child;
  final BorderRadius borderRadius;
  final bool preferForFlight;

  @override
  Widget build(BuildContext context) {
    if (shouldReduceMotion(context)) return child;
    return Hero(
      tag: tag,
      createRectTween: createEndRectTween,
      curve: MotionCurves.hero,
      reverseCurve: MotionCurves.hero.flipped,
      flightShuttleBuilder: _motionHeroShuttleBuilder,
      child: _MotionHeroMeta(
        borderRadius: borderRadius,
        preferForFlight: preferForFlight,
        child: child,
      ),
    );
  }
}

class _MotionHeroMeta extends StatelessWidget {
  const _MotionHeroMeta({
    required this.borderRadius,
    required this.preferForFlight,
    required this.child,
  });

  final BorderRadius borderRadius;
  final bool preferForFlight;
  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}

Widget _motionHeroShuttleBuilder(
  BuildContext flightContext,
  Animation<double> animation,
  HeroFlightDirection flightDirection,
  BuildContext fromHeroContext,
  BuildContext toHeroContext,
) {
  final fromHero = fromHeroContext.widget as Hero;
  final toHero = toHeroContext.widget as Hero;
  final fromMeta = fromHero.child is _MotionHeroMeta
      ? fromHero.child as _MotionHeroMeta
      : null;
  final toMeta = toHero.child is _MotionHeroMeta
      ? toHero.child as _MotionHeroMeta
      : null;
  final fromRadius = fromMeta?.borderRadius ?? BorderRadius.zero;
  final toRadius = toMeta?.borderRadius ?? BorderRadius.zero;

  final Widget flightChild;
  if (fromMeta?.preferForFlight ?? false) {
    flightChild = fromHero.child;
  } else if (toMeta?.preferForFlight ?? false) {
    flightChild = toHero.child;
  } else {
    flightChild = toHero.child;
  }

  final toMediaQuery = MediaQuery.maybeOf(toHeroContext);
  final fromMediaQuery = MediaQuery.maybeOf(fromHeroContext);
  final morphRadius = fromRadius != toRadius;
  final morphPadding = toMediaQuery != null &&
      fromMediaQuery != null &&
      fromMediaQuery.padding != toMediaQuery.padding;

  Widget build(Widget? child) {
    final progress = flightDirection == HeroFlightDirection.push
        ? animation.value
        : 1.0 - animation.value;
    final t = progress.clamp(0.0, 1.0);
    Widget result = child!;
    if (morphRadius) {
      result = ClipRRect(
        borderRadius: BorderRadius.lerp(fromRadius, toRadius, t)!,
        child: result,
      );
    }
    if (toMediaQuery != null &&
        fromMediaQuery != null &&
        flightContext.mounted) {
      final fromPadding = fromMediaQuery.padding;
      final toPadding = toMediaQuery.padding;
      result = MediaQuery(
        data: toMediaQuery.copyWith(
          padding: flightDirection == HeroFlightDirection.push
              ? EdgeInsetsTween(begin: fromPadding, end: toPadding)
                    .evaluate(animation)
              : EdgeInsetsTween(begin: toPadding, end: fromPadding)
                    .evaluate(animation),
        ),
        child: result,
      );
    }
    return result;
  }

  if (morphRadius || morphPadding) {
    return AnimatedBuilder(
      animation: animation,
      child: flightChild,
      builder: (context, child) => build(child),
    );
  }
  return flightChild;
}
