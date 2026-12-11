import 'package:PiliPlus/common/widgets/glass_dialog.dart';
import 'package:PiliPlus/common/widgets/glass_surface.dart';
import 'package:get/get.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:material_ui/material_ui.dart';

Future<bool> showConfirmDialog({
  required BuildContext context,
  required Widget title,
  Widget? content,
  // @Deprecated('use `bool result = await showConfirmDialog()` instead')
  VoidCallback? onConfirm,
}) async {
  if (GlassEffect.isActive) {
    // Use the package's own alert route instead of Material's `showDialog`:
    // it pushes a `CupertinoDialogRoute` whose transition drives the glass
    // shader's visibility (never an `OpacityLayer` over the backdrop filter)
    // and renders the iOS 26/27 platter with the full frost cloud and native
    // label colors, so the message stays readable over live content.
    final titleText = title is Text ? title.data : null;
    final result = await GlassDialog.show<bool>(
      context: context,
      barrierDismissible: true,
      settings: glassOverlaySettings(context),
      title: titleText,
      content: titleText != null ? content : _glassDialogBody(title, content),
      actions: [
        GlassDialogAction(label: '取消', onPressed: Get.back),
        GlassDialogAction(
          label: '确认',
          isPrimary: true,
          onPressed: () {
            Get.back(result: true);
            onConfirm?.call();
          },
        ),
      ],
    );
    return result ?? false;
  }
  return await showDialog<bool>(
        context: context,
        builder: (context) {
          final actions = <Widget>[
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
          ];
          return GlassAlertDialog(
            title: title,
            content: content,
            actions: actions,
          );
        },
      ) ??
      false;
}

/// Body for the glass alert when [title] is not a plain [Text] and cannot be
/// passed as the platter's title string.
Widget _glassDialogBody(Widget title, Widget? content) {
  final Widget titleWidget = DefaultTextStyle.merge(
    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
    child: title,
  );
  if (content == null) return titleWidget;
  return Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      titleWidget,
      const SizedBox(height: 12),
      content,
    ],
  );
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
  if (GlassEffect.isActive) {
    showGlassConfirmationDialog<void>(
      context: context,
      settings: glassOverlaySettings(context),
      cancelLabel: '取消',
      actions: [
        for (final item in const [
          (followStatus: 3, title: '看过'),
          (followStatus: 2, title: '在看'),
          (followStatus: 1, title: '想看'),
        ])
          GlassConfirmationDialogAction(
            label: item.title,
            icon: followStatus == item.followStatus
                ? const Icon(Icons.check)
                : null,
            onPressed: followStatus == item.followStatus
                ? null
                : () => onUpdateStatus(item.followStatus),
          ),
        GlassConfirmationDialogAction(
          label: '取消$type',
          onPressed: () => onUpdateStatus(-1),
        ),
      ],
    );
    return;
  }
  showDialog(
    context: context,
    builder: (context) {
      final children = <Widget>[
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
      ];
      return GlassSimpleDialog(
        clipBehavior: Clip.hardEdge,
        contentPadding: const EdgeInsets.symmetric(vertical: 12),
        children: children,
      );
    },
  );
}
