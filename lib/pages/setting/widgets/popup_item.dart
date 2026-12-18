import 'package:PiliPlus/common/motion/pressable_scale.dart';
import 'package:PiliPlus/common/widgets/flutter/list_tile.dart';
import 'package:PiliPlus/common/widgets/glass_popup_menu.dart';
import 'package:PiliPlus/common/widgets/glass_surface.dart';
import 'package:PiliPlus/models/common/enum_with_label.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:material_ui/material_ui.dart' hide ListTile;

typedef PopupMenuItemSelected<T> = void Function(
  T value,
  VoidCallback setState,
);

List<PopupMenuEntry<T>> enumItemBuilder<T extends EnumWithLabel>(
  Iterable<T> items,
) => items.map((e) => PopupMenuItem(value: e, child: Text(e.label))).toList();

enum DescPosType { subtitle, title, trailing }

class PopupListTile<T> extends StatefulWidget {
  const PopupListTile({
    super.key,
    this.dense,
    this.safeArea = true,
    this.enabled = true,
    this.leading,
    required this.title,
    this.descPosType = .subtitle,
    required this.value,
    required this.itemBuilder,
    required this.onSelected,
    this.titleStyle,
    this.descStyle,
  });

  final bool? dense;
  final bool safeArea;
  final bool enabled;
  final Widget? leading;
  final Widget title;

  final DescPosType descPosType;
  final ValueGetter<(T, String)> value;
  final PopupMenuItemBuilder<T> itemBuilder;
  final PopupMenuItemSelected<T> onSelected;
  final TextStyle? titleStyle;
  final TextStyle? descStyle;

  @override
  State<PopupListTile<T>> createState() => _PopupListTileState<T>();
}

class _PopupListTileState<T> extends State<PopupListTile<T>>
    implements PopEntry<Object> {
  final _key = PlatformUtils.isDesktop ? null : GlobalKey();
  final _menuController = GlassMenuController();
  ModalRoute<dynamic>? _route;

  @override
  late final ValueNotifier<bool> canPopNotifier = ValueNotifier<bool>(true);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (!identical(route, _route)) {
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

  /// Opens the same glass menu the rest of the app uses, so a settings row
  /// that picks a value no longer drops back to the opaque Material popup.
  void _showGlassMenu() {
    if (_menuController.isOpen) {
      return;
    }
    _menuController.open();
  }

  void _select(T newValue, T value) {
    if (!mounted) return;
    if (newValue == value) return;
    widget.onSelected(newValue, _refresh);
  }

  void _showButtonMenu(TapUpDetails details, T value) {
    final thisOffset = details.globalPosition - details.localPosition;
    final double dx;
    if (PlatformUtils.isDesktop) {
      dx = details.globalPosition.dx + 1;
    } else {
      final thisBox = context.findRenderObject();
      final titleBox = _key!.currentContext!.findRenderObject() as RenderBox;
      final titleOffset = titleBox.localToGlobal(.zero, ancestor: thisBox);
      dx = thisOffset.dx + titleOffset.dx;
    }
    showMenu<T>(
      context: context,
      position: RelativeRect.fromLTRB(dx, thisOffset.dy + 5, dx, 0),
      items: widget.itemBuilder(context),
      initialValue: value,
      requestFocus: false,
    ).then<void>((newValue) {
      if (newValue == null) return;
      _select(newValue, value);
    });
  }

  void _refresh() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (value, descStr) = widget.value();
    Widget title = KeyedSubtree(key: _key, child: widget.title);
    Widget? subtitle;
    Widget? trailing;
    final desc = Text(
      descStr,
      style: (widget.descStyle ?? theme.textTheme.labelMedium!).copyWith(
        color: widget.enabled
            ? theme.colorScheme.secondary
            : theme.disabledColor,
      ),
    );
    switch (widget.descPosType) {
      case DescPosType.subtitle:
        subtitle = desc;
      case DescPosType.title:
        title = Row(
          spacing: 12,
          mainAxisSize: .min,
          children: [title, desc],
        );
      case DescPosType.trailing:
        trailing = desc;
    }
    return ValueListenableBuilder<int>(
      valueListenable: GlassEffect.activeRevision,
      builder: (context, _, _) {
        final active = GlassEffect.isActive;
        if (!active && !canPopNotifier.value) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) canPopNotifier.value = true;
          });
        }
        final tile = PressableScale(
          pressedScale: 0.985,
          child: ListTile(
            dense: widget.dense,
            safeArea: widget.safeArea,
            enabled: widget.enabled,
            onTapUp: active
                ? (_) => _showGlassMenu()
                : (details) => _showButtonMenu(details, value),
            leading: widget.leading,
            title: title,
            titleTextStyle: widget.titleStyle ?? theme.textTheme.titleMedium,
            subtitle: subtitle,
            trailing: trailing,
          ),
        );
        if (!active) {
          return tile;
        }
        // Only the menu follows the optics; the row stays static, so a
        // preview tick does not rebuild every settings row's menu.
        return GlassOpticsBuilder(
          builder: (context) {
            final layout = buildGlassMenu<T>(
              context,
              widget.itemBuilder(context),
              initialValue: value,
              onSelected: (newValue) => _select(newValue, value),
            );
            return GlassMenu(
              trigger: tile,
              controller: _menuController,
              onOpen: () {
                if (mounted) canPopNotifier.value = false;
              },
              onClose: () {
                if (mounted) canPopNotifier.value = true;
              },
              semanticLabel: _titleOf(widget.title) ?? '选项',
              autoAdjustToScreen: true,
              menuPadding: GlassOverlayMetrics.platterPadding,
              menuWidth: layout.width,
              menuBorderRadius: GlassRadii.platter,
              settings: glassOverlaySettings(context),
              quality: GlassEffect.quality,
              morphSpeed: MorphSpeed.fast,
              items: layout.items,
            );
          },
        );
      },
    );
  }
}

/// Reads a settings row's own label so the menu trigger keeps an accessible
/// name when its text is built by the call site rather than passed as a string.
String? _titleOf(Widget widget) {
  if (widget is Text) {
    return widget.data ?? widget.textSpan?.toPlainText();
  }
  return null;
}
