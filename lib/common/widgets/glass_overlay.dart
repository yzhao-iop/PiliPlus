import 'package:PiliPlus/common/widgets/glass_dialog.dart';
import 'package:PiliPlus/common/widgets/glass_surface.dart';
import 'package:PiliPlus/common/widgets/glass_typography.dart';
import 'package:PiliPlus/common/widgets/stateful_builder.dart';
import 'package:flutter/services.dart' show TextInputFormatter;
import 'package:material_ui/material_ui.dart' hide StatefulBuilder;

/// Picks between a glass rendering and the untouched Material one.
///
/// Every control that grew a glass skin keeps its Material path for users who
/// turn the effect off, so the two trees stay independent instead of the glass
/// one being an approximation of the other.
class GlassAdaptive extends StatelessWidget {
  const GlassAdaptive({super.key, required this.glass, required this.material});

  final WidgetBuilder glass;
  final WidgetBuilder material;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: GlassEffect.revision,
      builder: (context, _, _) =>
          GlassEffect.isActive ? glass(context) : material(context),
    );
  }
}

/// The body every glass dialog and settings popover shares.
///
/// The title is the 16sp `titleMedium` the settings rows use and sits 20dp
/// below the platter's top edge, so it does not look pinned to the corner;
/// the content follows after 6dp and the 取消/确定 pair is right aligned. A
/// dialog that used to be a second-level settings page therefore reads exactly
/// like the popover it replaces, while a plain alert can drop the pair and pass
/// its own [actions].
class GlassDialogBody extends StatelessWidget {
  const GlassDialogBody({
    super.key,
    this.title,
    this.titleWidget,
    this.value,
    required this.child,
    this.onCancel,
    this.onConfirm,
    this.cancelText = '取消',
    this.confirmText = '确定',
    this.leadingAction,
    this.actions,
  }) : assert(title != null || titleWidget != null);

  /// A plain-text title; ignored when [titleWidget] is given.
  final String? title;

  /// A rich title, e.g. one that carries a toggle button or an `Obx`.
  final Widget? titleWidget;

  /// The live value shown on the trailing edge of the title, in the accent
  /// colour the popovers use.
  final String? value;

  final Widget child;

  /// Draws the standard 取消 button when non-null.
  final VoidCallback? onCancel;

  /// Draws the standard 确定 button when non-null.
  final VoidCallback? onConfirm;

  final String cancelText;
  final String confirmText;

  /// An extra button drawn before 取消, e.g. 重置 or 禁用.
  final Widget? leadingAction;

