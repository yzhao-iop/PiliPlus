import 'dart:io' show Platform;

import 'package:PiliPlus/common/widgets/custom_icon.dart';
import 'package:PiliPlus/common/widgets/glass_dialog.dart';
import 'package:PiliPlus/common/widgets/glass_overlay.dart';
import 'package:PiliPlus/grpc/reply.dart';
import 'package:PiliPlus/models/common/reply/reply_sort_type.dart';
import 'package:PiliPlus/pages/setting/models/model.dart';
import 'package:PiliPlus/pages/setting/widgets/glass_setting_popover.dart';
import 'package:PiliPlus/pages/setting/widgets/slider_dialog.dart';
import 'package:PiliPlus/pages/video/reply/widgets/reply_item_grpc.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:flutter/services.dart' show FilteringTextInputFormatter;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:get/get.dart';
import 'package:material_design_icons_flutter/material_design_icons_flutter.dart';
import 'package:material_ui/material_ui.dart' hide RefreshIndicator;

List<SettingsModel> get replySettings => [
  const SwitchModel(
    title: '显示视频评论',
    leading: Icon(MdiIcons.commentTextOutline),
    setKey: SettingBoxKey.showVideoReply,
    defaultVal: true,
  ),
  const SwitchModel(
    title: '显示番剧评论',
    leading: Icon(MdiIcons.commentTextOutline),
    setKey: SettingBoxKey.showBangumiReply,
    defaultVal: true,
  ),
  NormalModel(
    title: '评论折叠行数',
    subtitle: '0行为不折叠',
    leading: const Icon(Icons.compress),
    getTrailing: (theme) => Text(
      '${ReplyItemGrpc.replyLengthLimit}行',
      style: theme.textTheme.titleSmall,
    ),
    onTap: _showReplyLengthDialog,
    popoverBuilder: (context, close, setState) => GlassTextInputPopover(
      title: '评论折叠行数',
      close: close,
      initialValue: ReplyItemGrpc.replyLengthLimit.toString(),
      keyboardType: TextInputType.number,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      suffixText: '行',
      onConfirm: (value) => _saveReplyLength(value, setState),
    ),
  ),
  const SwitchModel(
    title: '记录评论',
    leading: Icon(Icons.message_outlined),
    setKey: SettingBoxKey.saveReply,
    defaultVal: true,
    needReboot: true,
  ),
  const SwitchModel(
    title: '发评反诈',
    subtitle: '发送评论后检查评论是否可见',
    leading: Icon(CustomIcons.shield_reply),
    setKey: SettingBoxKey.enableCommAntifraud,
    defaultVal: false,
  ),
  if (Platform.isAndroid)
    const SwitchModel(
      title: '使用「哔哩发评反诈」检查评论',
      leading: Icon(
        FontAwesomeIcons.b,
        size: 22,
      ),
      setKey: SettingBoxKey.biliSendCommAntifraud,
      defaultVal: false,
    ),
  SwitchModel(
    title: '屏蔽带货评论',
    leading: const Icon(CustomIcons.shopping_bag_not_interested),
    setKey: SettingBoxKey.antiGoodsReply,
    defaultVal: false,
    onChanged: (value) => ReplyGrpc.antiGoodsReply = value,
  ),
  NormalModel(
    title: '屏蔽评论@数量',
    getSubtitle: _replyAtBlockSubtitle,
    leading: const Icon(Icons.pin_outlined),
    onTap: _showReplyAtBlockDialog,
    popoverBuilder: (context, close, setState) => GlassTextInputPopover(
      title: '屏蔽@的数量',
      close: close,
      initialValue: Pref.blockReplyAtCount?.toString(),
      keyboardType: TextInputType.number,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      leadingAction: TextButton(
        onPressed: () {
          _applyReplyAtBlock(null, setState);
          close();
        },
        child: const Text('禁用'),
      ),
      onConfirm: (value) {
        try {
          final count = int.parse(value);
          _applyReplyAtBlock(count > 0 ? count : null, setState);
          return true;
        } catch (e) {
          SmartDialog.showToast(e.toString());
          return false;
        }
      },
    ),
  ),
  const SwitchModel(
    title: '屏蔽只包含@的评论',
    leading: Icon(Icons.alternate_email),
    setKey: SettingBoxKey.blockAtOnlyReply,
    onChanged: _onBlockAtOnlyReplyChanged,
  ),
  const SwitchModel(
    title: '屏蔽复制简介评论',
    leading: Icon(Icons.summarize),
    setKey: SettingBoxKey.filterIntro,
    defaultVal: false,
  ),
  getBanWordModel(
    title: '评论关键词过滤',
    key: SettingBoxKey.banWordForReply,
    onChanged: (value) {
      ReplyGrpc.replyRegExp = value;
      ReplyGrpc.enableFilter = value.pattern.isNotEmpty;
    },
  ),
  NormalModel(
    title: '线程式评论折叠阈值',
    getSubtitle: () => '当前：「${Pref.foldDepth}」，0为不折叠',
    leading: const Icon(Icons.compress),
    onTap: _showReplyDepthDialog,
    popoverBuilder: (context, close, setState) => GlassSliderPopover(
      title: '线程式评论折叠阈值',
      value: Pref.foldDepth.toDouble(),
      min: 0,
      max: 18,
      divisions: 19,
      precise: 0,
      close: close,
      onDone: (res) {
        GStorage.setting.put(SettingBoxKey.foldDepth, res.toInt());
        setState();
      },
    ),
  ),
  SwitchModel(
    title: '评论区搜索关键词',
    subtitle: '展示评论区搜索关键词',
    leading: const Icon(Icons.search_outlined),
    setKey: SettingBoxKey.enableWordRe,
    defaultVal: false,
    onChanged: (value) => ReplyItemGrpc.enableWordRe = value,
  ),
  const SwitchModel(
    title: '默认展示评论区',
    subtitle: '在视频详情页默认切换至评论区页（仅Tab型布局）',
    leading: Icon(Icons.mode_comment_outlined),
    setKey: SettingBoxKey.defaultShowComment,
    defaultVal: false,
  ),
  PopupModel(
    title: '评论展示',
    leading: const Icon(Icons.whatshot_outlined),
    value: () => Pref.replySortType,
    items: ReplySortType.values.take(2),
    onSelected: (value, setState) => GStorage.setting
        .put(SettingBoxKey.replySortType, value.index)
        .whenComplete(setState),
  ),
  PopupModel(
    title: '楼中楼评论展示',
    leading: const Icon(Icons.subdirectory_arrow_right_outlined),
    value: () => Pref.reply2SortType,
    items: ReplySortType.values.take(2),
    onSelected: (value, setState) => GStorage.setting
        .put(SettingBoxKey.reply2SortType, value.index)
        .whenComplete(setState),
  ),
];

