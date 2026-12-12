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