  /// Replaces the whole action row, for the few dialogs that need three
  /// differently coloured choices.
  final List<Widget>? actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final titleMedium = GlassTypography.platterTitle(
      context,
      theme.textTheme.titleMedium,
    );
    final header = titleWidget ?? Text(title!);
    final hasDefaultActions =
        leadingAction != null || onCancel != null || onConfirm != null;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 20, 12, 6),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              spacing: 12,
              children: [
                Expanded(
                  child: DefaultTextStyle(
                    style: titleMedium,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    child: header,
                  ),
                ),
                if (value case final text?)
                  Text(
                    text,
                    style: GlassTypography.accent(context, titleMedium),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          child,
          if (actions case final actions?) ...[
            const SizedBox(height: 4),
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: actions,
              ),
            ),
          ] else if (hasDefaultActions) ...[
            const SizedBox(height: 4),
            Row(
              children: [
                if (leadingAction case final action?) action,
                const Spacer(),
                if (onCancel case final cancel?)
                  TextButton(
                    onPressed: cancel,
                    child: Text(
                      cancelText,
                      style: GlassTypography.secondary(context),
                    ),
                  ),
                if (onConfirm case final confirm?)
                  TextButton(onPressed: confirm, child: Text(confirmText)),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// A picker row drawn to the package's `GlassMenuItem` metrics.
///
/// The 动态展示 row opens a `GlassMenu`, whose rows are 44dp tall with 16/8
/// padding, a 24 radius, a 14sp title, a 17dp icon and a 0.98 press squash.
/// A picker that expands out of its settings row has to match those numbers
/// exactly, otherwise the two overlays read as two different controls even
/// though they share one morph. Both read them from [GlassOverlayMetrics].
class SettingOverlayRow extends StatefulWidget {
  const SettingOverlayRow({
    super.key,
    required this.title,
    this.onTap,
    this.icon,
    this.subtitle,
    this.subtitleWidget,
    this.trailing,
    this.selected = false,
    this.enabled = true,
    this.titleColor,
  });

  final String title;
  final String? subtitle;

  /// Overrides the label colour, e.g. the error colour on a destructive row.
  final Color? titleColor;

  /// A rich subtitle, used when the text needs its own colour or builder.
  final Widget? subtitleWidget;

  final Widget? icon;
  final Widget? trailing;
  final bool selected;
  final bool enabled;

  /// The tap handler; a row without one is a read-only line and keeps full
  /// opacity without press feedback.
  final VoidCallback? onTap;

  @override
  State<SettingOverlayRow> createState() => _SettingOverlayRowState();
}

class _SettingOverlayRowState extends State<SettingOverlayRow> {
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
    final active = widget.enabled && widget.onTap != null;
    return Opacity(
      opacity: widget.enabled ? 1.0 : .4,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: active ? (_) => _setPressed(true) : null,
        onTapUp: active ? (_) => _setPressed(false) : null,
        onTapCancel: active ? () => _setPressed(false) : null,
        onTap: active ? widget.onTap : null,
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
            child: Row(
              children: [
                if (widget.icon case final icon?) ...[
                  IconTheme(
                    data: IconThemeData(
                      size: GlassOverlayMetrics.iconSize,
                      color: GlassTypography.iconColor(context),
                    ),
                    child: icon,
                  ),
                  const SizedBox(width: GlassOverlayMetrics.iconGap),
                ],
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.title,
                        // Two lines rather than one: a row such as 临时屏蔽 with
                        // a full-length user name would otherwise be cut before
                        // the name ends, and the name is the whole reason the
                        // row is being read.
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: GlassTypography.primary(
                          context,
                          const TextStyle(
                            fontSize: GlassOverlayMetrics.titleSize,
                          ),
                        ).copyWith(color: widget.titleColor),
                      ),
                      if (widget.subtitleWidget case final subtitle?)
                        DefaultTextStyle(
                          style: GlassTypography.secondary(
                            context,
                            theme.textTheme.labelMedium,
                          ),
                          child: subtitle,
                        )
                      else if (widget.subtitle case final subtitle?)
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GlassTypography.secondary(
                            context,
                            theme.textTheme.labelMedium,
                          ),
                        ),
                    ],
                  ),
                ),
                if (widget.trailing case final trailing?)
                  trailing
                else if (widget.selected)
                  const Icon(Icons.check, size: GlassOverlayMetrics.checkSize),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A menu row that follows the glass metrics while the effect is on.
///
/// Bottom sheets are built once, so their rows cannot use a `GlassAdaptive`
/// branch chosen at call time; this row picks [SettingOverlayRow] or the
/// app's dense [ListTile] on every build instead. It keeps one sheet's rows
/// looking like every dialog's rows without touching the sheet's builder.
class GlassMenuRow extends StatelessWidget {
  const GlassMenuRow({
    super.key,
    required this.title,
    this.onTap,
    this.icon,
    this.subtitle,
    this.subtitleWidget,
    this.trailing,
    this.enabled = true,
    this.dense = false,
    this.selected = false,
    this.titleColor,
    this.iconColor,
  });

  final String title;
  final VoidCallback? onTap;
  final IconData? icon;
  final String? subtitle;
  final Widget? subtitleWidget;
  final Widget? trailing;
  final bool enabled;

  /// Mirrors the `dense` of the [ListTile] this row replaced, so the sheet
  /// keeps its Material spacing while the glass effect is off. The glass
  /// branch ignores it: every glass row is [GlassOverlayMetrics.rowHeight].
  final bool dense;

  /// Marks the row as the current value; the glass branch draws the check
  /// itself, the Material branch forwards to [ListTile.selected].
  final bool selected;
  final Color? titleColor;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: GlassEffect.revision,
      builder: (context, _, _) {
        if (!GlassEffect.isActive) {
          final theme = Theme.of(context);
          return ListTile(
            dense: dense,
            enabled: enabled,
            selected: selected,
            onTap: onTap,
            minLeadingWidth: 0,
            leading: icon == null
                ? null
                : Icon(icon, size: 19, color: iconColor),
            title: Text(
              title,
              style: (theme.textTheme.titleSmall ?? const TextStyle())
                  .copyWith(color: titleColor),
            ),
            subtitle:
                subtitleWidget ??
                (subtitle == null ? null : Text(subtitle!)),
            trailing: trailing,
          );
        }
        return SettingOverlayRow(
          title: title,
          titleColor: titleColor,
          enabled: enabled,
          selected: selected,
          icon: icon == null ? null : Icon(icon, color: iconColor),
          subtitle: subtitle,
          subtitleWidget: subtitleWidget,
          trailing: trailing,
          onTap: onTap,
        );
      },
    );
  }
}

