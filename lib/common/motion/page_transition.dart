import 'package:PiliPlus/common/motion/motion_clock.dart';
import 'package:PiliPlus/common/motion/reduced_motion.dart';
import 'package:PiliPlus/common/motion/springs.dart';
import 'package:PiliPlus/common/widgets/glass_surface.dart' show GlassEffect;
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';

/// Page push/pop and edge-back transition for the glass preset.
///
/// Incoming page: slides in from the right on [MotionCurves.page] while the
/// outgoing page recedes to the left with a light scrim. A right-edge drag
/// drives the route controller directly and pops when released past 55 % or
/// with enough velocity; otherwise a spring settles it back.
///
/// Only used when glass is active, the user kept [Transition.native] and the
/// platform is not iOS/macOS (which keep their own Cupertino transition).
/// Every other [Pref.pageTransition] choice and the glass-off path keep
/// calling GetX's transition switch unchanged.
class MotionPageRoute<T> extends GetPageRoute<T> {
  MotionPageRoute({
    super.settings,
    super.parameter,
    super.barrierDismissible,
    super.barrierColor,
    super.binding,
    super.bindings,
    super.routeName,
    super.page,
    super.barrierLabel,
    super.maintainState,
    super.middlewares,
  });

  static const Duration _popNominal = Duration(milliseconds: 240);

  bool _popGestureActive = false;

  /// Whether this route renders the glass spring transition.
  bool get usesGlassSpring {
    if (!GlassEffect.isActive) return false;
    if (Get.defaultTransition != Transition.native) return false;
    switch (defaultTargetPlatform) {
      case TargetPlatform.iOS:
      case TargetPlatform.macOS:
      case TargetPlatform.fuchsia:
        return false;
      case TargetPlatform.android:
      case TargetPlatform.linux:
      case TargetPlatform.windows:
        return true;
    }
  }

  bool get _platformAnimationsDisabled {
    final features =
        WidgetsBinding.instance.platformDispatcher.accessibilityFeatures;
    return features.disableAnimations || features.reduceMotion;
  }

  @override
  Duration get transitionDuration {
    if (!usesGlassSpring) return super.transitionDuration;
    if (_platformAnimationsDisabled || MotionClock.isInstant) {
      return Duration.zero;
    }
    return MotionClock.scale(Springs.page.duration);
  }

  @override
  Duration get reverseTransitionDuration {
    if (!usesGlassSpring) return super.reverseTransitionDuration;
    if (_platformAnimationsDisabled || MotionClock.isInstant) {
      return Duration.zero;
    }
    return MotionClock.scale(_popNominal);
  }

  @override
  bool get popGestureInProgress =>
      _popGestureActive || super.popGestureInProgress;

  void _setPopGestureActive(bool active) {
    if (_popGestureActive != active) _popGestureActive = active;
  }

  bool _canStartEdgePop() {
    if (!isCurrent) return false;
    if (_platformAnimationsDisabled || MotionClock.isInstant) return false;
    if (willHandlePopInternally) return false;
    final nav = navigator;
    return nav != null && nav.canPop();
  }

  void _requestEdgePop() {
    navigator?.pop();
  }

  @override
  bool canTransitionTo(TransitionRoute<dynamic> nextRoute) {
    if (!usesGlassSpring) return super.canTransitionTo(nextRoute);
    if (nextRoute is MotionPageRoute) return nextRoute.usesGlassSpring;
    return super.canTransitionTo(nextRoute);
  }

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (!usesGlassSpring) {
      return super.buildTransitions(
        context,
        animation,
        secondaryAnimation,
        child,
      );
    }
    if (_platformAnimationsDisabled || isMotionDisabled(context)) {
      return child;
    }
    return GlassSpringPageTransition(
      primaryAnimation: animation,
      secondaryAnimation: secondaryAnimation,
      controller: controller,
      canStartEdgePop: _canStartEdgePop,
      onGestureActiveChanged: _setPopGestureActive,
      onPopRequested: _requestEdgePop,
      child: child,
    );
  }
}

