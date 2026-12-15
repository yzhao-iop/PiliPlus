import 'dart:async';

import 'package:PiliPlus/common/motion/motion_clock.dart';
import 'package:PiliPlus/common/motion/reduced_motion.dart';
import 'package:PiliPlus/common/motion/springs.dart';
import 'package:flutter/widgets.dart';

/// Coordinates the one-shot rise-in of a list's cards.
///
/// Wrap the scrollable (or the page body that contains it). Each [AppearIn]
/// claims its [id] once per [session]:
///
/// * On the first load, or when [session] changes (a refresh), the first
///   [maxStaggered] claims stagger by [stagger]; later ones share the last
///   delay slot.
/// * Claimed ids are remembered for the session. When a sliver disposes and
///   rebuilds an item after it was scrolled out and back in, the claim is
///   refused and the card renders directly at its final state: the rise-in
///   never replays.
/// * As soon as the user scrolls (the scope's own scroll notifications,
///   `depth == 0`), the scope settles; cards built after that render directly
///   without an animation, so pagination while scrolling does not stagger.
class AppearScope extends StatefulWidget {
  const AppearScope({
    super.key,
    required this.child,
    this.session = 0,
    this.stagger = const Duration(milliseconds: 36),
    this.maxStaggered = 8,
  });

  final Widget child;

  /// Changing this value starts a new entrance session (e.g. after a refresh
  /// succeeds). Keep it stable during pagination.
  final int session;

  /// Delay between consecutive cards in the first wave.
  final Duration stagger;

  /// Number of staggered steps; cards after this share the last one.
  final int maxStaggered;

  static AppearScopeData? maybeOf(BuildContext context) {
    return context
        .dependOnInheritedWidgetOfExactType<_AppearScopeData>()
        ?.data;
  }

  @override
  State<AppearScope> createState() => _AppearScopeState();
}

/// Result of [AppearScopeData.claim].
@immutable
class AppearClaim {
  const AppearClaim({required this.animate, required this.order});

  final bool animate;

  /// Slot in the stagger wave; the effective delay is `order * stagger`.
  final int order;
}

/// Scope handle exposed to descendants.
class AppearScopeData {
  AppearScopeData._(this._state);

  final _AppearScopeState _state;

  int get session => _state.widget.session;
  Duration get stagger => _state.widget.stagger;

  AppearClaim claim(Object id) => _state._claim(id);

  /// Records [id] as seen without animating it.
  void markSeen(Object id) => _state._claimed.add(id);
}

class _AppearScopeData extends InheritedWidget {
  const _AppearScopeData({
    required this.data,
    required this.session,
    required super.child,
  });

  final AppearScopeData data;
  final int session;

  @override
  bool updateShouldNotify(_AppearScopeData oldWidget) {
    return session != oldWidget.session;
  }
}

class _AppearScopeState extends State<AppearScope> {
  final Set<Object> _claimed = <Object>{};
  int _nextOrder = 0;
  bool _settled = false;
  late final AppearScopeData _data = AppearScopeData._(this);

  AppearClaim _claim(Object id) {
    if (_settled || _claimed.contains(id)) {
      _claimed.add(id);
      return const AppearClaim(animate: false, order: 0);
    }
    _claimed.add(id);
    final order = _nextOrder.clamp(0, widget.maxStaggered);
    _nextOrder++;
    return AppearClaim(animate: true, order: order);
  }

  @override
  void didUpdateWidget(AppearScope oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.session != oldWidget.session) {
      _claimed.clear();
      _nextOrder = 0;
      _settled = false;
    }
  }

  bool _onNotification(ScrollNotification notification) {
    if (notification.depth != 0) return false;
    if (notification is ScrollStartNotification ||
        notification is ScrollUpdateNotification ||
        notification is UserScrollNotification ||
        notification is OverscrollNotification) {
      _settled = true;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    return _AppearScopeData(
      data: _data,
      session: widget.session,
      child: NotificationListener<ScrollNotification>(
        onNotification: _onNotification,
        child: widget.child,
      ),
    );
  }
}

/// Fades and slides [child] into place once per [AppearScope] session.
///
/// Prefer [RiseIn] for cards. Outside an [AppearScope] it animates once when
/// first mounted.
///
/// The [child] is always handed to [AnimatedBuilder.child] and the wrapper
/// tree shape never changes after the first build, so the card (and its
/// images) stays mounted through the animation, at completion, and across
/// session changes. Settled/cached items carry no running ticker: their
/// controller is only created when a claim actually animates. When motion is
/// disabled the child is returned directly with no wrapper at all.
class AppearIn extends StatelessWidget {
  const AppearIn({
    super.key,
    required this.id,
    required this.child,
    this.index = 0,
    this.offset = Offset.zero,
    this.fadeFrom = 0.0,
    this.spring = Springs.smooth,
    this.curve,
  });

  /// Stable identity within the scope (e.g. bvid or aid).
  final Object id;

  final Widget child;

  /// Optional sort index; used only when no [AppearScope] is present so
  /// standalone lists can still stagger.
  final int index;

  /// Starting translation in logical pixels; animates to [Offset.zero].
  final Offset offset;

  final double fadeFrom;

