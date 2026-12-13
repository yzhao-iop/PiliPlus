import 'dart:math' as math;

import 'package:PiliPlus/common/widgets/glass_dialog.dart';
import 'package:PiliPlus/common/widgets/glass_overlay.dart';
import 'package:PiliPlus/common/widgets/glass_surface.dart';
import 'package:PiliPlus/grpc/bilibili/app/im/v1.pb.dart'
    show IMSettingType, Setting;
import 'package:PiliPlus/pages/whisper_settings/controller.dart';
import 'package:PiliPlus/pages/whisper_settings/widgets/settings_body.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

/// Opens one IM settings group as a popup instead of a second-level page.
///
/// Used when no card hosts the group, e.g. with the glass effect off or from a
/// nested row whose host cannot swap its own level.
Future<void> showWhisperSettingsDialog(
  BuildContext context, {
  required IMSettingType imSettingType,
  ValueChanged<Map<int, Setting>>? onUpdate,
}) {
  return showGlassDialog(
    context: context,
    builder: (context) => WhisperSettingsDialog(
      imSettingType: imSettingType,
      onUpdate: onUpdate,
    ),
  );
}

class WhisperSettingsDialog extends StatefulWidget {
  const WhisperSettingsDialog({
    super.key,
    required this.imSettingType,
    this.onUpdate,
  });

  final IMSettingType imSettingType;
  final ValueChanged<Map<int, Setting>>? onUpdate;

  @override
  State<WhisperSettingsDialog> createState() => _WhisperSettingsDialogState();
}

class _WhisperSettingsDialogState extends State<WhisperSettingsDialog> {
  late final String _tag;
  late final WhisperSettingsController _controller;

  @override
  void initState() {
    super.initState();
    _tag = 'whisper_settings_dialog_${widget.imSettingType.name}';
    _controller = Get.put(
      WhisperSettingsController(imSettingType: widget.imSettingType),
      tag: _tag,
    );
  }

  @override
  void dispose() {
    Get.delete<WhisperSettingsController>(tag: _tag, force: true);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GlassAdaptive(
      material: (context) => AlertDialog(
        title: Obx(() => Text(_controller.title.value)),
        contentPadding: const EdgeInsets.symmetric(vertical: 12),
        content: SizedBox(
          width: 320,
          child: SingleChildScrollView(
            child: WhisperSettingsBody(
              controller: _controller,
              onUpdate: widget.onUpdate,
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: Get.back, child: const Text('完成')),
        ],
      ),
      glass: (context) => GlassAlertDialog(
        constraints: const BoxConstraints.tightFor(
          width: GlassOverlayMetrics.popoverWidth,
        ),
        contentPadding: EdgeInsets.zero,
        content: GlassDialogBody(
          titleWidget: Obx(() => Text(_controller.title.value)),
          onConfirm: Get.back,
          confirmText: '完成',
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 460),
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: WhisperSettingsBody(
                controller: _controller,
                onUpdate: widget.onUpdate,
                glass: true,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One IM settings group as an anchored card, hosted by the control that
/// opened it: a message list's three-dot menu, or a feed page's gear.
///
/// The card grows out of the button instead of fading in over the page, and a
/// nested group swaps the rows inside the same platter rather than stacking a
/// second dialog: 返回 walks back up one level and 完成 closes the card.
class WhisperSettingsPopover extends StatefulWidget {
  const WhisperSettingsPopover({
    super.key,
    required this.close,
    this.imSettingType = IMSettingType.SETTING_TYPE_NEED_ALL,
  });

  /// Dismisses the card, e.g. after 完成.
  final VoidCallback close;

  /// The group the card opens on; the message lists start at every setting,
  /// while a feed page such as @我的 starts at its own group.
  final IMSettingType imSettingType;

  @override
  State<WhisperSettingsPopover> createState() => _WhisperSettingsPopoverState();
}

/// One settings group in the card's stack, with the controller it owns.
class _WhisperSettingsLevel {
  const _WhisperSettingsLevel({
    required this.tag,
    required this.controller,
    this.onUpdate,
  });

  final String tag;
  final WhisperSettingsController controller;
  final ValueChanged<Map<int, Setting>>? onUpdate;

  void dispose() {
    Get.delete<WhisperSettingsController>(tag: tag, force: true);
  }
}

class _WhisperSettingsPopoverState extends State<WhisperSettingsPopover> {
  /// Tags every level of every card apart, so a card opened while the last one
  /// is still morphing out cannot delete the new card's controllers.
  static int _cards = 0;
  final int _card = _cards++;

  /// Every level this card created, so all of them are released with it;
  /// [_depth] is the one on screen.
  final List<_WhisperSettingsLevel> _levels = [];
  int _depth = 0;

  @override
  void initState() {
    super.initState();
    _levels.add(_create(widget.imSettingType, null));
  }

  @override
  void dispose() {
    for (final level in _levels) {
      level.dispose();
    }
    super.dispose();
  }

  _WhisperSettingsLevel _create(
    IMSettingType imSettingType,
    ValueChanged<Map<int, Setting>>? onUpdate,
  ) {
    final tag = 'whisper_settings_popover_${_card}_'
        '${_levels.length}_${imSettingType.name}';
    return _WhisperSettingsLevel(
      tag: tag,
      controller: Get.put(
        WhisperSettingsController(imSettingType: imSettingType),
        tag: tag,
      ),
      onUpdate: onUpdate,
    );
  }

  void _push(
    IMSettingType imSettingType,
    ValueChanged<Map<int, Setting>> onUpdate,
  ) {
    setState(() {
      _levels.add(_create(imSettingType, onUpdate));
      _depth = _levels.length - 1;
    });
  }

  void _pop() {
    if (_depth == 0) {
      widget.close();
    } else {
      setState(() => _depth--);
    }
  }

  @override
  Widget build(BuildContext context) {
    final level = _levels[_depth];
    final mediaQuery = MediaQuery.of(context);
    // The platter is clamped to the safe areas, so the rows have to fit the
    // screen they land on: a fixed 460 would be cut instead of scrolling on a
    // short one.
    final maxBodyHeight = math.max(
      200.0,
      math.min(
        460.0,
        mediaQuery.size.height -
            mediaQuery.padding.vertical -
            mediaQuery.viewInsets.bottom -
            160,
      ),
    );
    return GlassDialogBody(
      key: ValueKey(level.tag),
      titleWidget: Obx(() => Text(level.controller.title.value)),
      onCancel: _pop,
      cancelText: _depth > 0 ? '返回' : '取消',
      onConfirm: widget.close,
      confirmText: '完成',
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxBodyHeight),
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: WhisperSettingsBody(
            controller: level.controller,
            onUpdate: level.onUpdate,
            glass: true,
            onOpenSubSettings: _push,
          ),
        ),
      ),
    );
  }
}