/// [PageTransitionsBuilder] mirroring [GlassSpringPageTransition] for plain
/// Material routes pushed while the glass preset is active.
class GlassSpringPageTransitionsBuilder extends PageTransitionsBuilder {
  const GlassSpringPageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (isMotionDisabled(context)) return child;
    return GlassSpringPageTransition(
      primaryAnimation: animation,
      secondaryAnimation: secondaryAnimation,
      child: child,
    );
  }
}

/// Visual side of the glass page transition; also hosts the edge-back drag.
class GlassSpringPageTransition extends StatefulWidget {
  const GlassSpringPageTransition({
    super.key,
    required this.primaryAnimation,
    required this.secondaryAnimation,
    required this.child,
    this.controller,
    this.canStartEdgePop,
    this.onGestureActiveChanged,
    this.onPopRequested,
    this.edgeWidth = 24.0,
  });

  final Animation<double> primaryAnimation;
  final Animation<double> secondaryAnimation;
  final Widget child;

  /// Route controller, needed only for the edge-back gesture.
  final AnimationController? controller;
  final bool Function()? canStartEdgePop;
  final ValueChanged<bool>? onGestureActiveChanged;
  final VoidCallback? onPopRequested;

  /// Width in logical pixels from the left edge that starts the back drag.
  final double edgeWidth;

  @override
  State<GlassSpringPageTransition> createState() =>
      _GlassSpringPageTransitionState();
}

class _GlassSpringPageTransitionState extends State<GlassSpringPageTransition> {
  static final Curve _curve = MotionCurves.page;

  late final Listenable _animations = Listenable.merge([
    widget.primaryAnimation,
    widget.secondaryAnimation,
  ]);

  bool _gestureControlled = false;
  double _dragWidth = 1.0;
  int _gestureSession = 0;

  @override
  void dispose() {
    _gestureSession++;
    super.dispose();
  }

  bool get _edgeEnabled =>
      widget.controller != null &&
      widget.canStartEdgePop != null &&
      widget.onPopRequested != null;

  void _handleDragStart(DragStartDetails details) {
    final controller = widget.controller;
    if (controller == null) return;
    if (!_gestureControlled && !(widget.canStartEdgePop?.call() ?? false)) {
      return;
    }
    final width = MediaQuery.sizeOf(context).width;
    _dragWidth = width <= 0 ? 1.0 : width;
    _gestureSession++;
    _gestureControlled = true;
    widget.onGestureActiveChanged?.call(true);
    controller.stop();
  }

  void _handleDragUpdate(DragUpdateDetails details) {
    final controller = widget.controller;
    if (controller == null || !_gestureControlled) return;
    final delta = details.primaryDelta ?? 0.0;
    final next = (controller.value - delta / _dragWidth).clamp(0.0, 1.0);
    controller.value = next;
  }

  void _handleDragEnd(DragEndDetails details) {
    final controller = widget.controller;
    if (controller == null || !_gestureControlled) return;
    final velocityPx = details.primaryVelocity ?? 0.0;
    final shouldPop = controller.value < 0.55 || velocityPx > 650.0;
    if (shouldPop) {
      widget.onPopRequested?.call();
      return;
    }
    _settleBack(velocityPx);
  }

  void _handleDragCancel() {
    final controller = widget.controller;
    if (controller == null || !_gestureControlled) return;
    _settleBack(0.0);
  }

  void _settleBack(double velocityPx) {
    final controller = widget.controller;
    if (controller == null) return;
    final session = ++_gestureSession;
    controller
        .springTo(
          1.0,
          spring: Springs.page,
          velocity: -(velocityPx / _dragWidth),
          scale: MotionClock.durationScale,
        )
        .whenComplete(() {
          if (!mounted || session != _gestureSession) return;
          _gestureControlled = false;
          widget.onGestureActiveChanged?.call(false);
        });
  }

