import 'package:PiliPlus/common/widgets/glass_surface.dart';
import 'package:PiliPlus/common/widgets/glass_typography.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:material_ui/material_ui.dart';

/// Drop-in replacement for [PopupMenuButton] that opens the reference
/// package's glass menu while the effect is on.
///
/// Call sites keep their [itemBuilder]; the adapter reads each
/// [PopupMenuItem]'s text and icon so the whole app's menus follow one
/// implementation and one tuning point. With the effect off the original
/// [PopupMenuButton] renders unchanged.
class GlassPopupMenuButton<T> extends StatefulWidget {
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
  State<GlassPopupMenuButton<T>> createState() =>
      _GlassPopupMenuButtonState<T>();
}

class _GlassPopupMenuButtonState<T> extends State<GlassPopupMenuButton<T>>
    implements PopEntry<Object> {
  final _menuController = GlassMenuController();
  ModalRoute<dynamic>? _route;
  Widget? _cachedBuild;

  @override
  late final ValueNotifier<bool> canPopNotifier = ValueNotifier<bool>(true);

  @override
  void didUpdateWidget(GlassPopupMenuButton<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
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
    if (!didPop) _menuController.close();
  }

  @override
  void onPopInvokedWithResult(bool didPop, Object? result) {
    if (!didPop) _menuController.close();
  }

  @override
  void dispose() {
    _route?.unregisterPopEntry(this);
    canPopNotifier.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // didChangeDependencies fires whenever the enclosing route stops or
    // becomes current; the menu tree itself does not change then. Reusing the
    // memoized widget keeps every three-dot button on the page from
    // rebuilding its items and glass menu on the first transition frame.
    final cached = _cachedBuild;
    if (cached != null) return cached;
    final widget = this.widget;
    return _cachedBuild = GlassOpticsBuilder(
      builder: (context) {
        if (!GlassEffect.isActive) {
          if (!canPopNotifier.value) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) canPopNotifier.value = true;
            });
          }
          return PopupMenuButton<T>(
            itemBuilder: widget.itemBuilder,
            initialValue: widget.initialValue,
            onSelected: widget.onSelected,
            tooltip: widget.tooltip,
            icon: widget.icon,
            iconSize: widget.iconSize,
            iconColor: widget.iconColor,
            padding: widget.padding ?? const EdgeInsets.all(8),
            requestFocus: widget.requestFocus,
            color: widget.color,
            position: widget.position,
            borderRadius: widget.borderRadius,
            enabled: widget.enabled,
            child: widget.child,
          );
        }
        final trigger = _buildTrigger(context);
        if (!widget.enabled) {
          return Opacity(opacity: 0.5, child: trigger);
        }
        final layout = buildGlassMenu<T>(
          context,
          widget.itemBuilder(context),
          initialValue: widget.initialValue,
          onSelected: (value) => widget.onSelected?.call(value),
        );
        final menu = GlassMenu(
          trigger: trigger,
          controller: _menuController,
          onOpen: () {
            if (mounted) canPopNotifier.value = false;
          },
          onClose: () {
            if (mounted) canPopNotifier.value = true;
          },
          semanticLabel: widget.tooltip ?? '菜单',
          autoAdjustToScreen: true,
          menuPadding: GlassOverlayMetrics.platterPadding,
          menuWidth: layout.width,
          menuBorderRadius: GlassRadii.platter,
          settings: glassOverlaySettings(context),
          quality: GlassEffect.quality,
          morphSpeed: MorphSpeed.fast,
          items: layout.items,
        );
        if (widget.tooltip == null) {
          return menu;
        }
        return Tooltip(message: widget.tooltip!, child: menu);
      },
    );
  }

  Widget _buildTrigger(BuildContext context) {
    final child = widget.child;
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
              size: widget.iconSize,
              color: widget.iconColor ?? colorScheme.outline,
            ),
            child: widget.icon ?? Icon(Icons.adaptive.more),
          ),
        ),
      ),
    );
  }
}

/// A menu's rows together with the platter width they need.
///
/// The two cannot be computed apart: a label wider than the platter wraps to a
/// second line, and a wrapped row is taller, which the menu's height budget
/// reads from the row itself.
class GlassMenuLayout {
  const GlassMenuLayout({required this.items, required this.width});

  final List<Widget> items;
  final double width;
}

/// Measured widths of menu labels, keyed by text and the exact style, scaler
/// and direction used to measure it. Cards and buttons reuse a small set of
/// labels, and every [TextPainter.layout] shapes the text again; building the
/// visible rows of a list together (for example a related-video grid) would
/// otherwise re-measure the same labels once per row. Bounded so labels that
/// change every build cannot grow the cache without limit.
final Map<Object, double> _menuTextWidthCache = <Object, double>{};

/// Number of [TextPainter.layout] calls made while measuring menu labels.
@visibleForTesting
int glassMenuTextMeasureCount = 0;

/// Clears the text-width cache and resets [glassMenuTextMeasureCount].
@visibleForTesting
void resetGlassMenuTextMeasure() {
  _menuTextWidthCache.clear();
  glassMenuTextMeasureCount = 0;
}

