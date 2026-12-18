import 'package:PiliPlus/common/motion/pressable_scale.dart';
import 'package:PiliPlus/common/widgets/dialog/dialog.dart';
import 'package:PiliPlus/common/widgets/flutter/list_tile.dart';
import 'package:PiliPlus/common/widgets/glass_surface.dart';
import 'package:PiliPlus/common/widgets/glass_switch.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:material_ui/material_ui.dart' hide ListTile;

class SetSwitchItem extends StatefulWidget {
  final String title;
  final String? subtitle;
  final String setKey;
  final bool defaultVal;
  final ValueChanged<bool>? onChanged;
  final bool needReboot;
  final Widget? leading;
  final void Function(BuildContext context)? onTap;

  /// With the glass effect on, the row expands this into a glass popover
  /// instead of opening a dialog through [onTap].
  final Widget Function(
    BuildContext context,
    VoidCallback close,
    VoidCallback setState,
  )?
  popoverBuilder;

  final EdgeInsetsGeometry? contentPadding;
  final TextStyle? titleStyle;
  final bool isSplit;

  const SetSwitchItem({
    super.key,
    required this.title,
    this.subtitle,
    required this.setKey,
    this.defaultVal = false,
    this.onChanged,
    this.needReboot = false,
    this.leading,
    this.onTap,
    this.popoverBuilder,
    this.contentPadding,
    this.titleStyle,
    this.isSplit = false,
  });

  @override
  State<SetSwitchItem> createState() => _SetSwitchItemState();
}

class _SetSwitchItemState extends State<SetSwitchItem>
    implements PopEntry<Object> {
  final _popoverController = GlassPopoverController();
  ModalRoute<dynamic>? _route;
  late bool val;

  @override
  late final ValueNotifier<bool> canPopNotifier = ValueNotifier<bool>(true);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Let system back close an open popover instead of popping the settings
    // page underneath it, matching every glass menu in the app.
    final route = ModalRoute.of(context);
    if (!identical(route, _route)) {
      _route?.unregisterPopEntry(this);
      _route = route?..registerPopEntry(this);
    }
  }

  @override
  void onPopInvoked(bool didPop) {
    if (!didPop) _popoverController.close();
  }

  @override
  void onPopInvokedWithResult(bool didPop, Object? result) {
    if (!didPop) _popoverController.close();
  }

  @override
  void dispose() {
    _route?.unregisterPopEntry(this);
    canPopNotifier.dispose();
    super.dispose();
  }

  void _setVal() {
    val = GStorage.setting.get(widget.setKey, defaultValue: widget.defaultVal);
  }

  @override
  void didUpdateWidget(SetSwitchItem oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.setKey != widget.setKey) {
      _setVal();
    }
  }

  @override
  void initState() {
    super.initState();
    _setVal();
  }

  Future<void> switchChange([bool? value]) async {
    val = value ?? !val;

    if (val && widget.setKey == SettingBoxKey.badCertificateCallback) {
      val = await showConfirmDialog(
        context: context,
        title: const Text('确定禁用 SSL 证书验证？'),
        content: const Text('禁用容易受到中间人攻击'),
      );
      if (!val) return;
    }

    await GStorage.setting.put(widget.setKey, val);

    widget.onChanged?.call(val);
    if (widget.needReboot) SmartDialog.showToast('重启生效');
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final titleStyle =
        widget.titleStyle ??
        theme.textTheme.titleMedium!.copyWith(
          color: widget.onTap != null && !val
              ? theme.colorScheme.outline
              : null,
        );
    final subTitleStyle = theme.textTheme.labelMedium!.copyWith(
      color: theme.colorScheme.outline,
    );

    final switchBtn = GlassToggleSwitch(
      value: val,
      onChanged: switchChange,
      semanticLabel: widget.title,
    );

    Widget child(Widget? trailing, {bool popover = false}) => PressableScale(
      pressedScale: 0.985,
      child: ListTile(
        contentPadding: widget.contentPadding,
        enabled: widget.onTap == null ? true : val,
        onTap: widget.onTap == null
            ? switchChange
            : popover
            ? _popoverController.open
            : () => widget.onTap!(context),
        title: Text(widget.title, style: titleStyle),
        subtitle: widget.subtitle != null
            ? Text(widget.subtitle!, style: subTitleStyle)
            : null,
        leading: widget.leading,
        trailing: trailing,
      ),
    );

    // A row whose tap edits a value expands the field out of itself, so a
    // switch that carries a setting opens with the same morph as the menus.
    Widget withPopover(
      Widget Function({required bool popover}) tileBuilder,
    ) {
      final popoverBuilder = widget.popoverBuilder;
      if (popoverBuilder == null) {
        return tileBuilder(popover: false);
      }
      return ValueListenableBuilder<int>(
        valueListenable: GlassEffect.activeRevision,
        builder: (context, _, _) {
          final active = GlassEffect.isActive;
          final tile = tileBuilder(popover: active);
          if (!active) {
            return tile;
          }
          // Only the popover follows the optics; the row stays static, so a
          // preview tick does not rebuild the settings list.
          return GlassOpticsBuilder(
            builder: (context) => GlassPopover(
              trigger: tile,
              controller: _popoverController,
              contentBuilder: (context, close) =>
                  popoverBuilder(context, close, refresh),
              onOpen: () {
                if (mounted) canPopNotifier.value = false;
              },
              onClose: () {
                if (mounted) canPopNotifier.value = true;
              },
              popoverWidth: GlassOverlayMetrics.popoverWidth,
              popoverBorderRadius: GlassRadii.platter,
              settings: glassOverlaySettings(context),
              quality: GlassEffect.quality,
              morphSpeed: MorphSpeed.fast,
              blurRampDuration: Duration.zero,
            ),
          );
        },
      );
    }

    if (widget.isSplit) {
      return Row(
        children: [
          Expanded(
            child: withPopover(
              ({required popover}) => child(null, popover: popover),
            ),
          ),
          SizedBox(
            height: 25,
            child: VerticalDivider(
              width: 1,
              color: theme.colorScheme.outline.withValues(alpha: .3),
            ),
          ),
          Padding(
            padding: const .only(left: 4, right: 24),
            child: switchBtn,
          ),
        ],
      );
    }

    return withPopover(
      ({required popover}) => child(switchBtn, popover: popover),
    );
  }

  void refresh() {
    if (mounted) {
      setState(() {});
    }
  }
}
