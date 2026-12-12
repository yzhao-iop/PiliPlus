import 'package:PiliPlus/common/widgets/glass_surface.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:material_ui/material_ui.dart';

/// Drop-in replacement for [PopupMenuButton] that opens the reference
/// package's glass menu while the effect is on.
///
/// Call sites keep their [itemBuilder]; the adapter reads each
/// [PopupMenuItem]'s text and icon so the whole app's menus follow one
/// implementation and one tuning point. With the effect off the original
/// [PopupMenuButton] renders unchanged.
class GlassPopupMenuButton<T> extends StatelessWidget {
  const GlassPopupMenuButton({
    super.key,
    required this.itemBuilder,
    this.initialValue,
    this.onSelected,
    this.tooltip,
    this.icon,
    this.iconSize,
    this.iconColor,
    this.child,
    this.padding,
    this.requestFocus = false,
    this.color,
    this.position,
    this.borderRadius,
    this.enabled = true,
  });

  final PopupMenuItemBuilder<T> itemBuilder;
  final T? initialValue;
  final PopupMenuItemSelected<T>? onSelected;
  final String? tooltip;
  final Widget? icon;
  final double? iconSize;
  final Color? iconColor;
  final Widget? child;
  final EdgeInsetsGeometry? padding;
  final bool requestFocus;
  final Color? color;
  final PopupMenuPosition? position;
  final BorderRadius? borderRadius;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: GlassEffect.revision,
      builder: (context, _, _) {
        if (!GlassEffect.isActive) {
          return PopupMenuButton<T>(
            itemBuilder: itemBuilder,
            initialValue: initialValue,
            onSelected: onSelected,
            tooltip: tooltip,
            icon: icon,
            iconSize: iconSize,
            iconColor: iconColor,
            child: child,
            padding: padding ?? const EdgeInsets.all(8),
            requestFocus: requestFocus,
            color: color,
            position: position,
            borderRadius: borderRadius,
            enabled: enabled,
          );
        }
        final trigger = _buildTrigger(context);
        if (!enabled) {
          return Opacity(opacity: 0.5, child: trigger);
        }
        final items = buildGlassMenuItems<T>(
          context,
          itemBuilder(context),
          initialValue: initialValue,
          onSelected: (value) => onSelected?.call(value),
        );
        final menu = GlassMenu(
          trigger: trigger,
          semanticLabel: tooltip ?? '菜单',
          autoAdjustToScreen: true,
          menuPadding: const EdgeInsets.all(12),
          menuWidth: glassMenuWidth(context, items),
          menuBorderRadius: GlassRadii.platter,
          settings: glassOverlaySettings(context),
          quality: GlassQuality.standard,
          morphSpeed: MorphSpeed.fast,
          items: items,
        );
        if (tooltip == null) {
          return menu;
        }
        return Tooltip(message: tooltip!, child: menu);
      },
    );
  }

  Widget _buildTrigger(BuildContext context) {
    final child = this.child;
    if (child != null) {
      // Keep the call site's trigger size; the transparent box makes the
      // whole trigger hit-testable for GlassMenu's deferToChild detector.
      return ColoredBox(color: Colors.transparent, child: child);
    }
    final colorScheme = Theme.of(context).colorScheme;
    return SizedBox(
      width: 48,
      height: 48,
      child: ColoredBox(
        color: Colors.transparent,
        child: Center(
          child: IconTheme.merge(
            data: IconThemeData(
              size: iconSize,
              color: iconColor ?? colorScheme.outline,
            ),
            child: icon ?? Icon(Icons.adaptive.more),
          ),
        ),
      ),
    );
  }
}

/// Converts Material [PopupMenuEntry] rows into glass menu rows.
///
/// Shared by [GlassPopupMenuButton] and `PopupListTile` so every menu in the
/// app is built the same way. Dividers must become [GlassMenuDivider], not a
/// bare [Divider]: the menu's slide-to-select hit test sizes every row from a
/// height table that only understands [GlassMenuItem]/[GlassMenuDivider]/
/// [GlassMenuLabel] and otherwise assumes 44. A bare divider renders ~11, so
/// every item after it would be unresponsive on its label and only react a
/// row lower.
List<Widget> buildGlassMenuItems<T>(
  BuildContext context,
  List<PopupMenuEntry<T>> entries, {
  T? initialValue,
  required void Function(T value) onSelected,
}) {
  final dividerColor = Theme.of(context).dividerColor.withValues(alpha: .12);
  final items = <Widget>[];
  for (final entry in entries) {
    if (entry is PopupMenuDivider) {
      items.add(
        GlassMenuDivider(
          height: entry.height.clamp(8.0, 12.0),
          color: dividerColor,
          indent: 12,
        ),
      );
    } else if (entry is PopupMenuItem<T>) {
      items.add(_glassItem(entry, initialValue, onSelected));
    }
  }
  return items;
}

