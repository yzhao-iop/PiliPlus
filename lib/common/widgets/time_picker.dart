import 'package:PiliPlus/common/widgets/glass_dialog.dart';
import 'package:PiliPlus/common/widgets/glass_overlay.dart';
import 'package:PiliPlus/common/widgets/glass_surface.dart';
import 'package:PiliPlus/common/widgets/glass_typography.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' as material;

/// App time picker: the app's glass platter while the effect is on, Material's
/// own dialog while it is off.
///
/// Material's time picker paints an opaque `TimePickerDialog` surface, so on
/// the glass preset it read as a stock system window beside the glass
/// dialogs. The glass path keeps the same wheels metaphor in the shared
/// [GlassDialogBody] platter (title, 取消/确定 pair, 44dp rows), with a
/// 24-hour or AM/PM wheel following the locale's clock setting.
Future<material.TimeOfDay?> showTimePicker({
  required material.BuildContext context,
  required material.TimeOfDay initialTime,
}) {
  if (!GlassEffect.isActive) {
    return material.showTimePicker(
      context: context,
      initialTime: initialTime,
      builder: (context, child) => material.DialogTheme(
        data: material.DialogTheme.of(
          context,
        ).copyWith(constraints: const material.BoxConstraints(minWidth: 280)),
        child: child,
      ),
    );
  }
  return showGlassDialog<material.TimeOfDay>(
    context: context,
    builder: (context) => _GlassTimePickerDialog(initialTime: initialTime),
  );
}

class _GlassTimePickerDialog extends StatefulWidget {
  const _GlassTimePickerDialog({required this.initialTime});

  final material.TimeOfDay initialTime;

  @override
  State<_GlassTimePickerDialog> createState() => _GlassTimePickerDialogState();
}

class _GlassTimePickerDialogState extends State<_GlassTimePickerDialog> {
  static const double _itemExtent = 40;
  static const double _wheelHeight = 176;

  late int _hour = widget.initialTime.hour;
  late int _minute = widget.initialTime.minute;

  late final material.FixedExtentScrollController _hourController;
  late final material.FixedExtentScrollController _minuteController;
  late final material.FixedExtentScrollController? _periodController;

  @override
  void initState() {
    super.initState();
    final use24 = material.MediaQuery.alwaysUse24HourFormatOf(context);
    if (use24) {
      _hourController = material.FixedExtentScrollController(
        initialItem: _hour,
      );
      _minuteController = material.FixedExtentScrollController(
        initialItem: _minute,
      );
      _periodController = null;
    } else {
      final isPm = _hour >= 12;
      _periodController = material.FixedExtentScrollController(
        initialItem: isPm ? 1 : 0,
      );
      _hourController = material.FixedExtentScrollController(
        initialItem: (_hour % 12 == 0 ? 12 : _hour % 12) - 1,
      );
      _minuteController = material.FixedExtentScrollController(
        initialItem: _minute,
      );
    }
  }

  @override
  void dispose() {
    _hourController.dispose();
    _minuteController.dispose();
    _periodController?.dispose();
    super.dispose();
  }

  material.TimeOfDay _selectedTime(material.BuildContext context) {
    final use24 = material.MediaQuery.alwaysUse24HourFormatOf(context);
    if (use24) {
      return material.TimeOfDay(hour: _hour, minute: _minute);
    }
    return material.TimeOfDay(hour: _hour, minute: _minute);
  }

  Widget _wheel({
    required material.FixedExtentScrollController controller,
    required int count,
    required String Function(int) label,
    required material.ValueChanged<int> onChanged,
    double? width,
  }) {
    final child = material.ListWheelScrollView.useDelegate(
      controller: controller,
      itemExtent: _itemExtent,
      physics: const material.FixedExtentScrollPhysics(),
      diameterRatio: 1.4,
      onSelectedItemChanged: onChanged,
      childDelegate: material.ListWheelChildBuilderDelegate(
        childCount: count,
        builder: (context, index) {
          return Center(
            child: Text(
              label(index),
              style: material.TextStyle(
                fontSize: 20,
                fontWeight: material.FontWeight.w500,
                color: GlassTypography.primary(context).color,
                fontFeatures: const [material.FontFeature.tabularFigures()],
              ),
            ),
          );
        },
      ),
    );
    return width == null
        ? Expanded(child: child)
        : SizedBox(width: width, child: child);
  }

  @override
  Widget build(BuildContext context) {
    final theme = material.Theme.of(context);
    final use24 = material.MediaQuery.alwaysUse24HourFormatOf(context);
    final selectedBand = material.Container(
      height: _itemExtent,
      decoration: material.BoxDecoration(
        color: theme.colorScheme.onSurface.withValues(alpha: .06),
        borderRadius: material.BorderRadius.circular(GlassRadii.chip),
      ),
    );
    return GlassAlertDialog(
      constraints: const material.BoxConstraints.tightFor(
        width: GlassOverlayMetrics.popoverWidth,
      ),
      contentPadding: material.EdgeInsets.zero,
      content: GlassDialogBody(
        title: '选择时间',
        onCancel: () => material.Navigator.of(context).pop(),
        onConfirm: () => material.Navigator.of(
          context,
        ).pop(_selectedTime(context)),
        child: material.Padding(
          padding: const material.EdgeInsets.symmetric(horizontal: 16),
          child: SizedBox(
            height: _wheelHeight,
            child: Stack(
              alignment: material.Alignment.center,
              children: [
                selectedBand,
                Row(
                  children: [
                    if (!use24)
                      _wheel(
                        controller: _periodController!,
                        count: 2,
                        label: (i) => i == 0 ? '上午' : '下午',
                        width: 72,
                        onChanged: (value) {
                          final hour12 = _hour % 12;
                          _hour = (value == 1 ? 12 : 0) + hour12;
                        },
                      ),
                    _wheel(
                      controller: _hourController,
                      count: use24 ? 24 : 12,
                      label: (i) => use24
                          ? i.toString().padLeft(2, '0')
                          : (i + 1).toString(),
                      onChanged: (value) {
                        if (use24) {
                          _hour = value;
                        } else {
                          final isPm = _hour >= 12;
                          _hour = (isPm ? 12 : 0) + ((value + 1) % 12);
                        }
                      },
                    ),
                    const material.SizedBox(width: 8),
                    Text('时', style: GlassTypography.secondary(context)),
                    const material.SizedBox(width: 8),
                    _wheel(
                      controller: _minuteController,
                      count: 60,
                      label: (i) => i.toString().padLeft(2, '0'),
                      onChanged: (value) => _minute = value,
                    ),
                    const material.SizedBox(width: 8),
                    Text('分', style: GlassTypography.secondary(context)),
                    const material.SizedBox(width: 8),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
