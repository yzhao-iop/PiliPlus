import 'dart:math' show max;

import 'package:PiliPlus/common/widgets/custom_icon.dart';
import 'package:PiliPlus/common/widgets/glass_overlay.dart';
import 'package:PiliPlus/pages/setting/models/model.dart';
import 'package:PiliPlus/pages/setting/widgets/glass_setting_popover.dart';
import 'package:PiliPlus/utils/extension/num_ext.dart';
import 'package:PiliPlus/utils/filtering_text.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_design_icons_flutter/material_design_icons_flutter.dart';
import 'package:material_ui/material_ui.dart' hide RefreshIndicator;

List<SettingsModel> get dmSettings => [
  const SwitchModel(
    title: '弹幕开关',
    subtitle: '是否展示弹幕',
    leading: Icon(CustomIcons.dm_settings),
    setKey: SettingBoxKey.enableShowDanmaku,
    defaultVal: true,
  ),
  if (PlatformUtils.isMobile)
    const SwitchModel(
      title: '启用点击弹幕',
      subtitle: '点击弹幕悬停，支持点赞、复制、举报操作',
      leading: Icon(Icons.touch_app_outlined),
      setKey: SettingBoxKey.enableTapDm,
      defaultVal: true,
    ),
  NormalModel(
    title: '弹幕行高',
    subtitle: '默认1.6',
    leading: const Icon(CustomIcons.dm_settings),
    getTrailing: (theme) => Text(
      Pref.danmakuLineHeight.toString(),
      style: theme.textTheme.titleSmall,
    ),
    onTap: _showDmHeightDialog,
    popoverBuilder: (context, close, setState) => _dmHeightPopover(
      close: close,
      onConfirm: (value) => _saveDmHeight(value, setState),
    ),
  ),
  const SwitchModel(
    title: '显示会员彩色弹幕',
    leading: Icon(MdiIcons.gradientHorizontal),
    setKey: SettingBoxKey.showVipDanmaku,
    defaultVal: true,
  ),
  const SwitchModel(
    title: '合并弹幕',
    subtitle: '合并一段时间内获取到的相同弹幕',
    leading: Icon(Icons.merge),
    setKey: SettingBoxKey.mergeDanmaku,
    defaultVal: false,
  ),
];

void _showDmHeightDialog(BuildContext context, VoidCallback setState) {
  showGlassInputDialog(
    context: context,
    title: '弹幕行高',
    initialValue: Pref.danmakuLineHeight.toString(),
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    inputFormatters: FilteringText.decimal,
    onConfirm: (value) => _saveDmHeight(value, setState),
  );
}

GlassTextInputPopover _dmHeightPopover({
  required VoidCallback close,
  required bool Function(String value) onConfirm,
}) {
  return GlassTextInputPopover(
    title: '弹幕行高',
    close: close,
    initialValue: Pref.danmakuLineHeight.toString(),
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    inputFormatters: FilteringText.decimal,
    onConfirm: onConfirm,
  );
}

bool _saveDmHeight(String value, VoidCallback setState) {
  try {
    final val = max(1.0, double.parse(value).toPrecision(1));
    GStorage.setting
        .put(SettingBoxKey.danmakuLineHeight, val)
        .whenComplete(setState);
    return true;
  } catch (e) {
    SmartDialog.showToast(e.toString());
    return false;
  }
}
