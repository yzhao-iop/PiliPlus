import 'package:PiliPlus/common/widgets/glass_controls.dart';
import 'package:PiliPlus/common/widgets/glass_overlay.dart';
import 'package:PiliPlus/common/widgets/glass_surface.dart';
import 'package:PiliPlus/common/widgets/glass_typography.dart';
import 'package:PiliPlus/utils/extension/num_ext.dart';
import 'package:flutter/services.dart' show TextInputFormatter;
import 'package:material_ui/material_ui.dart';

/// A slider that expands out of its settings row.
///
/// [onChanged] still runs on every step so the caller can preview live, and
/// [onDone] carries the value the user settled on.
class GlassSliderPopover extends StatefulWidget {
  const GlassSliderPopover({
    super.key,
    this.title,
    this.titleWidget,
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
  }) : assert(title != null || titleWidget != null);

  final String? title;
  final Widget? titleWidget;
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
      titleWidget: widget.titleWidget,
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
    this.title,
    this.titleWidget,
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

  final String? title;
  final Widget? titleWidget;
  final Widget description1;
  final Widget description2;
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
    required Widget description,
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
              child: DefaultTextStyle(
                style: GlassTypography.secondary(
                  context,
                  theme.textTheme.labelLarge,
                ),
                child: description,
              ),
            ),
            Text(
              _label(value),
              style: GlassTypography.accent(
                context,
                theme.textTheme.titleSmall,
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
      titleWidget: widget.titleWidget,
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
    this.title,
    this.titleWidget,
    required this.initValues,
    required this.values,
    required this.close,
    required this.onDone,
  }) : assert(title != null || titleWidget != null);

  final String? title;
  final Widget? titleWidget;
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
      titleWidget: widget.titleWidget,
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

/// A single-choice list that expands out of its settings row.
///
/// It replaces the select dialog a row used to open: the row carrying the
/// current value shows a check, and tapping another one commits and closes,
/// exactly like the dialog's tap-to-pick flow.
class GlassSingleSelectPopover<T> extends StatelessWidget {
  const GlassSingleSelectPopover({
    super.key,
    this.title,
    this.titleWidget,
    required this.value,
    required this.values,
    required this.close,
    required this.onSelected,
    this.subtitleBuilder,
    this.trailingBuilder,
    this.enabledBuilder,
  }) : assert(title != null || titleWidget != null);

  final String? title;
  final Widget? titleWidget;
  final T value;
  final List<(T, String)> values;
  final ValueChanged<T> onSelected;
  final VoidCallback close;

  /// A note under one row, e.g. the explanation the 桌面端 source carries.
  final Widget? Function(BuildContext context, T value)? subtitleBuilder;

  /// A note on the trailing edge of a row that is not the current one, e.g.
  /// the container format of a quality. The current row keeps its check.
  final Widget? Function(BuildContext context, T value)? trailingBuilder;

  /// Whether a row can be picked; a disabled row greys out and ignores taps,
  /// the way a locked quality does in the player's list.
  final bool Function(T value)? enabledBuilder;

  @override
  Widget build(BuildContext context) {
    return GlassDialogBody(
      title: title,
      titleWidget: titleWidget,
      onCancel: close,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 380),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final (key, label) in values)
                SettingOverlayRow(
                  title: label,
                  subtitleWidget: subtitleBuilder?.call(context, key),
                  trailing: key == value
                      ? null
                      : trailingBuilder?.call(context, key),
                  selected: key == value,
                  enabled: enabledBuilder?.call(key) ?? true,
                  onTap: () {
                    onSelected(key);
                    close();
                  },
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
    this.title,
    this.titleWidget,
    required this.initValues,
    required this.values,
    required this.close,
    required this.onDone,
  }) : assert(title != null || titleWidget != null);

  final String? title;
  final Widget? titleWidget;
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
      style: GlassTypography.accent(
        context,
        const TextStyle(fontSize: GlassOverlayMetrics.titleSize),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SettingPopoverBody(
      title: widget.title,
      titleWidget: widget.titleWidget,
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

/// A one-field input that expands out of its settings row.
///
/// It carries the same body, field and buttons as the input dialogs, so the
/// two paths differ only in their surface and their motion: the form grows
/// out of the row it belongs to instead of fading in over the page.
///
/// [onConfirm] returns false to keep the popover open, which is how a row
/// rejects an invalid value without opening a second dialog.
class GlassTextInputPopover extends StatefulWidget {
  const GlassTextInputPopover({
    super.key,
    required this.title,
    required this.close,
    required this.onConfirm,
    this.description,
    this.initialValue,
    this.labelText,
    this.hintText,
    this.maxLines = 1,
    this.minLines,
    this.maxLength,
    this.keyboardType,
    this.inputFormatters,
    this.autofocus = true,
    this.obscureText = false,
    this.suffixIcon,
    this.suffixText,
    this.confirmText = '保存',
    this.leadingAction,
    this.onChanged,
  });

  final String title;

  /// Closes the popover; also the 取消 button.
  final VoidCallback close;

  /// Commits the value, and closes when it returns true.
  final bool Function(String value) onConfirm;

  final String? description;
  final String? initialValue;
  final String? labelText;
  final String? hintText;
  final int maxLines;
  final int? minLines;
  final int? maxLength;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;
  final bool autofocus;

  /// Hides the text, for secrets such as an API key.
  final bool obscureText;

  final Widget? suffixIcon;
  final String? suffixText;
  final String confirmText;
  final Widget? leadingAction;
  final ValueChanged<String>? onChanged;

  @override
  State<GlassTextInputPopover> createState() => _GlassTextInputPopoverState();
}

class _GlassTextInputPopoverState extends State<GlassTextInputPopover> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialValue,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    if (widget.onConfirm(_controller.text)) {
      widget.close();
    }
  }

  @override
  Widget build(BuildContext context) {
    return GlassDialogBody(
      title: widget.title,
      onCancel: widget.close,
      onConfirm: _submit,
      confirmText: widget.confirmText,
      leadingAction: widget.leadingAction,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.description case final description?)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  description,
                  style: GlassTypography.secondary(
                    context,
                    const TextStyle(fontSize: 13),
                  ),
                ),
              ),
            GlassTextField(
              controller: _controller,
              labelText: widget.labelText,
              hintText: widget.hintText,
              maxLines: widget.maxLines,
              minLines: widget.minLines,
              maxLength: widget.maxLength,
              keyboardType: widget.keyboardType,
              inputFormatters: widget.inputFormatters,
              autofocus: widget.autofocus,
              obscureText: widget.obscureText,
              suffixIcon: widget.suffixIcon,
              suffixText: widget.suffixText,
              onChanged: widget.onChanged,
              onSubmitted: (_) => _submit(),
            ),
          ],
        ),
      ),
    );
  }
}