void _showReplyLengthDialog(BuildContext context, VoidCallback setState) {
  showGlassInputDialog(
    context: context,
    title: '评论折叠行数',
    initialValue: ReplyItemGrpc.replyLengthLimit.toString(),
    keyboardType: TextInputType.number,
    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
    suffixText: '行',
    onConfirm: (value) => _saveReplyLength(value, setState),
  );
}

bool _saveReplyLength(String value, VoidCallback setState) {
  try {
    final val = int.parse(value);
    ReplyItemGrpc.replyLengthLimit = val == 0 ? null : val;
    GStorage.setting
        .put(SettingBoxKey.replyLengthLimit, val)
        .whenComplete(setState);
    return true;
  } catch (e) {
    SmartDialog.showToast(e.toString());
    return false;
  }
}

String _replyAtBlockSubtitle() {
  final blockReplyAtCount = Pref.blockReplyAtCount;
  if (blockReplyAtCount == null) {
    return '禁用';
  }
  return '屏蔽$blockReplyAtCount个@及以上的评论';
}

void _applyReplyAtBlock(int? value, VoidCallback setState) {
  ReplyGrpc.blockReplyAtCount = value;
  GStorage.setting
      .put(SettingBoxKey.blockReplyAtCount, value)
      .whenComplete(setState);
}

Future<void> _showReplyAtBlockDialog(
  BuildContext context,
  VoidCallback setState,
) async {
  await showGlassInputDialog(
    context: context,
    title: '屏蔽@的数量',
    initialValue: Pref.blockReplyAtCount?.toString(),
    keyboardType: TextInputType.number,
    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
    leadingActionText: '禁用',
    onLeadingAction: () => _applyReplyAtBlock(null, setState),
    onConfirm: (value) {
      try {
        final count = int.parse(value);
        _applyReplyAtBlock(count > 0 ? count : null, setState);
        return true;
      } catch (e) {
        SmartDialog.showToast(e.toString());
        return false;
      }
    },
  );
}

void _onBlockAtOnlyReplyChanged(bool value) =>
    ReplyGrpc.blockAtOnlyReply = value;

Future<void> _showReplyDepthDialog(
  BuildContext context,
  VoidCallback setState,
) async {
  final res = await showGlassDialog<double>(
    context: context,
    builder: (context) => SliderDialog(
      title: const Text('线程式评论折叠阈值'),
      min: 0,
      max: 18,
      divisions: 19,
      precise: 0,
      value: Pref.foldDepth.toDouble(),
    ),
  );
  if (res != null) {
    GStorage.setting.put(SettingBoxKey.foldDepth, res.toInt());
    setState();
  }
}