/// The body shared by the settings popovers that expand out of a row.
///
/// It keeps the title, the live value and the 取消/确定 pair the dialogs had,
/// so a control that used to open a dialog reads the same once it grows out
/// of its row. The insets line every label up with a `GlassMenuItem`: 12 for
/// the platter, 16 for the row, 28 for the text.
class SettingPopoverBody extends StatelessWidget {
  const SettingPopoverBody({
    super.key,
    this.title,
    this.titleWidget,
    required this.child,
    required this.onCancel,
    required this.onConfirm,
    this.value,
  }) : assert(title != null || titleWidget != null);

  final String? title;
  final Widget? titleWidget;
  final String? value;
  final Widget child;
  final VoidCallback onCancel;
  final VoidCallback onConfirm;

  @override
  Widget build(BuildContext context) {
    return GlassDialogBody(
      title: title,
      titleWidget: titleWidget,
      value: value,
      onCancel: onCancel,
      onConfirm: onConfirm,
      child: child,
    );
  }
}

/// The text field used inside glass dialogs.
///
/// It has no floating label: the dialogs put a 12sp label above the field
/// instead, which keeps every row of a multi-field dialog on the same grid as
/// the 14sp menu rows. The fill and the radius come from the chip surface the
/// settings rows already use.
class GlassTextField extends StatelessWidget {
  const GlassTextField({
    super.key,
    this.controller,
    this.initialValue,
    this.labelText,
    this.hintText,
    this.maxLines = 1,
    this.minLines,
    this.maxLength,
    this.keyboardType,
    this.inputFormatters,
    this.autofocus = false,
    this.obscureText = false,
    this.suffixIcon,
    this.suffixText,
    this.textAlign = TextAlign.start,
    this.onChanged,
    this.onSubmitted,
  });

  /// When given, the field is driven by it; otherwise [initialValue] seeds a
  /// field whose text lives in its own state, like a `TextFormField`.
  final TextEditingController? controller;
  final String? initialValue;
  final String? labelText;
  final String? hintText;
  final int maxLines;
  final int? minLines;
  final int? maxLength;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;
  final bool autofocus;
  final bool obscureText;
  final Widget? suffixIcon;
  final String? suffixText;
  final TextAlign textAlign;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(GlassRadii.chip),
      borderSide: BorderSide.none,
    );
    final decoration = InputDecoration(
      hintText: hintText,
      hintStyle: TextStyle(
        fontSize: GlassOverlayMetrics.titleSize,
        color: scheme.outline,
      ),
      suffixText: suffixText,
      suffixIcon: suffixIcon,
      isDense: true,
      filled: true,
      fillColor: scheme.onSurface.withValues(alpha: .06),
      contentPadding: const EdgeInsets.symmetric(
        horizontal: 12,
        vertical: 12,
      ),
      counterText: '',
      border: border,
      enabledBorder: border,
      focusedBorder: border.copyWith(
        borderSide: BorderSide(
          color: scheme.primary.withValues(alpha: .55),
          width: 1.2,
        ),
      ),
    );
    // A password-style field must stay single line: `TextField` asserts it.
    final effectiveMaxLines = obscureText ? 1 : maxLines;
    final effectiveMinLines = obscureText ? null : minLines;
    final Widget field = controller == null
        ? TextFormField(
            initialValue: initialValue,
            maxLines: effectiveMaxLines,
            minLines: effectiveMinLines,
            maxLength: maxLength,
            keyboardType: keyboardType,
            inputFormatters: inputFormatters,
            autofocus: autofocus,
            obscureText: obscureText,
            textAlign: textAlign,
            onChanged: onChanged,
            onFieldSubmitted: onSubmitted,
            style: const TextStyle(fontSize: GlassOverlayMetrics.titleSize),
            decoration: decoration,
          )
        : TextField(
            controller: controller,
            maxLines: effectiveMaxLines,
            minLines: effectiveMinLines,
            maxLength: maxLength,
            keyboardType: keyboardType,
            inputFormatters: inputFormatters,
            autofocus: autofocus,
            obscureText: obscureText,
            textAlign: textAlign,
            onChanged: onChanged,
            onSubmitted: onSubmitted,
            style: const TextStyle(fontSize: GlassOverlayMetrics.titleSize),
            decoration: decoration,
          );
    if (labelText == null) {
      return field;
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 2, bottom: 6),
          child: Text(
            labelText!,
            style: TextStyle(fontSize: 12, color: scheme.outline),
          ),
        ),
        field,
      ],
    );
  }
}

