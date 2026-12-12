import 'package:PiliPlus/common/widgets/glass_surface.dart';
import 'package:material_ui/material_ui.dart';

/// The row a menu option turns into while the glass effect is on.
///
/// Menus all over the app are built from `DialogOption`, so the choice rows of
/// a `GlassSimpleDialog` are unified here instead of at every call site: the
/// same 44dp height, 24 radius, 16/8 padding and 0.98 press squash as a
/// `GlassMenuItem`. The container supplies the inset (`GlassDialogBody` pads
/// 12, a platter 0), so the label lines up with a `SettingOverlayRow` in the
/// same container instead of carrying an inset of its own.
class GlassOptionRow extends StatefulWidget {
  const GlassOptionRow({super.key, this.onPressed, this.child});

  final VoidCallback? onPressed;

  final Widget? child;

  @override
  State<GlassOptionRow> createState() => _GlassOptionRowState();
}

class _GlassOptionRowState extends State<GlassOptionRow> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed != value) {
      setState(() => _pressed = value);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    // Same washes the package's menu items use.
    final pressWash = isDark ? const Color(0x26FFFFFF) : const Color(0x14000000);
    final enabled = widget.onPressed != null;
    return Opacity(
      opacity: enabled ? 1.0 : .4,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: enabled ? (_) => _setPressed(true) : null,
        onTapUp: enabled ? (_) => _setPressed(false) : null,
        onTapCancel: enabled ? () => _setPressed(false) : null,
        onTap: widget.onPressed,
        child: AnimatedScale(
          scale: _pressed ? GlassOverlayMetrics.pressScale : 1.0,
          duration: GlassOverlayMetrics.pressDuration,
          curve: Curves.easeOutCubic,
          child: AnimatedContainer(
            duration: _pressed
                ? Duration.zero
                : GlassOverlayMetrics.pressDuration,
            curve: Curves.easeOutCubic,
            constraints: const BoxConstraints(
              minHeight: GlassOverlayMetrics.rowHeight,
            ),
            padding: GlassOverlayMetrics.rowPadding,
            decoration: BoxDecoration(
              color: _pressed ? pressWash : Colors.transparent,
              borderRadius: BorderRadius.circular(GlassOverlayMetrics.rowRadius),
            ),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: widget.child,
            ),
          ),
        ),
      ),
    );
  }
}
