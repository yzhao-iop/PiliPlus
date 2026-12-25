import 'dart:math' as math;

import 'package:PiliPlus/common/motion/motion_clock.dart';
import 'package:PiliPlus/common/motion/reduced_motion.dart';
import 'package:PiliPlus/common/motion/springs.dart';
import 'package:PiliPlus/common/widgets/glass_surface.dart'
    show GlassEffect, GlassOpaquePage;
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart' show PaintingContext, RenderProxyBox;
import 'package:flutter/services.dart' show PredictiveBackEvent, SwipeEdge;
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

  static const Duration _popNominal = Duration(milliseconds: 300);

  bool _popGestureActive = false;

  /// Edge that owns the in-flight predictive return. A right-edge return
  /// travels left with the finger, the mirror of the normal pushed-page exit.
  SwipeEdge? _backSwipeEdge;
  WeakReference<Route<dynamic>>? _nextRoute;

  @override
  void didChangeNext(Route<dynamic>? nextRoute) {
    super.didChangeNext(nextRoute);
    _nextRoute = nextRoute == null ? null : WeakReference(nextRoute);
  }

  /// The route directly above this one when it slides an opaque glass page
  /// over this route and nothing else is stacked above it.
  ///
  /// Used to clip this route's paint to the part the page above has not
  /// reached yet; see [GlassSpringPageTransition]'s cover clip.
  MotionPageRoute<dynamic>? get _opaqueGlassNext {
    final next = _nextRoute?.target;
    if (next is! MotionPageRoute || !next.usesGlassSpring || !next.opaque) {
      return null;
    }
    if (!GlassOpaquePage.isMarked(next)) return null;
    final nextSecondary = next.secondaryAnimation;
    if (nextSecondary != null && nextSecondary.value != 0.0) return null;
    return next;
  }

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
      route: this,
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
      route: route,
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
    this.route,
    this.controller,
    this.canStartEdgePop,
    this.onGestureActiveChanged,
    this.onPopRequested,
    this.edgeWidth = 24.0,
  });

  final Animation<double> primaryAnimation;
  final Animation<double> secondaryAnimation;
  final Widget child;

  /// The owning route for Android predictive back on Android 13+.
  ///
  /// When set, this transition registers a [WidgetsBindingObserver] so the
  /// system back gesture drives the route controller directly and the
  /// destination page is revealed under the finger; releasing past the system
  /// threshold commits, releasing short of it springs back.
  final PageRoute<dynamic>? route;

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

