import 'package:PiliPlus/common/motion/pressable_scale.dart';
import 'package:PiliPlus/common/widgets/flutter/list_tile.dart';
import 'package:PiliPlus/common/widgets/glass_surface.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:material_ui/material_ui.dart' hide ListTile;

class NormalItem extends StatefulWidget {
  final String? title;
  final ValueGetter<String>? getTitle;
  final String? subtitle;
  final ValueGetter<String>? getSubtitle;
  final Widget? leading;
  final Widget Function(ThemeData theme)? getTrailing;
  final void Function(BuildContext context, VoidCallback setState)? onTap;

  /// With the glass effect on, the row expands this into a glass popover
  /// instead of opening a dialog through [onTap]; [close] dismisses it and
  /// [setState] refreshes the row.
  final Widget Function(
    BuildContext context,
    VoidCallback close,
    VoidCallback setState,
  )?
  popoverBuilder;

  /// Runs whenever the popover closes, however it was dismissed, so a control
  /// that previews live can undo the preview when the user walks away.
  final VoidCallback? popoverOnClose;

  final EdgeInsetsGeometry? contentPadding;
  final TextStyle? titleStyle;

  const NormalItem({
    this.title,
    this.getTitle,
    this.subtitle,
    this.getSubtitle,
    this.leading,
    this.getTrailing,
    this.onTap,
    this.popoverBuilder,
    this.popoverOnClose,
    this.contentPadding,
    this.titleStyle,
    super.key,
  }) : assert(title != null || getTitle != null);

  @override
  State<NormalItem> createState() => _NormalItemState();
}

class _NormalItemState extends State<NormalItem> {
  final _popoverController = GlassPopoverController();

  Widget _buildTile(BuildContext context, {required bool popover}) {
    final theme = Theme.of(context);
    Widget? subtitle;
    if ((widget.subtitle ?? widget.getSubtitle?.call()) case final text?) {
      subtitle = Text(
        text,
        style: theme.textTheme.labelMedium!.copyWith(
          color: theme.colorScheme.outline,
        ),
      );
    }
    return PressableScale(
      pressedScale: 0.985,
      child: ListTile(
        contentPadding: widget.contentPadding,
        onTap: popover
            ? _popoverController.open
            : widget.onTap == null
            ? null
            : () => widget.onTap!(context, refresh),
        title: Text(
          widget.title ?? widget.getTitle!(),
          style: widget.titleStyle ?? theme.textTheme.titleMedium!,
        ),
        subtitle: subtitle,
        leading: widget.leading,
        trailing: widget.getTrailing?.call(theme),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final builder = widget.popoverBuilder;
    if (builder == null) {
      return _buildTile(context, popover: false);
    }
    // A row that picks a value expands its control out of itself, so the
    // slider and multi-select pickers open with the same morph as the menus.
    return ValueListenableBuilder<int>(
      valueListenable: GlassEffect.revision,
      builder: (context, _, _) {
        final active = GlassEffect.isActive;
        final tile = _buildTile(context, popover: active);
        if (!active) {
          return tile;
        }
        return GlassPopover(
          trigger: tile,
          controller: _popoverController,
          contentBuilder: (context, close) => builder(context, close, refresh),
          onClose: widget.popoverOnClose,
          popoverWidth: GlassOverlayMetrics.popoverWidth,
          popoverBorderRadius: GlassRadii.platter,
          settings: glassOverlaySettings(context),
          quality: GlassQuality.standard,
          morphSpeed: MorphSpeed.fast,
          // GlassMenu frosts on the first frame; the popover's default 260ms
          // blur ramp made the same morph read as softer and slower. Opting
          // out puts both overlays on one opening beat.
          blurRampDuration: Duration.zero,
        );
      },
    );
  }

  void refresh() {
    if (mounted) {
      setState(() {});
    }
  }
}
