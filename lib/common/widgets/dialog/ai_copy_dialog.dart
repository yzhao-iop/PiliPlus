import 'package:PiliPlus/common/widgets/glass_dialog.dart';
import 'package:PiliPlus/common/widgets/glass_overlay.dart';
import 'package:PiliPlus/common/widgets/glass_surface.dart';
import 'package:PiliPlus/utils/ai_copy_service.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

/// What the user picked in [showAiCopyResultDialog].
enum AiCopyAction {
  /// Label the uploader as 疑似 AI 文案.
  tag,

  /// Ask the endpoint again, ignoring the cached score.
  retry,
}

/// Shows the score and the reason, with an action to label the uploader.
///
/// [canTag] is false when the uploader is already labelled or unknown, which
/// leaves only 重新检测 and 关闭.
Future<AiCopyAction?> showAiCopyResultDialog({
  required BuildContext context,
  required AiCopyResult result,
  required String ownerName,
  required bool canTag,
}) {
  void retry() => Get.back(result: AiCopyAction.retry);
  void tag() => Get.back(result: AiCopyAction.tag);

  Widget body(BuildContext context, EdgeInsets padding) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final color = result.isSuspicious
        ? colorScheme.error
        : colorScheme.primary;
    return Padding(
      padding: padding,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                '${result.score}',
                style: TextStyle(
                  fontSize: 30,
                  fontWeight: FontWeight.w600,
                  color: color,
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(left: 2),
                child: Text(
                  '分',
                  style: TextStyle(fontSize: 13, color: color),
                ),
              ),
              const Spacer(),
              Text(
                result.isSuspicious ? '疑似 AI 文案' : '不像 AI 文案',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: color,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            result.reason.isEmpty ? '模型未给出理由' : result.reason,
            style: TextStyle(
              fontSize: 13,
              height: 1.5,
              color: colorScheme.onSurfaceVariant,
            ),
          ),
          if (ownerName.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              'UP 主：$ownerName',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 13, color: colorScheme.outline),
            ),
          ],
        ],
      ),
    );
  }

  return showGlassDialog<AiCopyAction>(
    context: context,
    builder: (context) => GlassAdaptive(
      material: (context) => AlertDialog(
        title: const Text('AI 文案检测'),
        content: body(context, EdgeInsets.zero),
        actions: [
          TextButton(
            onPressed: retry,
            child: Text(
              '重新检测',
              style: TextStyle(color: ColorScheme.of(context).outline),
            ),
          ),
          TextButton(
            onPressed: Get.back,
            child: Text(
              '关闭',
              style: TextStyle(color: ColorScheme.of(context).outline),
            ),
          ),
          if (canTag)
            TextButton(onPressed: tag, child: const Text('标记 UP 主')),
        ],
      ),
      glass: (context) => GlassAlertDialog(
        constraints: const BoxConstraints.tightFor(
          width: GlassOverlayMetrics.popoverWidth,
        ),
        contentPadding: EdgeInsets.zero,
        content: GlassDialogBody(
          title: 'AI 文案检测',
          leadingAction: TextButton(
            onPressed: retry,
            child: Text(
              '重新检测',
              style: TextStyle(color: ColorScheme.of(context).outline),
            ),
          ),
          cancelText: '关闭',
          onCancel: Get.back,
          confirmText: '标记 UP 主',
          onConfirm: canTag ? tag : null,
          child: body(context, const EdgeInsets.fromLTRB(16, 0, 16, 4)),
        ),
      ),
    ),
  );
}
