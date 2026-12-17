import 'package:PiliPlus/common/motion/motion_clock.dart';
import 'package:PiliPlus/common/motion/page_transition.dart';
import 'package:PiliPlus/common/motion/reduced_motion.dart';
import 'package:PiliPlus/common/motion/springs.dart';
import 'package:PiliPlus/common/widgets/glass_surface.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:material_ui/material_ui.dart' hide Springs;

class PublishRoute<T> extends PopupRoute<T> {
  PublishRoute({
    required this.pageBuilder,
    this.barrierDismissible = true,
    this.barrierLabel,
    this.barrierColor = const Color(0x80000000),
    Duration? transitionDuration,
    this._transitionBuilder,
    super.settings,
  }) : transitionDuration =
           // While glass is on, the rise runs on the unified spring clock, so
           // dialogs, sheets and the publish page share one tempo and the
           // 动画速度 setting acts on all of them; the stock route keeps
           // whatever timing the caller asked for.
           (GlassEffect.isActive
           ? (_platformAnimationsDisabled()
                 ? Duration.zero
                 : MotionClock.scale(Springs.sheet.duration))
           : transitionDuration ??
                 (PlatformUtils.isDesktop
                     ? const Duration(milliseconds: 400)
                     : const Duration(milliseconds: 500)));

  static bool _platformAnimationsDisabled() {
    final features =
        WidgetsBinding.instance.platformDispatcher.accessibilityFeatures;
    return features.disableAnimations ||
        features.reduceMotion ||
        MotionClock.isInstant;
  }

  final RoutePageBuilder pageBuilder;

  @override
  final bool barrierDismissible;

  @override
  final String? barrierLabel;

  @override
  final Color barrierColor;

  @override
  final Duration transitionDuration;

  final RouteTransitionsBuilder? _transitionBuilder;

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

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (GlassEffect.isActive &&
        (_platformAnimationsDisabled() || isMotionDisabled(context))) {
      return child;
    }
    // The rise shares the overlay spring while glass is on; the stock route
    // is a linear slide.
    final Animation<double> curved = GlassEffect.isActive
        ? animation.drive(CurveTween(curve: MotionCurves.sheet))
        : animation;
    // A caller that supplies its own transition keeps its geometry — a
    // right-side sheet still slides in from the right — but it rides the same
    // curve as everything else.
    if (_transitionBuilder != null) {
      return _transitionBuilder(context, curved, secondaryAnimation, child);
    }
    return SlideTransition(
      position: curved.drive(
        Tween<Offset>(
          begin: const Offset(0.0, 1.0),
          end: Offset.zero,
        ),
      ),
      child: child,
    );
  }
}
