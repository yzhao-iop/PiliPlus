import 'package:PiliPlus/common/widgets/glass_dialog.dart';
import 'package:PiliPlus/common/widgets/glass_overlay.dart';
import 'package:PiliPlus/common/widgets/glass_surface.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' as material;

/// App date picker: the app's glass platter while the effect is on, Material's
/// own dialog while it is off.
///
/// Call sites used `showDatePicker` directly, which always opens Material's
/// opaque `DatePickerDialog`. The glass path puts the same CalendarDatePicker
/// grid inside the shared [GlassDialogBody] platter (glass title, 取消/确定
/// text pair) so choosing a date reads as the same window as every other
/// glass dialog; the Material path is unchanged.
Future<DateTime?> showDatePicker({
  required material.BuildContext context,
  required DateTime initialDate,
  required DateTime firstDate,
  required DateTime lastDate,
  DateTime? currentDate,
  material.SelectableDayPredicate? selectableDayPredicate,
  String? helpText,
  String? cancelText,
  String? confirmText,
  bool useRootNavigator = true,
  material.RouteSettings? routeSettings,
  material.TransitionBuilder? builder,
}) {
  if (!GlassEffect.isActive) {
    return material.showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: firstDate,
      lastDate: lastDate,
      currentDate: currentDate,
      selectableDayPredicate: selectableDayPredicate,
      helpText: helpText,
      cancelText: cancelText,
      confirmText: confirmText,
      useRootNavigator: useRootNavigator,
      routeSettings: routeSettings,
      builder: builder,
    );
  }
  return showGlassDialog<DateTime>(
    context: context,
    builder: (context) => _GlassDatePickerDialog(
      initialDate: initialDate,
      firstDate: firstDate,
      lastDate: lastDate,
      currentDate: currentDate,
      selectableDayPredicate: selectableDayPredicate,
      helpText: helpText,
      cancelText: cancelText,
      confirmText: confirmText,
    ),
  );
}

class _GlassDatePickerDialog extends StatefulWidget {
  const _GlassDatePickerDialog({
    required this.initialDate,
    required this.firstDate,
    required this.lastDate,
    this.currentDate,
    this.selectableDayPredicate,
    this.helpText,
    this.cancelText,
    this.confirmText,
  });

  final DateTime initialDate;
  final DateTime firstDate;
  final DateTime lastDate;
  final DateTime? currentDate;
  final material.SelectableDayPredicate? selectableDayPredicate;
  final String? helpText;
  final String? cancelText;
  final String? confirmText;

  @override
  State<_GlassDatePickerDialog> createState() => _GlassDatePickerDialogState();
}

class _GlassDatePickerDialogState extends State<_GlassDatePickerDialog> {
  late DateTime _selectedDate = widget.initialDate;

  @override
  Widget build(BuildContext context) {
    final theme = material.Theme.of(context);
    final scheme = theme.colorScheme;
    final calendarTheme = theme.copyWith(
      datePickerTheme: theme.datePickerTheme.copyWith(
        backgroundColor: material.Colors.transparent,
        surfaceTintColor: material.Colors.transparent,
        elevation: 0,
        headerBackgroundColor: material.Colors.transparent,
        dayForegroundColor: material.WidgetStateProperty.resolveWith((state) {
          if (state.contains(material.WidgetState.disabled)) {
            return scheme.onSurface.withValues(alpha: .28);
          }
          if (state.contains(material.WidgetState.selected)) {
            return scheme.onPrimary;
          }
          return scheme.onSurface.withValues(alpha: .92);
        }),
        dayBackgroundColor: material.WidgetStateProperty.resolveWith((state) {
          if (state.contains(material.WidgetState.selected)) {
            return scheme.primary;
          }
          return null;
        }),
        todayForegroundColor: material.WidgetStateProperty.resolveWith((state) {
          if (state.contains(material.WidgetState.selected)) {
            return scheme.onPrimary;
          }
          return scheme.primary;
        }),
        todayBorder: material.BorderSide(color: scheme.primary, width: 1),
      ),
    );
    return GlassAlertDialog(
      constraints: const material.BoxConstraints.tightFor(width: 336),
      contentPadding: material.EdgeInsets.zero,
      content: GlassDialogBody(
        title: widget.helpText ?? '选择日期',
        cancelText: widget.cancelText ?? '取消',
        confirmText: widget.confirmText ?? '确定',
        onCancel: () => material.Navigator.of(context).pop(),
        onConfirm: () => material.Navigator.of(context).pop(_selectedDate),
        child: material.Theme(
          data: calendarTheme,
          child: material.CalendarDatePicker(
            initialDate: _selectedDate,
            firstDate: widget.firstDate,
            lastDate: widget.lastDate,
            currentDate: widget.currentDate,
            selectableDayPredicate: widget.selectableDayPredicate,
            onDateChanged: (date) => _selectedDate = date,
          ),
        ),
      ),
    );
  }
}