  /// Spring used when [curve] is null. Its nominal duration sets the
  /// controller's duration (scaled by [MotionClock]).
  final MotionSpring spring;

  final Curve? curve;

  @override
  Widget build(BuildContext context) {
    if (isMotionDisabled(context)) return child;
    return _AppearInBody(
      id: id,
      index: index,
      offset: offset,
      fadeFrom: fadeFrom,
      spring: spring,
      curve: curve,
      child: child,
    );
  }
}

/// Convenience wrapper for the list-card rise-in: a 16 px upward slide with a
/// fade, staggered by its [AppearScope].
class RiseIn extends StatelessWidget {
  const RiseIn({
    super.key,
    required this.id,
    required this.child,
    this.index = 0,
    this.offset = const Offset(0, 16),
    this.spring = Springs.smooth,
  });

  final Object id;
  final Widget child;
  final int index;
  final Offset offset;
  final MotionSpring spring;

  @override
  Widget build(BuildContext context) {
    return AppearIn(
      id: id,
      index: index,
      offset: offset,
      spring: spring,
      child: child,
    );
  }
}

class _AppearInBody extends StatefulWidget {
  const _AppearInBody({
    required this.id,
    required this.index,
    required this.offset,
    required this.fadeFrom,
    required this.spring,
    required this.curve,
    required this.child,
  });

  final Object id;
  final int index;
  final Offset offset;
  final double fadeFrom;
  final MotionSpring spring;
  final Curve? curve;
  final Widget child;

  @override
  State<_AppearInBody> createState() => _AppearInBodyState();
}

class _AppearInBodyState extends State<_AppearInBody>
    with TickerProviderStateMixin {
  static const Animation<double> _settledAnimation =
      AlwaysStoppedAnimation<double>(1.0);

  AnimationController? _controller;
  Curve? _springCurve;
  Timer? _delayTimer;
  AppearScopeData? _scope;
  int? _claimedSession;
  bool _claimedOnce = false;
  bool _animate = false;

  Curve get _effectiveCurve =>
      widget.curve ?? (_springCurve ??= SpringCurve(spring: widget.spring));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final scope = AppearScope.maybeOf(context);
    _scope = scope;
    if (scope == null) {
      if (!_claimedOnce) {
        _claimedOnce = true;
        _start(animate: true, order: widget.index);
      }
      return;
    }
    final session = scope.session;
    if (_claimedSession != session) {
      _claimedSession = session;
      final claim = scope.claim(widget.id);
      _start(animate: claim.animate, order: claim.order);
    }
  }

  @override
  void didUpdateWidget(_AppearInBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.id != oldWidget.id) {
      // The sliver reused this State for a different item (e.g. a card was
      // removed). Do not replay the entrance; remember the new id so it will
      // not animate if it is rebuilt later in this session.
      final scope = _scope;
      if (scope != null && _claimedSession == scope.session) {
        scope.markSeen(widget.id);
        _finishImmediately();
      }
    }
    if (widget.spring != oldWidget.spring || widget.curve != oldWidget.curve) {
      _springCurve = null;
    }
  }

  void _ensureController() {
    if (_controller != null) return;
    final spring = widget.spring;
    _controller = AnimationController(
      vsync: this,
      duration: MotionClock.scale(spring.duration),
      value: 0.0,
    );
  }

  void _start({required bool animate, required int order}) {
    _delayTimer?.cancel();
    _delayTimer = null;
    if (!animate) {
      _animate = false;
      return;
    }
    _animate = true;
    _ensureController();
    _controller!.value = 0.0;
    final stagger = _scope?.stagger ?? Duration.zero;
    final delay = MotionClock.scale(stagger * order);
    if (delay <= Duration.zero) {
      _controller!.forward(from: 0.0);
    } else {
      _delayTimer = Timer(delay, () {
        if (!mounted || !_animate) return;
        _controller?.forward(from: 0.0);
      });
    }
  }

  void _finishImmediately() {
    _delayTimer?.cancel();
    _delayTimer = null;
    _animate = false;
    final controller = _controller;
    if (controller != null) {
      controller
        ..stop()
        ..value = 1.0;
    }
  }

  @override
  void dispose() {
    _delayTimer?.cancel();
    _controller?.dispose();
    super.dispose();
  }

  Widget _buildFrame(Widget child, double t) {
    final clamped = t.clamp(0.0, 1.0);
    final opacity = widget.fadeFrom + (1.0 - widget.fadeFrom) * clamped;
    final translation = Offset(
      widget.offset.dx * (1.0 - clamped),
      widget.offset.dy * (1.0 - clamped),
    );
    return Opacity(
      opacity: opacity.clamp(0.0, 1.0),
      child: Transform.translate(offset: translation, child: child),
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    if (!_animate || controller == null) {
      // Static wrapper: the same Opacity/Transform widget shape as the
      // animating branch, so a later session refresh never remounts [child].
      return AnimatedBuilder(
        animation: _settledAnimation,
        child: widget.child,
        builder: (context, child) => _buildFrame(child!, 1.0),
      );
    }
    final curve = _effectiveCurve;
    return AnimatedBuilder(
      animation: controller,
      child: widget.child,
      builder: (context, child) {
        return _buildFrame(child!, curve.transform(controller.value));
      },
    );
  }
}