/// Fits the glass platter to the widest label instead of the package's fixed
/// 250dp, which leaves a short Chinese menu looking like an empty second
/// column. Mirrors the package's own row measurement (24 list padding + 32
/// item padding + icon slot + trailing slot), clamped to the range where a
/// context menu still reads as one.
double glassMenuWidth(BuildContext context, List<Widget> items) {
  const listPadding = 24.0;
  const itemPadding = 32.0;
  final textScaler = MediaQuery.textScalerOf(context);
  final textDirection = Directionality.of(context);
  final baseStyle = DefaultTextStyle.of(context).style;
  final boldText = MediaQuery.boldTextOf(context);
  var widest = 0.0;
  for (final item in items) {
    if (item is! GlassMenuItem) {
      continue;
    }
    final rawStyle = item.titleStyle;
    var style = rawStyle == null
        ? baseStyle
        : (rawStyle.inherit ? baseStyle.merge(rawStyle) : rawStyle);
    if (boldText) {
      style = style.merge(const TextStyle(fontWeight: FontWeight.bold));
    }
    final painter = TextPainter(
      text: TextSpan(text: item.title, style: style),
      textDirection: textDirection,
      textScaler: textScaler,
      maxLines: 1,
    )..layout();
    final icon = item.icon;
    final leading = icon == null
        ? 0.0
        : (icon is Icon && icon.size != null ? icon.size! : item.iconSize) +
              12.0;
    final trailing = item.trailing;
    final trailingWidth = trailing == null
        ? 0.0
        : (trailing is Icon ? trailing.size ?? 24.0 : 24.0);
    final width =
        painter.width + listPadding + itemPadding + leading + trailingWidth;
    painter.dispose();
    if (width > widest) {
      widest = width;
    }
  }
  return widest.clamp(180.0, 320.0);
}

Widget _glassItem<T>(
  PopupMenuItem<T> entry,
  T? initialValue,
  void Function(T value) onSelected,
) {
  final value = entry.value;
  final selected = value != null && value == initialValue;
  // The row's own selection tint is too faint to read at a glance on a small
  // Chinese label, and Material's menu marked the current value too, so the
  // current row carries the check the reference menus use.
  final checked =
      selected || (entry is CheckedPopupMenuItem<T> && entry.checked);
  return GlassMenuItem(
    title: _textOf(entry.child) ?? '',
    icon: _iconOf(entry.child),
    iconSize: 17,
    height: 44,
    titleStyle: const TextStyle(fontSize: 14),
    enabled: entry.enabled,
    isSelected: selected,
    semanticsSelected: initialValue == null ? null : selected,
    trailing: checked ? const Icon(Icons.check, size: 18) : null,
    onTap: () {
      if (!entry.enabled) {
        return;
      }
      entry.onTap?.call();
      if (value != null) {
        onSelected(value);
      }
    },
  );
}

/// Pulls the first visible text out of a menu item's child so a Material
/// [PopupMenuItem] can be rebuilt as a [GlassMenuItem].
String? _textOf(Widget? widget) {
  if (widget == null) {
    return null;
  }
  if (widget is Text) {
    return widget.data ?? widget.textSpan?.toPlainText();
  }
  if (widget is RichText) {
    return widget.text.toPlainText();
  }
  if (widget is Padding) {
    return _textOf(widget.child);
  }
  if (widget is Center) {
    return _textOf(widget.child);
  }
  if (widget is Align) {
    return _textOf(widget.child);
  }
  if (widget is Expanded) {
    return _textOf(widget.child);
  }
  if (widget is Flexible) {
    return _textOf(widget.child);
  }
  if (widget is ConstrainedBox) {
    return _textOf(widget.child);
  }
  if (widget is DefaultTextStyle) {
    return _textOf(widget.child);
  }
  if (widget is IconTheme) {
    return _textOf(widget.child);
  }
  if (widget is Row) {
    return _firstText(widget.children);
  }
  if (widget is Column) {
    return _firstText(widget.children);
  }
  if (widget is Wrap) {
    return _firstText(widget.children);
  }
  return null;
}

String? _firstText(List<Widget> children) {
  for (final child in children) {
    final text = _textOf(child);
    if (text != null && text.isNotEmpty) {
      return text;
    }
  }
  return null;
}

/// Pulls the leading icon out of a menu item's child and scales it down to
/// the menu's icon slot.
Widget? _iconOf(Widget? widget) {
  if (widget == null) {
    return null;
  }
  if (widget is Icon) {
    return Icon(widget.icon, size: 17, color: widget.color);
  }
  if (widget is Padding) {
    return _iconOf(widget.child);
  }
  if (widget is Center) {
    return _iconOf(widget.child);
  }
  if (widget is Align) {
    return _iconOf(widget.child);
  }
  if (widget is Expanded) {
    return _iconOf(widget.child);
  }
  if (widget is Flexible) {
    return _iconOf(widget.child);
  }
  if (widget is IconTheme) {
    return _iconOf(widget.child);
  }
  if (widget is Row) {
    return _firstIcon(widget.children);
  }
  if (widget is Column) {
    return _firstIcon(widget.children);
  }
  return null;
}

Widget? _firstIcon(List<Widget> children) {
  for (final child in children) {
    final icon = _iconOf(child);
    if (icon != null) {
      return icon;
    }
  }
  return null;
}
