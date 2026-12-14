import 'package:PiliPlus/common/widgets/glass_dialog.dart';
import 'package:PiliPlus/common/widgets/glass_overlay.dart';
import 'package:PiliPlus/common/widgets/glass_surface.dart';
import 'package:PiliPlus/common/widgets/radio_widget.dart';
import 'package:PiliPlus/models/common/user_tag.dart';
import 'package:PiliPlus/utils/user_tag_store.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

/// Picks a local label for [mid] and returns it, or null when cancelled.
///
/// The caller applies the tag: the comment menu also removes the comment from
/// the list, while the blacklist page only refreshes itself. Passing
/// [onUnblock] adds a 解除屏蔽 action that drops both the label and the block.
Future<UserTag?> showUserTagPicker({
  required BuildContext context,
  required int mid,
  String? name,
  VoidCallback? onUnblock,
}) {
  UserTag? selected = UserTagStore.of(mid)?.tag;

  void confirm() {
    if (selected == null) {
      SmartDialog.showToast('请选择标签');
      return;
    }
    Get.back(result: selected);
  }

  void unblock() {
    Get.back();
    onUnblock?.call();
  }

  final subtitle = name != null && name.isNotEmpty ? '$name($mid)' : null;

  return showGlassDialog<UserTag>(
    context: context,
    builder: (context) => GlassAdaptive(
      material: (context) => AlertDialog(
        title: const Text('标记该用户'),
        content: Builder(
          builder: (context) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (subtitle case final text?)
                Padding(
                  padding: const EdgeInsets.only(left: 22, bottom: 4),
                  child: Text(
                    text,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      color: ColorScheme.of(context).outline,
                    ),
                  ),
                ),
              RadioGroup<UserTag>(
                groupValue: selected,
                onChanged: (value) {
                  selected = value;
                  (context as Element).markNeedsBuild();
                },
                child: WrapRadioOptionsGroup<UserTag>(
                  groupTitle: '',
                  options: {for (final tag in UserTag.values) tag: tag.label},
                ),
              ),
            ],
          ),
        ),
        actions: [
          if (onUnblock != null)
            TextButton(
              onPressed: unblock,
              child: Text(
                '解除屏蔽',
                style: TextStyle(color: ColorScheme.of(context).error),
              ),
            ),
          TextButton(
            onPressed: Get.back,
            child: Text(
              '取消',
              style: TextStyle(color: ColorScheme.of(context).outline),
            ),
          ),
          TextButton(onPressed: confirm, child: const Text('确定')),
        ],
      ),
      glass: (context) => GlassAlertDialog(
        constraints: const BoxConstraints.tightFor(
          width: GlassOverlayMetrics.popoverWidth,
        ),
        contentPadding: EdgeInsets.zero,
        content: GlassDialogBody(
          title: '标记该用户',
          leadingAction: onUnblock == null
              ? null
              : TextButton(
                  onPressed: unblock,
                  child: Text(
                    '解除屏蔽',
                    style: TextStyle(color: ColorScheme.of(context).error),
                  ),
                ),
          onCancel: Get.back,
          onConfirm: confirm,
          child: Builder(
            builder: (context) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (subtitle case final text?)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                    child: Text(
                      text,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        color: ColorScheme.of(context).outline,
                      ),
                    ),
                  ),
                for (final tag in UserTag.values)
                  SettingOverlayRow(
                    title: tag.label,
                    selected: selected == tag,
                    onTap: () {
                      selected = tag;
                      (context as Element).markNeedsBuild();
                    },
                  ),
                const SizedBox(height: 4),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