/// A one-field input dialog drawn with [GlassDialogBody].
///
/// Returns the submitted text, or null when the dialog was dismissed. The
/// Material branch keeps the plain `AlertDialog` a user without the glass
/// effect expects; both branches share the same field and buttons, so the two
/// paths differ only in their surface.
Future<String?> showGlassInputDialog({
  required BuildContext context,
  required String title,
  String? description,
  String? labelText,
  String? initialValue,
  String? hintText,
  String? suffixText,
  Widget? suffixIcon,
  int maxLines = 1,
  int? minLines,
  int? maxLength,
  bool autofocus = true,
  bool obscureText = false,
  TextInputType? keyboardType,
  List<TextInputFormatter>? inputFormatters,
  String confirmText = '确定',
  String? leadingActionText,
  VoidCallback? onLeadingAction,
  bool Function(String value)? onConfirm,
}) {
  final controller = TextEditingController(text: initialValue);
  return showGlassDialog<String>(
    context: context,
    builder: (dialogContext) {
      void submit() {
        final text = controller.text;
        if (onConfirm?.call(text) == false) {
          return;
        }
        Navigator.of(dialogContext).pop(text);
      }

      void runLeadingAction() {
        Navigator.of(dialogContext).pop();
        onLeadingAction?.call();
      }

      final descriptionWidget = description == null
          ? null
          : Text(description);
      return StatefulBuilder(
        onDispose: controller.dispose,
        builder: (context, _) => GlassAdaptive(
          material: (context) => AlertDialog(
            title: Text(title),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (descriptionWidget case final description?) ...[
                  description,
                  const SizedBox(height: 12),
                ],
                TextField(
                  controller: controller,
                  autofocus: autofocus,
                  obscureText: obscureText,
                  maxLines: maxLines,
                  minLines: minLines,
                  maxLength: maxLength,
                  keyboardType: keyboardType,
                  inputFormatters: inputFormatters,
                  decoration: InputDecoration(
                    labelText: labelText,
                    hintText: hintText,
                    suffixText: suffixText,
                    suffixIcon: suffixIcon,
                  ),
                ),
              ],
            ),
            actions: [
              if (leadingActionText case final text?)
                TextButton(onPressed: runLeadingAction, child: Text(text)),
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: Text(
                  '取消',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.outline,
                  ),
                ),
              ),
              TextButton(onPressed: submit, child: Text(confirmText)),
            ],
          ),
          glass: (context) => GlassAlertDialog(
            constraints: const BoxConstraints.tightFor(
              width: GlassOverlayMetrics.popoverWidth,
            ),
            contentPadding: EdgeInsets.zero,
            content: GlassDialogBody(
              title: title,
              onCancel: () => Navigator.of(dialogContext).pop(),
              onConfirm: submit,
              confirmText: confirmText,
              leadingAction: leadingActionText == null
                  ? null
                  : TextButton(
                      onPressed: runLeadingAction,
                      child: Text(leadingActionText),
                    ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (descriptionWidget case final description?) ...[
                      DefaultTextStyle(
                        style: TextStyle(
                          fontSize: 13,
                          color: Theme.of(context).colorScheme.outline,
                        ),
                        child: description,
                      ),
                      const SizedBox(height: 12),
                    ],
                    GlassTextField(
                      controller: controller,
                      labelText: labelText,
                      hintText: hintText,
                      suffixText: suffixText,
                      suffixIcon: suffixIcon,
                      maxLines: maxLines,
                      minLines: minLines,
                      maxLength: maxLength,
                      autofocus: autofocus,
                      obscureText: obscureText,
                      keyboardType: keyboardType,
                      inputFormatters: inputFormatters,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}
