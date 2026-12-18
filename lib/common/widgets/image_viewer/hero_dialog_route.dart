import 'package:PiliPlus/common/motion/motion_clock.dart';
import 'package:PiliPlus/common/motion/page_transition.dart';
import 'package:PiliPlus/common/motion/reduced_motion.dart';
import 'package:PiliPlus/common/motion/springs.dart';
import 'package:PiliPlus/common/widgets/glass_surface.dart';
import 'package:material_ui/material_ui.dart' hide Springs;

/// https://github.com/qq326646683/interactiveviewer_gallery

/// A [PageRoute] with a semi transparent background.
///
/// Similar to calling [showDialog] except it can be used with a [Navigator] to
/// show a [Hero] animation.
class HeroDialogRoute<T> extends PageRoute<T> {
  HeroDialogRoute({
    required this.pageBuilder,
  });

  final RoutePageBuilder pageBuilder;

  CurvedAnimation? _glassFade;

  @override
  void dispose() {
    _glassFade?.dispose();
    _glassFade = null;
    super.dispose();
  }

  @override
  bool get opaque => false;

  @override
  bool get barrierDismissible => false;

  @override
  String? get barrierLabel => null;

  bool get _platformAnimationsDisabled {
    final features =
        WidgetsBinding.instance.platformDispatcher.accessibilityFeatures;
    return features.disableAnimations || features.reduceMotion;
  }

  @override
  Duration get transitionDuration {
    if (!GlassEffect.isActive) return const Duration(milliseconds: 300);
    if (_platformAnimationsDisabled || MotionClock.isInstant) {
      return Duration.zero;
    }
    return MotionClock.scale(Springs.hero.duration);
  }

  @override
  Duration get reverseTransitionDuration {
    if (!GlassEffect.isActive) return super.reverseTransitionDuration;
    if (_platformAnimationsDisabled || MotionClock.isInstant) {
      return Duration.zero;
    }
    return MotionClock.scale(Springs.hero.duration);
  }

  @override
  bool get maintainState => true;

  @override
  Color? get barrierColor => null;

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (GlassEffect.isActive) {
      if (_platformAnimationsDisabled || isMotionDisabled(context)) {
        return child;
      }
      final existing = _glassFade;
      final Animation<double> opacity;
      if (existing != null && identical(existing.parent, animation)) {
        opacity = existing;
      } else {
        existing?.dispose();
        opacity = _glassFade = CurvedAnimation(
          parent: animation,
          curve: MotionCurves.smooth,
          reverseCurve: MotionCurves.smooth.flipped,
        );
      }
      return FadeTransition(opacity: opacity, child: child);
    }
    return FadeTransition(
      opacity: animation.drive(CurveTween(curve: Curves.easeOut)),
      child: child,
    );
  }

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    return GlassPredictiveBackScope(
      route: this,
      child: Semantics(
        scopesRoute: true,
        explicitChildNodes: true,
        child: pageBuilder(context, animation, secondaryAnimation),
      ),
    );
  }
}
