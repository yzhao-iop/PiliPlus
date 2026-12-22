import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

/// Defers UI updates that arrive while a route's transition animation is
/// running until the transition has settled.
///
/// Rebuilding a freshly pushed page from asynchronous data in the middle of
/// its push/pop animation forces new layout, image decodes and glass passes
/// into the animation frames. The same updates applied one frame after the
/// animation finishes produce the same final screen without that work; while
/// the transition runs the page keeps its loading skeleton, exactly as it
/// does before the responses arrive.
///
/// A gate is registered per video route tag by the page that owns the route;
/// controllers look it up through [RouteUpdateGate.of] and fall back to
/// running updates immediately when no gate is registered (tests, other
/// hosts).
class RouteUpdateGate {
  RouteUpdateGate();

  static final Map<String, RouteUpdateGate> _byTag = {};

  /// Registers [gate] for [tag], replacing any previous registration.
  static void register(Object tag, RouteUpdateGate gate) {
    _byTag[tag.toString()] = gate;
  }

  /// Removes [gate] for [tag] when it is still the registered one.
  static void unregister(Object tag, RouteUpdateGate gate) {
    final key = tag.toString();
    if (identical(_byTag[key], gate)) {
      _byTag.remove(key);
    }
  }

  /// The gate registered for [tag], or null when there is none.
  static RouteUpdateGate? of(Object tag) => _byTag[tag.toString()];

  /// Runs [action] immediately when no transition is running, otherwise
  /// queues it to run with the other queued updates after the transition.
  static void runFor(Object tag, VoidCallback action) {
    final gate = of(tag);
    if (gate != null) {
      gate.run(action);
    } else {
      action();
    }
  }

  ModalRoute<dynamic>? _route;
  Animation<double>? _primary;
  Animation<double>? _secondary;
  final List<VoidCallback> _pending = [];
  bool _flushScheduled = false;
  bool _disposed = false;

  /// Whether the route this gate is bound to is currently animating a
  /// transition (its own push/pop or being covered/revealed).
  bool get isTransitioning =>
      !_disposed &&
      ((_primary?.isAnimating ?? false) || (_secondary?.isAnimating ?? false));

  /// Number of updates waiting for the transition to settle.
  int get pendingCount => _pending.length;

  /// Binds the gate to [route]'s animations. Re-binding the same route is a
  /// no-op; binding a new route detaches the previous animations.
  void bind(ModalRoute<dynamic>? route) {
    if (_disposed || identical(route, _route)) return;
    _route = route;
    _attach(route?.animation, route?.secondaryAnimation);
  }

  /// Animation-only binding for hosts and tests without a [ModalRoute].
  @visibleForTesting
  void bindAnimations(
    Animation<double>? primary,
    Animation<double>? secondary,
  ) {
    if (_disposed) return;
    _route = null;
    _attach(primary, secondary);
  }

  void _attach(
    Animation<double>? primary,
    Animation<double>? secondary,
  ) {
    _primary?.removeStatusListener(_onStatus);
    _secondary?.removeStatusListener(_onStatus);
    _primary = primary;
    _secondary = secondary;
    _primary?.addStatusListener(_onStatus);
    _secondary?.addStatusListener(_onStatus);
    if (!isTransitioning && _pending.isNotEmpty) {
      _scheduleFlush();
    }
  }

  /// Runs [action] now when the transition is not running; otherwise queues
  /// it to run after the transition settles.
  void run(VoidCallback action) {
    if (_disposed) return;
    if (!isTransitioning) {
      action();
      return;
    }
    _pending.add(action);
  }

  void _onStatus(AnimationStatus status) {
    if (status == AnimationStatus.dismissed &&
        _primary?.status == AnimationStatus.dismissed) {
      // The route is leaving; its controllers are about to be disposed and
      // must not push late UI updates into a page that is on its way out.
      _pending.clear();
      return;
    }
    if (!isTransitioning) {
      _scheduleFlush();
    }
  }

  void _scheduleFlush() {
    if (_flushScheduled || _disposed || _pending.isEmpty) return;
    _flushScheduled = true;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      _flushScheduled = false;
      _flush();
    });
  }

  void _flush() {
    if (_disposed || isTransitioning || _pending.isEmpty) return;
    final actions = List<VoidCallback>.of(_pending);
    _pending.clear();
    for (final action in actions) {
      action();
    }
  }

  /// Drops queued updates and detaches from the route animations.
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _pending.clear();
    _primary?.removeStatusListener(_onStatus);
    _secondary?.removeStatusListener(_onStatus);
    _primary = null;
    _secondary = null;
    _route = null;
  }
}
