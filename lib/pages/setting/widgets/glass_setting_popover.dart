import 'package:PiliPlus/common/widgets/glass_controls.dart';
import 'package:PiliPlus/common/widgets/glass_surface.dart';
import 'package:PiliPlus/utils/extension/num_ext.dart';
import 'package:material_ui/material_ui.dart';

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
    required this.onTap,
    this.icon,
    this.subtitle,
    this.trailing,
    this.selected = false,
  });

  final String title;
  final String? subtitle;
  final Widget? icon;
  final Widget? trailing;
  final bool selected;
  final VoidCallback onTap;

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
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _setPressed(true),
      onTapUp: (_) => _setPressed(false),
      onTapCancel: () => _setPressed(false),
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: _pressed ? GlassOverlayMetrics.pressScale : 1.0,
        duration: GlassOverlayMetrics.pressDuration,
        curve: Curves.easeOutCubic,
        child: AnimatedContainer(
          duration: _pressed ? Duration.zero : GlassOverlayMetrics.pressDuration,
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
                    color: theme.colorScheme.onSurface.withValues(alpha: .9),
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
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: GlassOverlayMetrics.titleSize,
                      ),
                    ),
                    if (widget.subtitle case final subtitle?)
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelMedium!.copyWith(
                          color: theme.colorScheme.outline,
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
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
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
          ),
          const SizedBox(height: 8),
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
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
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
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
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
                SettingOverlayRow(
                  title: entry.value,
                  selected: _tempValues.contains(entry.key),
                  onTap: () => setState(() {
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

  Widget? _trailingOf(BuildContext context, T key) {
    final pos = _tempValues[key];
    if (pos == null) {
      return null;
    }
    return Text(
      '$pos',
      style: TextStyle(
        fontSize: GlassOverlayMetrics.titleSize,
        color: Theme.of(context).colorScheme.primary,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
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
                SettingOverlayRow(
                  title: entry.value,
                  selected: _tempValues.containsKey(entry.key),
                  // The picked rows carry their position instead of a check,
                  // the way the menu shows a value on its trailing edge.
                  trailing: _trailingOf(context, entry.key),
                  onTap: () => setState(() {
                    final pos = _tempValues.remove(entry.key);
                    if (pos == null) {
                      _tempValues[entry.key] = _tempValues.length + 1;
                    } else {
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
