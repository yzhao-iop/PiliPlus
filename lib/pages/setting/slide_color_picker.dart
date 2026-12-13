import 'package:PiliPlus/common/widgets/glass_controls.dart';
import 'package:PiliPlus/utils/danmaku_utils.dart';
import 'package:flutter/services.dart'
    show LengthLimitingTextInputFormatter, FilteringTextInputFormatter;
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class SlideColorPicker extends StatefulWidget {
  const SlideColorPicker({
    super.key,
    required this.color,
    this.onChanged,
    this.onPreview,
    this.showActions = true,
    this.showResetBtn = false,
  });

  final Color color;

  /// Called with the committed colour, or null for a reset, when the picker's
  /// own 重置/取消/确定 row is used. Unused when [showActions] is false.
  final Function(Color? color)? onChanged;

  /// Called on every change, so a host that draws its own action row can show
  /// the colour live and commit it itself.
  final ValueChanged<Color>? onPreview;

  /// Whether the picker draws its own 重置/取消/确定 row.
  ///
  /// A settings popover passes its own row through `GlassDialogBody`. The
  /// picker's buttons close with `Get.back()`, which dismisses the page route
  /// rather than an in-tree popover, so they must not be drawn there.
  final bool showActions;

  final bool showResetBtn;

  @override
  State<SlideColorPicker> createState() => _SlideColorPickerState();
}

class _SlideColorPickerState extends State<SlideColorPicker> {
  late int _rgb;
  late final TextEditingController _textController;

  @override
  void initState() {
    super.initState();
    _rgb = widget.color.toARGB32() & 0xFFFFFF;
    _textController = TextEditingController(text: _convert);
  }

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  String get _convert => _rgb.toRadixString(16).toUpperCase().padLeft(6, '0');

  /// Reports the colour in the sliders to a host that previews it live.
  void _preview() => widget.onPreview?.call(DmUtils.decimalToColor(_rgb));

  Widget _slider({
    required String title,
    required int value,
    required ValueChanged<double> onChanged,
  }) {
    return Row(
      children: [
        const SizedBox(width: 16),
        SizedBox(
          width: MediaQuery.textScalerOf(context).scale(16),
          child: Text(title),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: GlassSliderControl(
            padding: EdgeInsets.zero,
            min: 0,
            max: 255,
            divisions: 255,
            value: value.toDouble(),
            onChanged: onChanged,
          ),
        ),
        const SizedBox(width: 12),
        SizedBox(
          width: MediaQuery.textScalerOf(context).scale(25) + 16,
          child: Text(
            value.toString(),
            textAlign: TextAlign.start,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            height: 100,
            color: DmUtils.decimalToColor(_rgb),
          ),
          const SizedBox(height: 10),
          IntrinsicWidth(
            child: TextField(
              inputFormatters: [
                LengthLimitingTextInputFormatter(6),
                FilteringTextInputFormatter.allow(RegExp('[0-9a-fA-F]')),
              ],
              controller: _textController,
              decoration: const InputDecoration(
                isDense: true,
                prefixText: '#',
                contentPadding: EdgeInsets.zero,
              ),
              onChanged: (value) {
                _textController.text = value.toUpperCase();
                if (value.length == 6) {
                  setState(() {
                    _rgb = int.tryParse(value, radix: 16) ?? 0;
                  });
                  _preview();
                }
              },
            ),
          ),
          _slider(
            title: 'R',
            value: _rgb >> 16,
            onChanged: (value) {
              setState(() {
                _rgb = _rgb.setByte(value.round(), 16);
                _textController.text = _convert;
              });
              _preview();
            },
          ),
          _slider(
            title: 'G',
            value: (_rgb >> 8) & 0xFF,
            onChanged: (value) {
              setState(() {
                _rgb = _rgb.setByte(value.round(), 8);
                _textController.text = _convert;
              });
              _preview();
            },
          ),
          _slider(
            title: 'B',
            value: _rgb & 0xFF,
            onChanged: (value) {
              setState(() {
                _rgb = _rgb.setByte(value.round(), 0);
                _textController.text = _convert;
              });
              _preview();
            },
          ),
          if (widget.showActions)
            Row(
              children: [
                if (widget.showResetBtn) ...[
                  const SizedBox(width: 16),
                  TextButton(
                    onPressed: () {
                      Get.back();
                      widget.onChanged?.call(null);
                    },
                    child: const Text('重置'),
                  ),
                ],
                const Spacer(),
                TextButton(
                  onPressed: Get.back,
                  child: Text(
                    '取消',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.outline,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () {
                    Get.back();
                    widget.onChanged?.call(DmUtils.decimalToColor(_rgb));
                  },
                  child: const Text('确定'),
                ),
                const SizedBox(width: 16),
              ],
            ),
        ],
      ),
    );
  }
}

extension on int {
  @pragma("vm:prefer-inline")
  int setByte(int value, int shift) =>
      (this & ~(0xFF << shift)) | (value << shift);
}
