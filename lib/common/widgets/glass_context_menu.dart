import 'package:PiliPlus/common/widgets/glass_surface.dart';
import 'package:PiliPlus/common/widgets/glass_typography.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:material_ui/material_ui.dart';

/// One row of an app context menu.
///
/// A call site describes its menu once and [showAppContextMenu] renders it
/// either as the package's glass platter or as a Material popup, so the two
/// paths cannot drift apart.
class AppContextMenuItem {
  const AppContextMenuItem(
    this.label, {
    this.icon,
    this.leading,
    this.onPressed,
    this.isDestructive = false,
    this.enabled = true,
    this.isSelected = false,
  });

  final String label;
  final IconData? icon;

  /// A widget drawn in the icon column, for a leading that is not a glyph: the
  /// coloured dot a segment menu uses to mark its type. Takes precedence over
  /// [icon].
  final Widget? leading;
  final VoidCallback? onPressed;

  /// Draws the row in red, for actions that remove or report something.
  final bool isDestructive;
  final bool enabled;

  /// Marks the row holding the current value, shown with a checkmark.
  final bool isSelected;
}

/// A zero-size anchor at a touch point, for menus that open where the finger
/// landed rather than out of a widget.
Rect contextMenuAnchor(Offset position) =>
    Rect.fromCenter(center: position, width: 1, height: 1);

/// The on-screen box of the widget [context] belongs to, for menus that open
/// out of a row or a button rather than at a touch point.
Rect contextMenuRectOf(BuildContext context) {
  final object = context.findRenderObject();
  if (object is RenderBox && object.hasSize) {
    return object.localToGlobal(Offset.zero) & object.size;
  }
  final size = MediaQuery.sizeOf(context);
  return Rect.fromCenter(center: size.center(Offset.zero), width: 1, height: 1);
}

/// Shows [items] as the anchored glass menu while the effect is on, and calls
/// [fallback] while it is off.
///
/// For menus that used to be centered dialogs: glass mode gets the morph out
/// of the pressed row, and MD3 keeps the dialog it always had.
void showAnchoredMenuOr({
  required BuildContext context,
  required Rect targetRect,
  required List<AppContextMenuItem> items,
  required VoidCallback fallback,
}) {
  if (GlassEffect.isActive) {
    showAppContextMenu(context: context, targetRect: targetRect, items: items);
  } else {
    fallback();
  }
}

/// Shows [items] anchored at [targetRect].
///
/// With the effect on this is the package's context menu: a glass platter that
/// morphs out of [targetRect] and dismisses itself when a row is tapped. With
/// it off the same items go to Material's [showMenu].
///
/// Every row is a [GlassContextMenuAction] of the default 42 height: the
/// platter's own height is computed as `rows × 42`, so a row of another height
/// or a bare divider would leave the morph and the hit area out of step.
Future<void> showAppContextMenu({
  required BuildContext context,
  required Rect targetRect,
  required List<AppContextMenuItem> items,
}) async {
  if (items.isEmpty) return;
  if (!GlassEffect.isActive) {
    await showMenu<void>(
      context: context,
      position: RelativeRect.fromLTRB(
        targetRect.left,
        targetRect.top,
        targetRect.left,
        0,
      ),
      items: [
        for (final item in items)
          PopupMenuItem<void>(
            height: 42,
            enabled: item.enabled,
            onTap: item.onPressed,
            child: Row(
              children: [
                Expanded(
                  child: Text(item.label, style: const TextStyle(fontSize: 14)),
                ),
                if (item.isSelected) const Icon(Icons.check, size: 18),
              ],
            ),
          ),
      ],
    );
    return;
  }
  await showGlassContextMenu<void>(
    context: context,
    targetRect: targetRect,
    // The platter adds no haptics of its own: the row tap's selection click
    // landed right after the long press's system feedback and read as one
    // quick double vibration, while the glass-off showMenu path vibrates on
    // neither. This flag silences the glide ticks; each row silences its tap.
    enableHaptics: false,
    menuWidth: _menuWidth(context, items),
    borderRadius: GlassRadii.platter,
    rowBorderRadius: GlassOverlayMetrics.rowRadius,
    settings: glassOverlaySettings(context),
    quality: GlassQuality.standard,
    actions: [
      for (final item in items)
        GlassContextMenuAction(
          enabled: item.enabled,
          enableHaptics: false,
          isDestructive: item.isDestructive,
          height: GlassOverlayMetrics.rowHeight,
          icon: item.isSelected
              ? const Icon(Icons.check, size: GlassOverlayMetrics.checkSize)
              : item.leading ??
                    (item.icon == null
                        ? null
                        : Icon(item.icon, size: GlassOverlayMetrics.iconSize)),
          onPressed: item.onPressed,
          child: Text(
            item.label,
            style: GlassTypography.primary(
              context,
              const TextStyle(fontSize: GlassOverlayMetrics.titleSize),
            ),
          ),
        ),
    ],
  );
}

/// The platter's width, so a short menu stays compact and a long label is not
/// ellipsised. 56 is the platter's own horizontal insets (12 + 16 a side) and
/// 36 the icon column plus its gap. Measured at the row's own label size, or
/// the fitted width comes out short and every row ellipsises. The fitted
/// range is the one a settings menu uses, so a context menu and a settings
/// menu opened side by side are one control at two places.
double _menuWidth(BuildContext context, List<AppContextMenuItem> items) {
  final painter = TextPainter(
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
  );
  // The rows render with the glass label weight, so the fitted width has to
  // be measured with it too; a w400 measurement comes out narrow and every
  // row ellipsises once the real w500 label is painted.
  final labelStyle = GlassTypography.primary(
    context,
    const TextStyle(fontSize: GlassOverlayMetrics.titleSize),
  );
  var widest = 0.0;
  for (final item in items) {
    painter.text = TextSpan(text: item.label, style: labelStyle);
    painter.layout();
    if (painter.width > widest) widest = painter.width;
  }
  painter.dispose();
  final icon =
      items.any(
        (item) => item.icon != null || item.leading != null || item.isSelected,
      )
      ? 36.0
      : 0.0;
  return (widest + icon + 56).clamp(180.0, 320.0);
}
