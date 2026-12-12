import 'dart:math';

import 'package:PiliPlus/common/widgets/flutter/list_tile.dart';
import 'package:PiliPlus/common/widgets/glass_bottom_sheet.dart';
import 'package:PiliPlus/common/widgets/glass_overlay.dart';
import 'package:PiliPlus/common/widgets/glass_pill_button.dart';
import 'package:PiliPlus/common/widgets/glass_popover_trigger.dart';
import 'package:PiliPlus/common/widgets/scaffold/simple_scaffold.dart';
import 'package:PiliPlus/common/widgets/view_safe_area.dart';
import 'package:PiliPlus/pages/setting/widgets/glass_setting_popover.dart';
import 'package:PiliPlus/pages/setting/widgets/settings_group.dart';
import 'package:PiliPlus/pages/setting/widgets/switch_item.dart';
import 'package:PiliPlus/utils/filtering_text.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart' hide ListTile;

class PlaySpeedPage extends StatefulWidget {
  const PlaySpeedPage({super.key});

  @override
  State<PlaySpeedPage> createState() => _PlaySpeedPageState();
}

class _PlaySpeedPageState extends State<PlaySpeedPage> {
  late double playSpeedDefault = Pref.playSpeedDefault;
  late double longPressSpeedDefault = Pref.longPressSpeedDefault;
  late List<double> speedList = Pref.speedList;
  late bool enableAutoLongPressSpeed = Pref.enableAutoLongPressSpeed;
  List<({int id, String title, Icon icon})> sheetMenu = [
    (
      id: 1,
      title: '设置为默认倍速',
      icon: const Icon(
        Icons.speed,
        size: 21,
      ),
    ),
    (
      id: 2,
      title: '设置为默认长按倍速',
      icon: const Icon(
        Icons.speed_sharp,
        size: 21,
      ),
    ),
    (
      id: -1,
      title: '删除该项',
      icon: const Icon(
        Icons.delete_outline,
        size: 21,
      ),
    ),
  ];

  Box video = GStorage.video;

  // 添加自定义倍速
  void onAddSpeed() {
    showGlassInputDialog(
      context: context,
      title: '添加倍速',
      labelText: '自定义倍速',
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: FilteringText.decimal,
      confirmText: '确认',
      onConfirm: _addSpeed,
    );
  }

  /// Adds the speed to the list, rejecting a value that is not a number or
  /// that is already there.
  bool _addSpeed(String value) {
    final double val;
    try {
      val = double.parse(value);
    } catch (e) {
      SmartDialog.showToast(e.toString());
      return false;
    }
    if (speedList.contains(val)) {
      SmartDialog.showToast('该倍速已存在');
      return false;
    }
    speedList
      ..add(val)
      ..sort();
    video.put(VideoBoxKey.speedsList, speedList);
    setState(() {});
    return true;
  }

