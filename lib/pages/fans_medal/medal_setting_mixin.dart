import 'package:PiliPlus/common/widgets/glass_dialog.dart';
import 'package:PiliPlus/common/widgets/glass_overlay.dart';
import 'package:PiliPlus/common/widgets/glass_switch.dart';
import 'package:PiliPlus/models_new/live/live_config_plugs/data.dart';
import 'package:PiliPlus/pages/fans_medal/controller.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:material_ui/material_ui.dart';

mixin MedalSettingMixin<T extends StatefulWidget> on State<T> {
  FansMedalController get medalController;
  ThemeData? get pageTheme => null;

  Future<void> showMedalSettingDialog() async {
    if (medalController.config == null) {
      final res = await medalController.getConfigPlus();
      if (!res || !mounted) return;
    }
    final config = medalController.config!;
    showGlassDialog(
      context: context,
      builder: (context) {
        void onChanged(String key, bool value) => medalController
            .setConfigPlus(key: key, status: !value)
            .then((success) {
              if (success && context.mounted) {
                (context as Element).markNeedsBuild();
              }
            });

        final spaceMedal = !config.closeSpaceMedal;
        final wallMedal = spaceMedal && !config.onlyShowWearing;

        final child = GlassAdaptive(
          material: (context) => GlassSimpleDialog(
            clipBehavior: .hardEdge,
            title: const Text('展示设置'),
            children: [
              ListTile(
                dense: true,
                title: const Text(
                  '个人空间公开显示佩戴的粉丝勋章',
                  style: TextStyle(fontSize: 14),
                ),
                trailing: GlassToggleSwitch(
                  value: spaceMedal,
                  onChanged: (value) =>
                      onChanged(ConfigPlusData.kCloseSpaceMedalKey, value),
                ),
              ),
              ListTile(
                dense: true,
                title: const Text(
                  '勋章墙公开显示所有的粉丝勋章',
                  style: TextStyle(fontSize: 14),
                ),
                subtitle: const Text('关闭后，勋章墙仅显示佩戴中的勋章'),
                trailing: GlassToggleSwitch(
                  value: wallMedal,
                  onChanged: (value) => spaceMedal
                      ? onChanged(ConfigPlusData.kOnlyShowWearingKey, value)
                      : SmartDialog.showToast('需先开启"个人空间公开显示佩戴的粉丝勋章"'),
                ),
              ),
            ],
          ),
          glass: (context) => GlassSimpleDialog(
            clipBehavior: .hardEdge,
            title: const Text('展示设置'),
            contentPadding: const .symmetric(vertical: 8),
            children: [
              SettingOverlayRow(
                title: '个人空间公开显示佩戴的粉丝勋章',
                onTap: () =>
                    onChanged(ConfigPlusData.kCloseSpaceMedalKey, spaceMedal),
                trailing: GlassToggleSwitch(
                  value: spaceMedal,
                  onChanged: (value) =>
                      onChanged(ConfigPlusData.kCloseSpaceMedalKey, value),
                ),
              ),
              SettingOverlayRow(
                title: '勋章墙公开显示所有的粉丝勋章',
                subtitleWidget: const Text('关闭后，勋章墙仅显示佩戴中的勋章'),
                onTap: () => spaceMedal
                    ? onChanged(ConfigPlusData.kOnlyShowWearingKey, wallMedal)
                    : SmartDialog.showToast('需先开启"个人空间公开显示佩戴的粉丝勋章"'),
                trailing: GlassToggleSwitch(
                  value: wallMedal,
                  onChanged: (value) => spaceMedal
                      ? onChanged(ConfigPlusData.kOnlyShowWearingKey, value)
                      : SmartDialog.showToast('需先开启"个人空间公开显示佩戴的粉丝勋章"'),
                ),
              ),
            ],
          ),
        );
        final theme = pageTheme;
        if (theme != null) {
          return Theme(data: theme, child: child);
        }
        return child;
      },
    );
  }
}
