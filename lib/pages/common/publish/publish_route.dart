import 'package:PiliPlus/common/motion/motion_clock.dart';
import 'package:PiliPlus/common/motion/page_transition.dart';
import 'package:PiliPlus/common/motion/reduced_motion.dart';
import 'package:PiliPlus/common/motion/springs.dart';
import 'package:PiliPlus/common/widgets/glass_surface.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart'
    show GlassMaterializeTransition;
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
                 : MotionClock.scale(Springs.popupOpen.duration))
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

  @override
  Duration get reverseTransitionDuration {
    if (!GlassEffect.isActive) return transitionDuration;
    if (_platformAnimationsDisabled()) return Duration.zero;
    return MotionClock.scale(Springs.popupClose.duration);
  }

  final RouteTransitionsBuilder? _transitionBuilder;

  CurvedAnimation? _curvedAnimation;

  @override
  void dispose() {
    _curvedAnimation?.dispose();
    _curvedAnimation = null;
    super.dispose();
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
    // is a linear slide. The flipped reverse curve keeps the exit moving off
    // the press and decelerating into the target instead of replaying the
    // spring's slow tail first and snapping shut.
    final Animation<double> curved;
    if (GlassEffect.isActive) {
      final existing = _curvedAnimation;
      if (existing != null && identical(existing.parent, animation)) {
        curved = existing;
      } else {
        existing?.dispose();
        curved = _curvedAnimation = CurvedAnimation(
          parent: animation,
          curve: MotionCurves.popupOpen,
          reverseCurve: MotionCurves.popupClose.flipped,
        );
      }
    } else {
      curved = animation;
    }
    // Materialize glass through its own shader channel instead of fading an
    // ancestor Opacity layer, which would make the backdrop pop to flat tint.
    // Non-glass subtrees ignore the scope, so opaque capture/coin previews are
    // unaffected.
    final content = GlassEffect.isActive
        ? GlassMaterializeTransition(
            animation: curved,
            scaleFrom: 1.0,
            contentSigma: 6.0,
            child: child,
          )
        : child;
    // A caller that supplies its own transition keeps its geometry — a
    // right-side sheet still slides in from the right — but it rides the same
    // curve as everything else.
    if (_transitionBuilder != null) {
      return _transitionBuilder(context, curved, secondaryAnimation, content);
    }
    return SlideTransition(
      position: curved.drive(
        Tween<Offset>(
          begin: const Offset(0.0, 1.0),
          end: Offset.zero,
        ),
      ),
      child: content,
    );
  }
}
