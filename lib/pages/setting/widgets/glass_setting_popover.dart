import 'package:PiliPlus/common/widgets/glass_controls.dart';
import 'package:PiliPlus/pages/setting/widgets/checkbox_num_list_tile.dart';
import 'package:PiliPlus/utils/extension/num_ext.dart';
import 'package:material_ui/material_ui.dart';

/// The body shared by the settings popovers that expand out of a row.
///
/// It keeps the title, the live value and the 取消/确定 pair the dialogs had,
/// so a control that used to open a dialog reads the same once it grows out
/// of its row.
class SettingPopoverBody extends StatelessWidget {
  const SettingPopoverBody({
    super.key,
    required this.title,
    required this.child,
    required this.onCancel,
    required this.onConfirm,
    this.value,
  });

  final String title;
  final String? value;
  final Widget child;
  final VoidCallback onCancel;
  final VoidCallback onConfirm;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 10),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            spacing: 12,
            children: [
              Expanded(
                child: Text(
                  title,
                  style: theme.textTheme.titleMedium,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (value case final text?)
                Text(
                  text,
                  style: theme.textTheme.titleMedium!.copyWith(
                    color: theme.colorScheme.primary,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          child,
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                onPressed: onCancel,
                child: Text(
                  '取消',
                  style: TextStyle(color: theme.colorScheme.outline),
                ),
              ),
              TextButton(onPressed: onConfirm, child: const Text('确定')),
            ],
          ),
        ],
      ),
    );
  }
}

/// A slider that expands out of its settings row.
///
/// [onChanged] still runs on every step so the caller can preview live, and
/// [onDone] carries the value the user settled on.
class GlassSliderPopover extends StatefulWidget {
  const GlassSliderPopover({
    super.key,
    required this.title,
    required this.value,
    required this.min,
    required this.max,
    required this.close,
    required this.onDone,
    this.divisions,
    this.suffix = '',
    this.precise = 1,
    this.formatter,
    this.onChanged,
  });

  final String title;
  final double value;
  final double min;
  final double max;
  final int? divisions;
  final String suffix;
  final int precise;
  final String Function(double value)? formatter;
  final ValueChanged<double>? onChanged;
  final ValueChanged<double> onDone;
  final VoidCallback close;

  @override
  State<GlassSliderPopover> createState() => _GlassSliderPopoverState();
}

class _GlassSliderPopoverState extends State<GlassSliderPopover> {
  late double _tempValue;

  @override
  void initState() {
    super.initState();
    _tempValue = widget.value;
  }

  String get _label =>
      widget.formatter?.call(_tempValue) ??
      '${_tempValue.toStringAsFixed(widget.precise)}${widget.suffix}';

  @override
  Widget build(BuildContext context) {
    return SettingPopoverBody(
      title: widget.title,
      value: _label,
      onCancel: widget.close,
      onConfirm: () {
        widget.onDone(_tempValue);
        widget.close();
      },
      child: SizedBox(
        height: 40,
        child: GlassSliderControl(
          value: _tempValue,
          min: widget.min,
          max: widget.max,
          divisions: widget.divisions,
          label: _label,
          onChanged: (value) {
            setState(() {
              _tempValue = value.toPrecision(widget.precise);
            });
            widget.onChanged?.call(_tempValue);
          },
        ),
      ),
    );
  }
}

/// The two-slider counterpart of [GlassSliderPopover], matching the dialog it
/// replaces: a description and a slider for each value.
class GlassDualSliderPopover extends StatefulWidget {
  const GlassDualSliderPopover({
    super.key,
    required this.title,
    required this.description1,
    required this.description2,
    required this.value1,
    required this.value2,
    required this.min,
    required this.max,
    required this.close,
    required this.onDone,
    this.divisions,
    this.suffix = '',
    this.precise = 1,
  });

  final String title;
  final String description1;
  final String description2;
  final double value1;
  final double value2;
  final double min;
  final double max;
  final int? divisions;
  final String suffix;
  final int precise;
  final void Function(double value1, double value2) onDone;
  final VoidCallback close;

  @override
  State<GlassDualSliderPopover> createState() => _GlassDualSliderPopoverState();
}

class _GlassDualSliderPopoverState extends State<GlassDualSliderPopover> {
  late double _tempValue1;
  late double _tempValue2;

  @override
  void initState() {
    super.initState();
    _tempValue1 = widget.value1;
    _tempValue2 = widget.value2;
  }