  Widget _buildContent(BuildContext context, Widget? child) {
    final rawPrimary = widget.primaryAnimation.value;
    final rawSecondary = widget.secondaryAnimation.value;
    final primary = _gestureControlled
        ? rawPrimary
        : _curve.transform(rawPrimary);
    final secondary = _curve.transform(rawSecondary);
    final scrimAlpha = (0.18 * secondary).clamp(0.0, 0.18);
    return Stack(
      fit: StackFit.passthrough,
      children: [
        FractionalTranslation(
          translation: Offset((1.0 - primary) - 0.28 * secondary, 0.0),
          child: child,
        ),
        Positioned.fill(
          child: IgnorePointer(
            child: ColoredBox(
              color: const Color(0xFF000000).withValues(alpha: scrimAlpha),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (isMotionDisabled(context)) return widget.child;
    final content = AnimatedBuilder(
      animation: _animations,
      builder: _buildContent,
      child: widget.child,
    );
    if (!_edgeEnabled) return content;
    return RawGestureDetector(
      behavior: HitTestBehavior.translucent,
      gestures: <Type, GestureRecognizerFactory>{
        _EdgeBackGestureRecognizer:
            GestureRecognizerFactoryWithHandlers<_EdgeBackGestureRecognizer>(
              () => _EdgeBackGestureRecognizer(edgeWidth: widget.edgeWidth),
              (recognizer) {
                recognizer
                  ..canStart = widget.canStartEdgePop
                  ..onStart = _handleDragStart
                  ..onUpdate = _handleDragUpdate
                  ..onEnd = _handleDragEnd
                  ..onCancel = _handleDragCancel;
              },
            ),
      },
      child: content,
    );
  }
}

class _EdgeBackGestureRecognizer extends HorizontalDragGestureRecognizer {
  _EdgeBackGestureRecognizer({required this.edgeWidth});

  final double edgeWidth;
  bool Function()? canStart;

  @override
  bool isPointerAllowed(PointerEvent event) {
    if (event is! PointerDownEvent) return false;
    if (event.position.dx > edgeWidth) return false;
    final check = canStart;
    if (check != null && !check()) return false;
    return super.isPointerAllowed(event);
  }
}

/// Installs PiliPlus's [GetPage] routes into GetX and generates
/// [MotionPageRoute]s for the app's [GetMaterialApp].
///
/// `GetMaterialApp` normally consumes `getPages` itself and builds every named
/// route as a plain `GetPageRoute`. Passing `getPages: null` and pointing
/// `onGenerateRoute` / `onGenerateInitialRoutes` here keeps GetX's middleware,
/// parameters and route tree (the [PageRedirect] path) while choosing our
/// route subclass. `Get.toNamed` and `Get.offNamed` still resolve through the
/// same history and route reporting unchanged.
abstract final class MotionRouter {
  static List<GetPage<dynamic>>? _installedPages;

  /// Adds [pages] to GetX's route tree once per list instance.
  static void install(List<GetPage<dynamic>> pages) {
    if (identical(_installedPages, pages) && Get.routeTree.routes.isNotEmpty) {
      return;
    }
    Get
      ..clearRouteTree()
      ..addPages(pages);
    _installedPages = pages;
  }

  /// Resolves [settings] exactly like GetX's `PageRedirect.page`, returning a
  /// [MotionPageRoute] (GetX's [GetPageRoute] subclass).
  static Route<dynamic> generateRoute(
    RouteSettings settings, {
    GetPage<dynamic>? unknownRoute,
  }) {
    final redirect = PageRedirect(
      settings: settings,
      unknownRoute: unknownRoute,
    );
    while (redirect.needRecheck()) {}
    final page = redirect.isUnknown ? unknownRoute : redirect.route;
    if (page == null) {
      throw FlutterError(
        'MotionRouter: no route for "${settings.name}" and no unknownRoute',
      );
    }
    final routeSettings = redirect.isUnknown
        ? RouteSettings(name: page.name, arguments: settings.arguments)
        : settings;
    return MotionPageRoute<dynamic>(
      page: page.page,
      parameter: page.parameters,
      settings: routeSettings,
      binding: page.binding,
      bindings: page.bindings,
      middlewares: page.middlewares,
    );
  }

  /// Initial routes hook matching GetX's `initialRoutesGenerate`.
  static List<Route<dynamic>> initialRoutes(
    String name, {
    GetPage<dynamic>? unknownRoute,
  }) {
    return [
      generateRoute(RouteSettings(name: name), unknownRoute: unknownRoute),
    ];
  }

  /// Clears cached installation state for tests.
  @visibleForTesting
  static void resetForTest() {
    _installedPages = null;
    Get.clearRouteTree();
  }
}
