import 'package:PiliPlus/common/widgets/dialog/glass_dialog.dart';
import 'package:PiliPlus/common/widgets/glass_surface.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

Future<bool> showConfirmDialog({
  required BuildContext context,
  required Widget title,
  Widget? content,
  // @Deprecated('use `bool result = await showConfirmDialog()` instead')
  VoidCallback? onConfirm,
}) async {
  return await showDialog<bool>(
        context: context,
        builder: (context) {
          final glass = GlassEffect.isActive;
          final dialog = AlertDialog(
            backgroundColor: glass ? Colors.transparent : null,
            surfaceTintColor: glass ? Colors.transparent : null,
            elevation: glass ? 0 : null,
            shadowColor: glass ? Colors.transparent : null,
            insetPadding: glass ? EdgeInsets.zero : null,
            title: title,
            content: content,
            actions: [
              TextButton(
                onPressed: Get.back,
                child: Text(
                  '取消',
                  style: TextStyle(color: ColorScheme.of(context).outline),
                ),
              ),
              TextButton(
                onPressed: () {
                  Get.back(result: true);
                  onConfirm?.call();
                },
                child: const Text('确认'),
              ),
            ],
          );
          return glass ? GlassDialog(child: dialog) : dialog;
        },
      ) ??
      false;
}

Widget _statusItem({
  required bool enabled,
  required String text,
  required VoidCallback onTap,
}) {
  return ListTile(
    dense: true,
    enabled: enabled,
    title: Padding(
      padding: const EdgeInsets.only(left: 10),
      child: Text(
        '标记为 $text',
        style: const TextStyle(fontSize: 14),
      ),
    ),
    trailing: !enabled ? const Icon(size: 22, Icons.check) : null,
    onTap: onTap,
  );
}

void showPgcFollowDialog({
  required BuildContext context,
  required String type,
  required int followStatus,
  required ValueChanged<int> onUpdateStatus,
}) {
  showDialog(
    context: context,
    builder: (context) {
      final glass = GlassEffect.isActive;
      final dialog = SimpleDialog(
        clipBehavior: Clip.hardEdge,
        contentPadding: const EdgeInsets.symmetric(vertical: 12),
        backgroundColor: glass ? Colors.transparent : null,
        surfaceTintColor: glass ? Colors.transparent : null,
        elevation: glass ? 0 : null,
        shadowColor: glass ? Colors.transparent : null,
        insetPadding: glass ? EdgeInsets.zero : null,
        children: [
          ...const [
            (followStatus: 3, title: '看过'),
            (followStatus: 2, title: '在看'),
            (followStatus: 1, title: '想看'),
          ].map(
            (item) => _statusItem(
              enabled: followStatus != item.followStatus,
              text: item.title,
              onTap: () {
                Get.back();
                onUpdateStatus(item.followStatus);
              },
            ),
          ),
          ListTile(
            dense: true,
            title: Padding(
              padding: const EdgeInsets.only(left: 10),
              child: Text(
                '取消$type',
                style: const TextStyle(fontSize: 14),
              ),
            ),
            onTap: () {
              Get.back();
              onUpdateStatus(-1);
            },
          ),
        ],
      );
      return glass ? GlassDialog(child: dialog) : dialog;
    },
  );
}
