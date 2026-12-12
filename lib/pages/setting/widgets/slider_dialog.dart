import 'package:PiliPlus/common/widgets/glass_dialog.dart';
import 'package:PiliPlus/common/widgets/glass_overlay.dart';
import 'package:PiliPlus/common/widgets/glass_surface.dart';
import 'package:PiliPlus/pages/setting/widgets/glass_setting_popover.dart';
import 'package:PiliPlus/utils/extension/num_ext.dart';
import 'package:material_ui/material_ui.dart';

class SliderDialog extends StatefulWidget {
  const SliderDialog({
    super.key,
    required this.value,
    required this.title,
    required this.min,
    required this.max,
    this.divisions,
    this.suffix = '',
    this.precise = 1,
    this.formatter,
    this.onChanged,
  });

  final double value;
  final Widget title;
  final double min;
  final double max;
  final int? divisions;
  final String suffix;
  final int precise;

  /// Renders the slider's bubble label; defaults to the raw value.
  final String Function(double value)? formatter;

  /// Called on every step so the caller can preview the change live; the
  /// value is only returned when the user confirms.
  final ValueChanged<double>? onChanged;

  @override
  State<SliderDialog> createState() => _SliderDialogState();
}

class _SliderDialogState extends State<SliderDialog> {
  late double _tempValue;

  @override
  void initState() {
    super.initState();
    _tempValue = widget.value;
  }

  @override
  Widget build(BuildContext context) {
    return GlassAdaptive(
      material: (context) => GlassAlertDialog(
        title: widget.title,
        contentPadding: const .only(top: 20, left: 8, right: 8, bottom: 8),
        content: SizedBox(
          height: 40,
          child: Slider(
            value: _tempValue,
            min: widget.min,
            max: widget.max,
            divisions: widget.divisions,
            label: widget.formatter?.call(_tempValue) ??
                '${_tempValue.toStringAsFixed(widget.precise)}${widget.suffix}',
            onChanged: (double value) {
              setState(() {
                _tempValue = value.toPrecision(widget.precise);
              });
              widget.onChanged?.call(_tempValue);
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: Navigator.of(context).pop,
            child: Text(
              '取消',
              style: TextStyle(color: Theme.of(context).colorScheme.outline),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, _tempValue),
            child: const Text('确定'),
          ),
        ],
      ),
      glass: (context) {
        double? result;
        return GlassAlertDialog(
          constraints: const BoxConstraints.tightFor(
            width: GlassOverlayMetrics.popoverWidth,
          ),
          contentPadding: EdgeInsets.zero,
          content: GlassSliderPopover(
            titleWidget: widget.title,
            value: widget.value,
            min: widget.min,
            max: widget.max,
            divisions: widget.divisions,
            suffix: widget.suffix,
            precise: widget.precise,
            formatter: widget.formatter,
            onChanged: widget.onChanged,
            onDone: (value) => result = value,
            close: () => Navigator.of(context).pop(result),
          ),
        );
      },
    );
  }
}
