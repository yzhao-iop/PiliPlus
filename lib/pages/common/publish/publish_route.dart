import 'package:PiliPlus/common/widgets/glass_surface.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:liquid_glass_widgets/utils/glass_motion.dart';
import 'package:material_ui/material_ui.dart';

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
           transitionDuration ??
           // While glass is on, the rise sits on the same clock as the
           // popovers and modal sheets; the stock route keeps its own timing.
           (GlassEffect.isActive
               ? GlassMotion.scaleDuration(GlassMotion.bottomRiseDuration)
               : (PlatformUtils.isDesktop
                     ? const Duration(milliseconds: 400)
                     : const Duration(milliseconds: 500)));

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
    return Semantics(
      scopesRoute: true,
      explicitChildNodes: true,
      child: pageBuilder(context, animation, secondaryAnimation),
    );
  }

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (_transitionBuilder != null) {
      return _transitionBuilder(context, animation, secondaryAnimation, child);
    }
    // The rise shares the popovers' curve while glass is on; the stock route
    // is a linear slide.
    final Animation<double> curved = GlassEffect.isActive
        ? CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutQuart,
            reverseCurve: Curves.easeOutQuart.flipped,
          )
        : animation;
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