/// Converts Material [PopupMenuEntry] rows into glass menu rows, sized to fit
/// the widest label.
///
/// Shared by [GlassPopupMenuButton] and `PopupListTile` so every menu in the
/// app is built the same way. Dividers must become [GlassMenuDivider], not a
/// bare [Divider]: the menu's slide-to-select hit test sizes every row from a
/// height table that only understands [GlassMenuItem]/[GlassMenuDivider]/
/// [GlassMenuLabel] and otherwise assumes 44. A bare divider renders ~11, so
/// every item after it would be unresponsive on its label and only react a
/// row lower.
///
/// The width is fitted rather than fixed, mirroring the package's own row
/// measurement (24 list padding + 32 item padding + icon slot + trailing
/// slot), clamped to the range where a context menu still reads as one. A
/// label that still does not fit at the cap wraps instead of being cut: a
/// settings menu shows the value the row is set to, so the whole label has to
/// stay readable.
GlassMenuLayout buildGlassMenu<T>(
  BuildContext context,
  List<PopupMenuEntry<T>> entries, {
  T? initialValue,
  required void Function(T value) onSelected,
}) {
  const listPadding = 24.0;
  const itemPadding = 32.0;
  final textScaler = MediaQuery.textScalerOf(context);
  final textDirection = Directionality.of(context);
  final boldText = MediaQuery.boldTextOf(context);
  // Rows render with the menu's title style, so measure with it too; the
  // inherited style is a different size and would under-fit every platter.
  var style = GlassTypography.primary(
    context,
    DefaultTextStyle.of(
      context,
    ).style.merge(const TextStyle(fontSize: GlassOverlayMetrics.titleSize)),
  );
  if (boldText) {
    style = style.merge(const TextStyle(fontWeight: FontWeight.bold));
  }
  final rowStyle = GlassTypography.primary(
    context,
    const TextStyle(fontSize: GlassOverlayMetrics.titleSize),
  );

  double measure(String text) {
    final key = (text, style, textScaler, textDirection);
    final cached = _menuTextWidthCache[key];
    if (cached != null) {
      return cached;
    }
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: textDirection,
      textScaler: textScaler,
      maxLines: 1,
    )..layout();
    final width = painter.width;
    painter.dispose();
    glassMenuTextMeasureCount++;
    if (_menuTextWidthCache.length >= 256) {
      _menuTextWidthCache.clear();
    }
    _menuTextWidthCache[key] = width;
    return width;
  }

  double slotsOf(PopupMenuItem<T> entry) {
    final leading = _iconOf(entry.child) == null
        ? 0.0
        : GlassOverlayMetrics.iconSize + GlassOverlayMetrics.iconGap;
    final value = entry.value;
    final checked =
        (value != null && value == initialValue) ||
        (entry is CheckedPopupMenuItem<T> && entry.checked);
    return leading + (checked ? GlassOverlayMetrics.checkSize : 0.0);
  }

  var widest = 0.0;
  for (final entry in entries) {
    if (entry is! PopupMenuItem<T>) {
      continue;
    }
    final natural =
        measure(_textOf(entry.child) ?? '') +
        listPadding +
        itemPadding +
        slotsOf(entry);
    if (natural > widest) {
      widest = natural;
    }
  }
  final width = widest.clamp(180.0, 320.0);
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
      items.add(
        _glassItem(
          entry,
          initialValue,
          onSelected,
          available: width - listPadding - itemPadding - slotsOf(entry),
          measure: measure,
          titleStyle: rowStyle,
        ),
      );
    }
  }
  return GlassMenuLayout(items: items, width: width);
}

Widget _glassItem<T>(
  PopupMenuItem<T> entry,
  T? initialValue,
  void Function(T value) onSelected, {
  required double available,
  required double Function(String text) measure,
  required TextStyle titleStyle,
}) {
  final value = entry.value;
  final selected = value != null && value == initialValue;
  // The row's own selection tint is too faint to read at a glance on a small
  // Chinese label, and Material's menu marked the current value too, so the
  // current row carries the check the reference menus use.
  final checked =
      selected || (entry is CheckedPopupMenuItem<T> && entry.checked);
  final title = _textOf(entry.child) ?? '';
  // A label wider than the platter wraps to two lines instead of being cut.
  // The menu measures every row from its own title and maxLines, so the
  // taller row is what its slide-to-select hit zones follow.
  final maxLines = measure(title) > available ? 2 : 1;
  return GlassMenuItem(
    title: title,
    icon: _iconOf(entry.child),
    iconSize: GlassOverlayMetrics.iconSize,
    height: maxLines == 1
        ? GlassOverlayMetrics.rowHeight
        : GlassOverlayMetrics.rowHeight + 16,
    maxLines: maxLines,
    titleStyle: titleStyle,
    enabled: entry.enabled,
    isSelected: selected,
    semanticsSelected: initialValue == null ? null : selected,
    trailing: checked
        ? const Icon(Icons.check, size: GlassOverlayMetrics.checkSize)
        : null,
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
    return Icon(
      widget.icon,
      size: GlassOverlayMetrics.iconSize,
      color: widget.color,
    );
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