class _GlassSpringPageTransitionState extends State<GlassSpringPageTransition>
    with WidgetsBindingObserver {
  static final Curve _curve = MotionCurves.page;
  // A spring curve is asymmetric: its speed peaks early and it creeps into
  // the target. Evaluating it straight on a reversing route replays that
  // shape backwards, so a pop would hang nearly still for the first frames
  // and then rush out. Flipping it keeps the exit fast off the press and
  // smoothly decelerated, mirroring the push in the direction of travel.
  static final Curve _reverseCurve = _curve.flipped;

  late final Listenable _animations = Listenable.merge([
    widget.primaryAnimation,
    widget.secondaryAnimation,
  ]);

  late CurvedAnimation _primary;
  late CurvedAnimation _secondary;

  bool _gestureControlled = false;
  double _dragWidth = 1.0;
  int _gestureSession = 0;
  AnimationStatusListener? _predictiveStopListener;
  AnimationStatusListener? _cancelSettleListener;

  /// Tracks whether the covering route has started uncovering this page.
  ///
  /// The raw secondary value is the covering route's progress. Do not derive
  /// the dimming from its last-frame direction: finger jitter or intentionally
  /// dragging back and forth reverses that direction repeatedly and would
  /// flash the scrim/clip on every reversal. Once the covering route has
  /// retreated from its upper bound, keep this page undimmed and fully painted
  /// throughout the reveal, including a cancelled gesture returning to cover
  /// it. The latch clears only at an endpoint, where the page is either fully
  /// revealed (0) or fully covered (1), so changing the latch cannot flash.
  double? _lastRawSecondary;
  bool _revealingFromPop = false;

  bool get _handlesPredictiveBack {
    final route = widget.route;
    return route != null && route.isCurrent && route.popGestureEnabled;
  }

  @override
  void initState() {
    super.initState();
    _primary = _curveAnimation(widget.primaryAnimation);
    _secondary = _curveAnimation(widget.secondaryAnimation);
    if (widget.route != null) {
      WidgetsBinding.instance.addObserver(this);
    }
  }

  CurvedAnimation _curveAnimation(Animation<double> animation) {
    return CurvedAnimation(
      parent: animation,
      curve: _curve,
      reverseCurve: _reverseCurve,
    );
  }

  @override
  void didUpdateWidget(GlassSpringPageTransition oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.primaryAnimation != widget.primaryAnimation) {
      _primary.dispose();
      _primary = _curveAnimation(widget.primaryAnimation);
    }
    if (oldWidget.secondaryAnimation != widget.secondaryAnimation) {
      _secondary.dispose();
      _secondary = _curveAnimation(widget.secondaryAnimation);
    }
  }

  @override
  void dispose() {
    _primary.dispose();
    _secondary.dispose();
    if (widget.route != null) {
      WidgetsBinding.instance.removeObserver(this);
    }
    final stopListener = _predictiveStopListener;
    if (stopListener != null) {
      widget.primaryAnimation.removeStatusListener(stopListener);
      _predictiveStopListener = null;
    }
    final cancelListener = _cancelSettleListener;
    if (cancelListener != null) {
      widget.primaryAnimation.removeStatusListener(cancelListener);
      _cancelSettleListener = null;
    }
    _gestureSession++;
    super.dispose();
  }

  void _setBackSwipeEdge(SwipeEdge edge) {
    final route = widget.route;
    if (route is MotionPageRoute) route._backSwipeEdge = edge;
  }

  @override
  bool handleStartBackGesture(PredictiveBackEvent backEvent) {
    if (backEvent.isButtonEvent || !_handlesPredictiveBack) return false;
    final previous = _cancelSettleListener;
    if (previous != null) {
      widget.primaryAnimation.removeStatusListener(previous);
      _cancelSettleListener = null;
    }
    _setBackSwipeEdge(backEvent.swipeEdge);
    widget.route!.handleStartBackGesture(progress: 1.0 - backEvent.progress);
    return true;
  }

  @override
  void handleUpdateBackGestureProgress(PredictiveBackEvent backEvent) {
    _setBackSwipeEdge(backEvent.swipeEdge);
    widget.route?.handleUpdateBackGestureProgress(
      progress: 1.0 - backEvent.progress,
    );
  }

  @override
  void handleCancelBackGesture() {
    final route = widget.route;
    route?.handleCancelBackGesture();
    final motionRoute = route is MotionPageRoute ? route : null;
    if (motionRoute?._backSwipeEdge != SwipeEdge.right) return;
    // A cancelled right-edge pull springs the page back to the right. Keep
    // the mirrored travel direction for that settle, then forget it so an
    // ordinary back press cannot inherit the cancelled gesture's direction.
    void onStatus(AnimationStatus status) {
      if (status != AnimationStatus.completed) return;
      widget.primaryAnimation.removeStatusListener(onStatus);
      if (identical(_cancelSettleListener, onStatus)) {
        _cancelSettleListener = null;
      }
      if (motionRoute!._backSwipeEdge == SwipeEdge.right) {
        motionRoute._backSwipeEdge = null;
      }
    }

    _cancelSettleListener = onStatus;
    widget.primaryAnimation.addStatusListener(onStatus);
    if (!widget.primaryAnimation.isAnimating &&
        widget.primaryAnimation.value == 1.0) {
      widget.primaryAnimation.removeStatusListener(onStatus);
      _cancelSettleListener = null;
      motionRoute!._backSwipeEdge = null;
    }
  }

  @override
  void handleCommitBackGesture() {
    final route = widget.route;
    if (route == null) return;
    if (!route.isCurrent) {
      route.handleCommitBackGesture();
      return;
    }
    final navigator = route.navigator;
    if (navigator == null) return;
    // Flutter's default commit restarts reverse() from the upper bound, which
    // snaps a partially dragged page back to fully open before animating it
    // out. Pop from the current value instead so the page continues smoothly
    // from the finger position, and release the user gesture once it settles.
    navigator.pop();
    final stopListener = _predictiveStopListener;
    if (stopListener != null) {
      widget.primaryAnimation.removeStatusListener(stopListener);
    }
    void onStatus(AnimationStatus status) {
      if (status != AnimationStatus.dismissed) return;
      widget.primaryAnimation.removeStatusListener(onStatus);
      if (identical(_predictiveStopListener, onStatus)) {
        _predictiveStopListener = null;
      }
      navigator.didStopUserGesture();
    }

    _predictiveStopListener = onStatus;
    widget.primaryAnimation.addStatusListener(onStatus);
    if (!widget.primaryAnimation.isAnimating) {
      widget.primaryAnimation.removeStatusListener(onStatus);
      _predictiveStopListener = null;
      navigator.didStopUserGesture();
    }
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
    const epsilon = 1e-6;
    final lastSecondary = _lastRawSecondary;
    if (rawSecondary >= 1.0 - epsilon || rawSecondary <= epsilon) {
      _revealingFromPop = false;
    } else if (lastSecondary != null &&
        rawSecondary < lastSecondary - epsilon) {
      _revealingFromPop = true;
    }
    _lastRawSecondary = rawSecondary;
    // Predictive back and the in-app edge drag hand the finger position
    // straight to the route controller, so the pages must follow it linearly
    // instead of running the spring curve on top of the gesture.
    final linear =
        _gestureControlled || (widget.route?.popGestureInProgress ?? false);
    final primary = linear ? rawPrimary : _primary.value;
    final secondary = linear ? rawSecondary : _secondary.value;
    final scrimAlpha = _revealingFromPop
        ? 0.0
        : (0.18 * secondary).clamp(0.0, 0.18);
    var coverVisible = 1.0;
    final route = widget.route;
    // The route above communicates which screen edge drives its predictive
    // return. Mirror both the outgoing travel and the revealed page's
    // parallax for a right-edge gesture so the page stays under the finger.
    final nextRoute = route is MotionPageRoute
        ? route._nextRoute?.target
        : null;
    final nextTravelsLeft =
        nextRoute is MotionPageRoute &&
        nextRoute._backSwipeEdge == SwipeEdge.right;
    final ownTravelDirection =
        route is MotionPageRoute && route._backSwipeEdge == SwipeEdge.right
        ? -1.0
        : 1.0;
    final revealParallax = nextTravelsLeft ? 0.28 : -0.28;
    final next = route is MotionPageRoute && route.opaque
        ? route._opaqueGlassNext
        : null;
    final secondaryAnimation = widget.secondaryAnimation;
    if (next != null &&
        // Clipping is a covered-page saving only. While a return is revealing
        // this route, paint it whole: a partially covered page must never be
        // left depending on the departing page's pixels to stay visible.
        !_revealingFromPop &&
        secondaryAnimation is ProxyAnimation &&
        secondaryAnimation.parent != null &&
        secondaryAnimation.parent is! TrainHoppingAnimation) {
      // The page above paints an opaque full-screen backdrop and its leading
      // edge sits at `1 - nextPrimary` of the screen width, so nothing of
      // this route to the right of that edge can be seen. Skip painting there:
      // the backdrop filters of the glass surfaces underneath otherwise run
      // their full-screen passes every transition frame even when the page
      // they belong to is completely covered.
      final nextPrimary = next.popGestureInProgress
          ? rawSecondary
          : _secondary.value;
      coverVisible = 1.0 - nextPrimary;
    }
    return _CoverClip(
      visibleFraction: coverVisible,
      revealFromRight: nextTravelsLeft,
      child: Stack(
        fit: StackFit.passthrough,
        children: [
          FractionalTranslation(
            translation: Offset(
              (1.0 - primary) * ownTravelDirection + revealParallax * secondary,
              0.0,
            ),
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
      ),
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

/// Enables the Android predictive back preview for a modal route that does not
/// render a [GlassSpringPageTransition], such as a dialog, a bottom sheet or a
/// publish sheet.
///
/// The system gesture drives the route controller straight from finger
/// progress, so the route's own transition (sheet slide, dialog platter
/// scale/fade) tracks the finger and reveals the page underneath. Cancel
/// animates the route back open; commit pops from the current value instead of
/// Flutter's default `reverse(from: upperBound)` snap.
class GlassPredictiveBackScope extends StatefulWidget {
  const GlassPredictiveBackScope({
    super.key,
    required this.route,
    required this.child,
  });

  final TransitionRoute<dynamic> route;
  final Widget child;

  @override
  State<GlassPredictiveBackScope> createState() =>
      _GlassPredictiveBackScopeState();
}

class _GlassPredictiveBackScopeState extends State<GlassPredictiveBackScope>
    with WidgetsBindingObserver {
  AnimationStatusListener? _stopListener;

  bool get _handlesPredictiveBack {
    final route = widget.route;
    return route.isCurrent && route.popGestureEnabled;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  void _clearStopListener() {
    final listener = _stopListener;
    if (listener != null) {
      widget.route.animation?.removeStatusListener(listener);
      _stopListener = null;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _clearStopListener();
    super.dispose();
  }

  @override
  bool handleStartBackGesture(PredictiveBackEvent backEvent) {
    if (backEvent.isButtonEvent || !_handlesPredictiveBack) return false;
    widget.route.handleStartBackGesture(progress: 1.0 - backEvent.progress);
    return true;
  }

  @override
  void handleUpdateBackGestureProgress(PredictiveBackEvent backEvent) {
    widget.route.handleUpdateBackGestureProgress(
      progress: 1.0 - backEvent.progress,
    );
  }

  @override
  void handleCancelBackGesture() {
    widget.route.handleCancelBackGesture();
  }

  @override
  void handleCommitBackGesture() {
    final route = widget.route;
    if (!route.isCurrent) {
      route.handleCommitBackGesture();
      return;
    }
    final navigator = route.navigator;
    if (navigator == null) return;
    navigator.pop();
    final animation = route.animation;
    if (animation == null) {
      navigator.didStopUserGesture();
      return;
    }
    _clearStopListener();
    void onStatus(AnimationStatus status) {
      if (status != AnimationStatus.dismissed) return;
      animation.removeStatusListener(onStatus);
      if (identical(_stopListener, onStatus)) {
        _stopListener = null;
      }
      navigator.didStopUserGesture();
    }

    _stopListener = onStatus;
    animation.addStatusListener(onStatus);
    if (!animation.isAnimating) {
      animation.removeStatusListener(onStatus);
      _stopListener = null;
      navigator.didStopUserGesture();
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _CoverClip extends SingleChildRenderObjectWidget {
  const _CoverClip({
    required this.visibleFraction,
    this.revealFromRight = false,
    required super.child,
  });

  final double visibleFraction;
  final bool revealFromRight;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderCoverClip(visibleFraction, revealFromRight);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderCoverClip renderObject,
  ) {
    renderObject
      ..visibleFraction = visibleFraction
      ..revealFromRight = revealFromRight;
  }
}

/// Paints its child only over the leading [visibleFraction] of its width.
///
/// A non-positive fraction skips the child entirely, keeping its element and
/// state alive while the opaque page above covers every pixel.
class _RenderCoverClip extends RenderProxyBox {
  _RenderCoverClip(this._visibleFraction, this._revealFromRight);

  double _visibleFraction;
  bool _revealFromRight;

  /// Guard band at the cut so the incoming page's anti-aliased leading edge
  /// still blends over this route's pixels.
  static const double _safety = 2.0;

  set visibleFraction(double value) {
    if (value == _visibleFraction) return;
    _visibleFraction = value;
    markNeedsPaint();
  }

  set revealFromRight(bool value) {
    if (value == _revealFromRight) return;
    _revealFromRight = value;
    markNeedsPaint();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final child = this.child;
    if (child == null) return;
    final width = size.width;
    final uncovered = _visibleFraction * width;
    if (uncovered <= 0.0) return;
    if (_revealFromRight) {
      final left = math.max(0.0, width - uncovered - _safety);
      if (left <= 0.0) {
        context.paintChild(child, offset);
        return;
      }
      context.pushClipRect(
        needsCompositing,
        offset,
        Rect.fromLTRB(left, 0.0, width, size.height),
        (context, offset) => context.paintChild(child, offset),
        clipBehavior: Clip.hardEdge,
      );
    } else {
      final right = math.min(width, uncovered + _safety);
      if (right >= width) {
        context.paintChild(child, offset);
        return;
      }
      context.pushClipRect(
        needsCompositing,
        offset,
        Rect.fromLTRB(0.0, 0.0, right, size.height),
        (context, offset) => context.paintChild(child, offset),
        clipBehavior: Clip.hardEdge,
      );
    }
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
