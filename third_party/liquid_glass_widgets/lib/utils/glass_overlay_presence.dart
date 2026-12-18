import 'package:flutter/widgets.dart';

/// Tracks how many liquid-glass overlay portals (menus, popovers) are mounted
/// right now.
///
/// A route that always intercepts back presses — the main shell switches tabs
/// or leaves the app — must not also act when a menu or popover vetoed the
/// pop and started closing: the overlay is the one handling that back press.
/// [hasOverlay] stays true for the whole closing morph because the portal only
/// unmounts the overlay once the exit animation settles.
abstract final class GlassOverlayPresence {
  GlassOverlayPresence._();

  static final Set<Object> _mounted = <Object>{};

  /// Whether at least one glass menu or popover is currently mounted.
  static bool get hasOverlay => _mounted.isNotEmpty;

  static void _attach(Object token) => _mounted.add(token);

  static void _detach(Object token) => _mounted.remove(token);
}

/// Registers its subtree with [GlassOverlayPresence] for as long as it is in
/// the tree. Package-internal: wrapped around every menu and popover portal
/// child.
class GlassOverlayPresenceScope extends StatefulWidget {
  /// Wraps the overlay [child] that should count as present while mounted.
  const GlassOverlayPresenceScope({super.key, required this.child});

  /// The overlay subtree.
  final Widget child;

  @override
  State<GlassOverlayPresenceScope> createState() =>
      _GlassOverlayPresenceScopeState();
}

class _GlassOverlayPresenceScopeState extends State<GlassOverlayPresenceScope> {
  final Object _token = Object();

  @override
  void initState() {
    super.initState();
    GlassOverlayPresence._attach(_token);
  }

  @override
  void dispose() {
    GlassOverlayPresence._detach(_token);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