  // 设定倍速弹窗
  void showBottomSheet(ThemeData theme, int index) {
    showGlassModalBottomSheet(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      clipBehavior: Clip.hardEdge,
      constraints: BoxConstraints(
        maxWidth: min(640, MediaQuery.shortestSideOf(context)),
      ),
      builder: (context) {
        return GlassAdaptive(
          material: (context) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 10),
              ...sheetMenu.map(
                (item) => ListTile(
                  enabled: enableAutoLongPressSpeed && item.id == 2
                      ? false
                      : true,
                  onTap: () {
                    Get.back();
                    menuAction(index, item.id);
                  },
                  minLeadingWidth: 0,
                  iconColor: theme.colorScheme.onSurface,
                  leading: item.icon,
                  title: Text(
                    item.title,
                    style: const TextStyle(fontSize: 14),
                  ),
                ),
              ),
              SizedBox(height: 25 + MediaQuery.viewPaddingOf(context).bottom),
            ],
          ),
          glass: (context) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 10),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Column(
                  children: [
                    for (final item in sheetMenu)
                      SettingOverlayRow(
                        title: item.title,
                        icon: item.icon,
                        enabled: !(enableAutoLongPressSpeed && item.id == 2),
                        onTap: () {
                          Get.back();
                          menuAction(index, item.id);
                        },
                      ),
                  ],
                ),
              ),
              SizedBox(height: 25 + MediaQuery.viewPaddingOf(context).bottom),
            ],
          ),
        );
      },
    );
  }

  //
  void menuAction(int index, int id) {
    double speed = speedList[index];
    // 设置
    if (id == 1) {
      // 设置默认倍速
      playSpeedDefault = speed;
      video.put(VideoBoxKey.playSpeedDefault, playSpeedDefault);
    } else if (id == 2) {
      // 设置默认长按倍速
      longPressSpeedDefault = speed;
      video.put(VideoBoxKey.longPressSpeedDefault, longPressSpeedDefault);
    } else if (id == -1) {
      if ([
        1.0,
        playSpeedDefault,
        longPressSpeedDefault,
      ].contains(speed)) {
        SmartDialog.showToast('不支持删除默认倍速');
        return;
      }
      speedList.removeAt(index);
      video.put(VideoBoxKey.speedsList, speedList);
    }
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SimpleScaffold(
      appBar: AppBar(
        title: const Text('倍速设置'),
        actions: [
          TextButton(
            onPressed: () async {
              await video.delete(VideoBoxKey.speedsList);
              speedList = Pref.speedList;
              setState(() {});
            },
            child: const Text('重置'),
          ),
          const SizedBox(width: 16),
        ],
      ),
      body: ViewSafeArea(
        child: ListView(
          padding: .only(
            bottom: MediaQuery.viewPaddingOf(context).bottom + 100,
          ),
          children: [
            // ViewSafeArea already insets the sides, so only the group gap
            // is added here.
            Padding(
              padding: const EdgeInsets.only(left: 12, right: 12, top: 6),
              child: Text(
                '点击下方按钮设置默认（长按）倍速',
                style: TextStyle(color: theme.colorScheme.outline),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(left: 12, right: 12, top: 8),
              child: SettingsGroup(
                children: [
                  ListTile(
                    title: const Text('默认倍速'),
                    subtitle: Text(playSpeedDefault.toString()),
                  ),
                  SetSwitchItem(
                    title: '动态长按倍速',
                    subtitle: '根据默认倍速长按时自动双倍',
                    setKey: SettingBoxKey.enableAutoLongPressSpeed,
                    defaultVal: enableAutoLongPressSpeed,
                    onChanged: (val) =>
                        setState(() => enableAutoLongPressSpeed = val),
                  ),
                  if (!enableAutoLongPressSpeed)
                    ListTile(
                      title: const Text('默认长按倍速'),
                      subtitle: Text(longPressSpeedDefault.toString()),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(
                left: 14,
                right: 14,
                bottom: 10,
                top: 20,
              ),
              child: Row(
                children: [
                  Text(
                    '倍速列表',
                    style: theme.textTheme.titleMedium,
                  ),
                  const SizedBox(width: 12),
                  GlassPopoverTrigger(
                    onPressed: onAddSpeed,
                    builder: (context, toggle) => TextButton(
                      onPressed: toggle,
                      child: const Text('添加'),
                    ),
                    // The form grows out of the button that was pressed
                    // instead of fading in over the page.
                    contentBuilder: (context, close) => GlassTextInputPopover(
                      title: '添加倍速',
                      labelText: '自定义倍速',
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      inputFormatters: FilteringText.decimal,
                      confirmText: '确认',
                      close: close,
                      onConfirm: _addSpeed,
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(
                left: 18,
                right: 18,
                bottom: 30,
              ),
              child: Wrap(
                alignment: WrapAlignment.start,
                spacing: 8,
                runSpacing: 2,
                children: List.generate(
                  speedList.length,
                  (index) => GlassPopoverTrigger(
                    // The per-speed actions are a menu, so they grow out of
                    // the pill like every other menu in the settings pages
                    // instead of sliding up as a sheet.
                    onPressed: () => showBottomSheet(theme, index),
                    builder: (context, toggle) => GlassPillButton(
                      prominent: false,
                      height: 32,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      onPressed: toggle,
                      child: Text(speedList[index].toString()),
                      fallback: FilledButton.tonal(
                        style: FilledButton.styleFrom(tapTargetSize: .padded),
                        onPressed: toggle,
                        child: Text(speedList[index].toString()),
                      ),
                    ),
                    contentBuilder: (context, close) => GlassDialogBody(
                      title: '${speedList[index]} 倍速',
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (final item in sheetMenu)
                            SettingOverlayRow(
                              title: item.title,
                              icon: item.icon,
                              enabled: !(enableAutoLongPressSpeed &&
                                  item.id == 2),
                              onTap: () {
                                close();
                                menuAction(index, item.id);
                              },
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
