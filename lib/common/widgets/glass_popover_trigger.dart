import 'dart:math' as math;

import 'package:PiliPlus/common/widgets/glass_surface.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:material_ui/material_ui.dart' hide StatefulBuilder;

/// A control that expands [contentBuilder] out of itself when the glass effect
/// is on, and runs [onPressed] when it is off.
///
/// The settings rows have always opened their controls this way through
/// `popoverBuilder`; this is the same arrangement for a button that lives
/// somewhere else in the app, such as a FAB or an action in a player header.
/// The trigger is emptied while the card is out, so the card reads as the
/// trigger unfolding rather than a second control appearing over it.
class GlassPopoverTrigger extends StatefulWidget {
  const GlassPopoverTrigger({
    super.key,
    required this.builder,
    required this.contentBuilder,
    this.onPressed,
    this.canOpen,
    this.onBlocked,
    this.onOpen,
    this.onClose,
    this.width,
    this.height,
  });

  /// Builds the control that stays on the page; [toggle] opens or closes the
  /// card, and runs [onPressed] instead when the glass effect is off.
  final Widget Function(BuildContext context, VoidCallback toggle) builder;

  /// Builds the card; [close] dismisses it, e.g. after a value is committed.
  final Widget Function(BuildContext context, VoidCallback close)
      contentBuilder;

  /// The plain, unanchored action used when the glass effect is off.
  final VoidCallback? onPressed;

  /// Whether the card may open right now, e.g. a video whose uploader turned
  /// danmaku off.
  final bool Function()? canOpen;

  /// Runs instead of opening when [canOpen] says no, so the trigger can
  /// explain itself.
  final VoidCallback? onBlocked;

  /// Fires when the card starts to open, e.g. to pause a video under it.
  final VoidCallback? onOpen;

  /// Fires when a close starts, however it was triggered.
  final VoidCallback? onClose;

  /// The card's width, clamped to the screen; defaults to the popover width.
  final double? width;

  /// A fixed card height; null fits the content.
  final double? height;

  @override
  State<GlassPopoverTrigger> createState() => _GlassPopoverTriggerState();
}

class _GlassPopoverTriggerState extends State<GlassPopoverTrigger>
    implements PopEntry<Object> {
  final _controller = GlassPopoverController();
  ModalRoute<dynamic>? _route;
  Widget? _cachedBuild;

  @override
  late final ValueNotifier<bool> canPopNotifier = ValueNotifier<bool>(true);

  @override
  void didUpdateWidget(GlassPopoverTrigger oldWidget) {
    super.didUpdateWidget(oldWidget);
    // The parent rebuilt this trigger (new builder, size, content, ...):
    // discard the memoized subtree so the new configuration takes effect.
    _cachedBuild = null;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (!identical(route, _route)) {
      _cachedBuild = null;
      _route?.unregisterPopEntry(this);
      _route = route?..registerPopEntry(this);
    }
  }

  @override
  void onPopInvoked(bool didPop) {
    if (!didPop) _controller.close();
  }

  @override
  void onPopInvokedWithResult(bool didPop, Object? result) {
    if (!didPop) _controller.close();
  }

  @override
  void dispose() {
    _route?.unregisterPopEntry(this);
    canPopNotifier.dispose();
    super.dispose();
  }

  void _toggle() {
    if (!_controller.isOpen && widget.canOpen?.call() == false) {
      widget.onBlocked?.call();
      return;
    }
    // toggle() reverses a close that is still running, as a tap on the
    // trigger does; open()/close() would drop that tap instead.
    _controller.toggle();
  }

  @override
  Widget build(BuildContext context) {
    // ModalRoute.of in didChangeDependencies also fires when this route stops
    // or becomes current, which would otherwise rebuild every trigger on the
    // page at the first frame of a route transition. The built subtree does
    // not depend on that status (GlassOpticsBuilder handles optics changes),
    // so reuse the same widget instance and let the element skip the rebuild.
    final cached = _cachedBuild;
    if (cached != null) return cached;
    return _cachedBuild = GlassOpticsBuilder(
      builder: (context) {
        final active = GlassEffect.isActive;
        final onPressed = widget.onPressed;
        final trigger = widget.builder(
          context,
          active ? _toggle : (onPressed ?? () {}),
        );
        if (!active) {
          return trigger;
        }
        final width = math.min(
          widget.width ?? GlassOverlayMetrics.popoverWidth,
          MediaQuery.sizeOf(context).width - 24,
        );
        // A card that carries a text field stays above the keyboard inside
        // GlassPopover, which clamps its effective height against the live
        // view inset. Keeping that clamp out of this widget means the keyboard
        // animation never rebuilds the trigger or refreshes the popover's
        // cached content frame by frame.
        return GlassPopover(
          triggerBuilder: (context, _) => trigger,
          controller: _controller,
          contentBuilder: widget.contentBuilder,
          popoverWidth: width,
          popoverHeight: widget.height,
          popoverBorderRadius: GlassRadii.platter,
          settings: glassOverlaySettings(context),
          quality: GlassEffect.quality,
          morphSpeed: MorphSpeed.fast,
          blurRampDuration: Duration.zero,
          onOpen: () {
            canPopNotifier.value = false;
            widget.onOpen?.call();
          },
          onClose: () {
            canPopNotifier.value = true;
            widget.onClose?.call();
          },
        );
      },
    );
  }
}
