import 'package:flutter/widgets.dart';

/// One-shot hand-off from a dismissing glass surface to the overlay that
/// replaces it.
///
/// A context-menu row pops its route before calling the row's action. When
/// that action synchronously opens another glass overlay (for example the
/// blacklist confirmation dialog), the old route would otherwise keep
/// animating a second glass layer underneath the new one. Offering the tapped
/// row's rect here lets the new overlay morph out of that exact rect and
/// immediately remove the old route instead of playing two animations.
class GlassMorphHandoff {
  GlassMorphHandoff._();

  static Rect? _rect;
  static Route<dynamic>? _sourceRoute;
  static int _token = 0;
  static int _claimedToken = 0;
  static int _offeredAt = 0;

  /// Announces a source rect for the next synchronous overlay push.
  ///
  /// Returns a token the caller passes to [releaseIfPending] after invoking
  /// its action, so an unclaimed offer never leaks into a later dialog.
  static int offer(Rect rect, {Route<dynamic>? sourceRoute}) {
    assert(rect.width > 0 && rect.height > 0);
    _rect = rect;
    _sourceRoute = sourceRoute;
    _token++;
    _offeredAt = DateTime.now().microsecondsSinceEpoch;
    return _token;
  }

  /// Consumes the pending offer, if it is still fresh, returning its rect.
  ///
  /// The matching source route (if any) is exposed through [claimedSourceRoute]
  /// so the new overlay can remove it once it has been pushed.
  static Rect? take() {
    final rect = _rect;
    if (rect == null) return null;
    final age = DateTime.now().microsecondsSinceEpoch - _offeredAt;
    if (age > 600000) {
      _rect = null;
      _sourceRoute = null;
      return null;
    }
    _rect = null;
    _claimedToken = _token;
    _claimedSource = _sourceRoute;
    _sourceRoute = null;
    return rect;
  }

  static Route<dynamic>? _claimedSource;

  /// The route that offered the rect returned by the most recent [take].
  static Route<dynamic>? get claimedSourceRoute => _claimedSource;

  /// Clears the claimed source route once the new overlay has handled it.
  static void clearClaimedSource() {
    _claimedSource = null;
  }

  /// Whether the offer identified by [token] was consumed by an overlay.
  static bool claimedSince(int token) =>
      _claimedToken >= token && _token == token;

  /// Drops the offer if nobody consumed it, leaving claimed offers untouched.
  static void releaseIfPending(int token) {
    if (_token == token && _claimedToken != token) {
      _rect = null;
      _sourceRoute = null;
    }
  }

  /// Drops any stale offer and claimed route, for tests and diagnostics.
  @visibleForTesting
  static void reset() {
    _rect = null;
    _sourceRoute = null;
    _claimedSource = null;
    _token = 0;
    _claimedToken = 0;
    _offeredAt = 0;
  }
}