  String _label(double value) =>
      '${value.toStringAsFixed(widget.precise)}${widget.suffix}';

  Widget _slider({
    required String description,
    required double value,
    required ValueChanged<double> onChanged,
  }) {
    final theme = Theme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          spacing: 12,
          children: [
            Expanded(
              child: Text(
                description,
                style: theme.textTheme.labelLarge!.copyWith(
                  color: theme.colorScheme.outline,
                ),
              ),
            ),
            Text(
              _label(value),
              style: theme.textTheme.titleSmall!.copyWith(
                color: theme.colorScheme.primary,
              ),
            ),
          ],
        ),
        SizedBox(
          height: 40,
          child: GlassSliderControl(
            value: value,
            min: widget.min,
            max: widget.max,
            divisions: widget.divisions,
            label: _label(value),
            onChanged: onChanged,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return SettingPopoverBody(
      title: widget.title,
      onCancel: widget.close,
      onConfirm: () {
        widget.onDone(_tempValue1, _tempValue2);
        widget.close();
      },
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _slider(
            description: widget.description1,
            value: _tempValue1,
            onChanged: (value) => setState(
              () => _tempValue1 = value.toPrecision(widget.precise),
            ),
          ),
          const SizedBox(height: 8),
          _slider(
            description: widget.description2,
            value: _tempValue2,
            onChanged: (value) => setState(
              () => _tempValue2 = value.toPrecision(widget.precise),
            ),
          ),
        ],
      ),
    );
  }
}

/// A checklist that expands out of its settings row, keeping the
/// toggle-then-confirm flow of the multi-select dialog it replaces.
class GlassMultiSelectPopover<T> extends StatefulWidget {
  const GlassMultiSelectPopover({
    super.key,
    required this.title,
    required this.initValues,
    required this.values,
    required this.close,
    required this.onDone,
  });

  final String title;
  final Iterable<T> initValues;
  final Map<T, String> values;
  final ValueChanged<Set<T>> onDone;
  final VoidCallback close;

  @override
  State<GlassMultiSelectPopover<T>> createState() =>
      _GlassMultiSelectPopoverState<T>();
}

class _GlassMultiSelectPopoverState<T>
    extends State<GlassMultiSelectPopover<T>> {
  late final Set<T> _tempValues = widget.initValues.toSet();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SettingPopoverBody(
      title: widget.title,
      onCancel: widget.close,
      onConfirm: () {
        widget.onDone(_tempValues);
        widget.close();
      },
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 380),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final entry in widget.values.entries)
                CheckboxListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  value: _tempValues.contains(entry.key),
                  title: Text(entry.value, style: theme.textTheme.titleMedium!),
                  onChanged: (_) => setState(() {
                    if (!_tempValues.remove(entry.key)) {
                      _tempValues.add(entry.key);
                    }
                  }),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The ordered counterpart of [GlassMultiSelectPopover]: a selected row
/// carries its position in the resulting order.
class GlassOrderedMultiSelectPopover<T> extends StatefulWidget {
  const GlassOrderedMultiSelectPopover({
    super.key,
    required this.title,
    required this.initValues,
    required this.values,
    required this.close,
    required this.onDone,
  });

  final String title;
  final Iterable<T> initValues;
  final Map<T, String> values;
  final ValueChanged<List<T>> onDone;
  final VoidCallback close;

  @override
  State<GlassOrderedMultiSelectPopover<T>> createState() =>
      _GlassOrderedMultiSelectPopoverState<T>();
}

class _GlassOrderedMultiSelectPopoverState<T>
    extends State<GlassOrderedMultiSelectPopover<T>> {
  late final Map<T, int> _tempValues = {
    for (final (i, j) in widget.initValues.indexed) j: i + 1,
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SettingPopoverBody(
      title: widget.title,
      onCancel: widget.close,
      onConfirm: () {
        widget.onDone(_tempValues.keys.toList());
        widget.close();
      },
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 380),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final entry in widget.values.entries)
                OrderedCheckboxListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  value: _tempValues[entry.key],
                  title: Text(entry.value, style: theme.textTheme.titleMedium!),
                  onChanged: (value) => setState(() {
                    if (value == null) {
                      _tempValues[entry.key] = _tempValues.length + 1;
                    } else {
                      final pos = _tempValues.remove(entry.key)!;
                      _tempValues.updateAll(
                        (key, value) => value > pos ? value - 1 : value,
                      );
                    }
                  }),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
