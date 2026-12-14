import 'dart:io';
import 'dart:math' as math;

import 'package:PiliPlus/common/widgets/color_palette.dart';
import 'package:PiliPlus/common/widgets/custom_toast.dart';
import 'package:PiliPlus/common/widgets/dialog/dialog.dart';
import 'package:PiliPlus/common/widgets/emote_tooltip.dart'
    show enableEmoteTooltip;
import 'package:PiliPlus/common/widgets/glass_controls.dart';
import 'package:PiliPlus/common/widgets/glass_dialog.dart';
import 'package:PiliPlus/common/widgets/glass_overlay.dart';
import 'package:PiliPlus/common/widgets/image/network_img_layer.dart';
import 'package:PiliPlus/common/widgets/pendant_avatar.dart';
import 'package:PiliPlus/common/widgets/scale_app.dart';
import 'package:PiliPlus/common/widgets/scroll_physics.dart'
    show kSpringDescription;
import 'package:PiliPlus/common/widgets/stateful_builder.dart';
import 'package:PiliPlus/models/common/bar_hide_type.dart';
import 'package:PiliPlus/models/common/dynamic/dynamic_badge_mode.dart';
import 'package:PiliPlus/models/common/dynamic/up_panel_position.dart';
import 'package:PiliPlus/models/common/home_tab_type.dart';
import 'package:PiliPlus/models/common/member/tab_type.dart';
import 'package:PiliPlus/models/common/mine_tab_type.dart';
import 'package:PiliPlus/models/common/msg/msg_unread_type.dart';
import 'package:PiliPlus/models/common/nav_bar_config.dart';
import 'package:PiliPlus/models/common/theme/theme_color_type.dart';
import 'package:PiliPlus/models/common/theme/theme_type.dart';
import 'package:PiliPlus/pages/main/controller.dart';
import 'package:PiliPlus/pages/mine/controller.dart';
import 'package:PiliPlus/pages/setting/models/model.dart';
import 'package:PiliPlus/pages/setting/slide_color_picker.dart';
import 'package:PiliPlus/pages/setting/widgets/dual_slider_dialog.dart';
import 'package:PiliPlus/pages/setting/widgets/glass_setting_popover.dart';
import 'package:PiliPlus/pages/setting/widgets/multi_select_dialog.dart';
import 'package:PiliPlus/pages/setting/widgets/ordered_multi_select_dialog.dart';
import 'package:PiliPlus/pages/setting/widgets/slider_dialog.dart';
import 'package:PiliPlus/plugin/pl_player/utils/fullscreen.dart';
import 'package:PiliPlus/utils/extension/file_ext.dart';
import 'package:PiliPlus/utils/extension/get_ext.dart';
import 'package:PiliPlus/utils/extension/num_ext.dart';
import 'package:PiliPlus/utils/extension/theme_ext.dart';
import 'package:PiliPlus/utils/global_data.dart';
import 'package:PiliPlus/utils/path_utils.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:PiliPlus/utils/theme_utils.dart';
import 'package:flutter/services.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_design_icons_flutter/material_design_icons_flutter.dart';
import 'package:material_ui/material_ui.dart' hide StatefulBuilder;
import 'package:path/path.dart' as path;
import 'package:PiliPlus/common/widgets/glass_switch.dart';

List<SettingsModel> get styleSettings => [
  if (PlatformUtils.isDesktop) ...[
    const SwitchModel(
      title: '显示窗口标题栏',
      leading: Icon(Icons.window),
      setKey: SettingBoxKey.showWindowTitleBar,
      defaultVal: true,
      needReboot: true,
    ),
    const SwitchModel(
      title: '显示托盘图标',
      leading: Icon(Icons.donut_large_rounded),
      setKey: SettingBoxKey.showTrayIcon,
      defaultVal: true,
      needReboot: true,
    ),
  ],
  if (Platform.isLinux) _useSSDModel(),
  SwitchModel(
    title: '横屏适配',
    subtitle: '启用横屏布局与逻辑，平板、折叠屏等可开启；建议全屏方向设为【不改变当前方向】',
    leading: const Icon(Icons.phonelink_outlined),
    setKey: SettingBoxKey.horizontalScreen,
    defaultVal: Pref.horizontalScreen,
    onChanged: _onHorizontalScreenChanged,
  ),
  const SwitchModel(
    title: '改用侧边栏',
    subtitle: '开启后底栏与顶栏被替换，且相关设置失效',
    leading: Icon(Icons.chrome_reader_mode_outlined),
    setKey: SettingBoxKey.useSideBar,
    defaultVal: false,
    needReboot: true,
  ),
  const SwitchModel(
    title: '隐藏侧边栏文字',
    subtitle: '仅显示图标，减少侧边栏占用宽度',
    leading: Icon(Icons.label_off_outlined),
    setKey: SettingBoxKey.hideSideBarLabel,
    defaultVal: false,
    needReboot: true,
  ),
  NormalModel(
    title: 'App字体设置',
    subtitle: '点击设置',
    leading: const Icon(Icons.text_fields),
    onTap: (context, setState) => Get.toNamed('/fontSetting'),
  ),
  NormalModel(
    title: '界面缩放',
    getSubtitle: () => '当前缩放比例：${Pref.uiScale.toStringAsFixed(2)}',
    leading: const Icon(Icons.zoom_in_outlined),
    onTap: _showUiScaleDialog,
    popoverBuilder: (context, close, setState) =>
        _UiScalePopoverBody(close: close, setState: setState),
  ),
  const SwitchModel(
    title: '首页切换页面动画',
    leading: Icon(Icons.home_outlined),
    setKey: SettingBoxKey.mainTabBarView,
    defaultVal: false,
    needReboot: true,
  ),
  if (PlatformUtils.isDesktop)
    const SwitchModel(
      title: '首页显示刷新按钮',
      leading: Icon(Icons.refresh),
      setKey: SettingBoxKey.showRefreshFAB,
      defaultVal: true,
      needReboot: true,
    ),
  SelectModel<Transition>(
    title: '页面过渡动画',
    leading: const Icon(Icons.animation),
    getSubtitle: () => '当前：${Pref.pageTransition.name}',
    descOf: (value) => '当前：${value.name}',
    value: () => Pref.pageTransition,
    values: Transition.values.map((e) => (e, e.name)).toList(),
    onSelected: (_, value, setState) async {
      Get.rootController.defaultTransition = value;
      await GStorage.setting.put(SettingBoxKey.pageTransition, value.index);
      setState();
    },
  ),
  const SwitchModel(
    title: '优化平板导航栏',
    leading: Icon(Icons.auto_fix_high),
    setKey: SettingBoxKey.optTabletNav,
    defaultVal: true,
    needReboot: true,
  ),
  const SwitchModel(
    title: 'MD3样式底栏',
    subtitle: 'Material You设计规范底栏，关闭可变窄',
    leading: Icon(Icons.design_services_outlined),
    setKey: SettingBoxKey.enableMYBar,
    defaultVal: true,
    needReboot: true,
  ),
  const SwitchModel(
    title: '悬浮底栏',
    leading: Icon(MdiIcons.soundbar),
    setKey: SettingBoxKey.floatingNavBar,
    defaultVal: false,
    needReboot: true,
  ),
  SwitchModel(
    title: '显示粉丝勋章',
    leading: const Icon(MdiIcons.medalOutline),
    setKey: SettingBoxKey.showMedal,
    defaultVal: true,
    onChanged: (value) => GlobalData().showMedal = value,
  ),
  SwitchModel(
    title: '展示头像/评论/动态装饰',
    leading: const Icon(MdiIcons.stickerCircleOutline),
    setKey: SettingBoxKey.showDecorate,
    defaultVal: true,
    onChanged: (value) => PendantAvatar.showDecorate = value,
  ),
  SwitchModel(
    title: '点击表情显示 Tooltip',
    leading: const Icon(Icons.emoji_emotions_outlined),
    setKey: SettingBoxKey.enableEmoteTooltip,
    defaultVal: false,
    onChanged: (value) => enableEmoteTooltip = value,
  ),
  NormalModel(
    leading: const Icon(Icons.calendar_view_week_outlined),
    title: '列表宽度（dp）限制',
    getSubtitle: () =>
        '当前: 主页${Pref.recommendCardWidth.toInt()}dp 其他${Pref.smallCardWidth.toInt()}dp，屏幕宽度:${MediaQuery.widthOf(Get.context!).toPrecision(2)}dp。宽度越小列数越多。',
    onTap: _showCardWidthDialog,
    popoverBuilder: (context, close, setState) => GlassDualSliderPopover(
      title: '列表最大列宽度（默认240dp）',
      description1: const Text('主页推荐流'),
      description2: const Text('其他'),
      value1: Pref.recommendCardWidth,
      value2: Pref.smallCardWidth,
      min: 150,
      max: 500,
      divisions: 35,
      suffix: 'dp',
      close: close,
      onDone: (value1, value2) async {
        await GStorage.setting.putAll({
          SettingBoxKey.recommendCardWidth: value1,
          SettingBoxKey.smallCardWidth: value2,
        });
        SmartDialog.showToast('重启生效');
        setState();
      },
    ),
  ),
  const SwitchModel(
    title: '播放页移除安全边距',
    leading: Icon(Icons.fit_screen_outlined),
    setKey: SettingBoxKey.removeSafeArea,
    defaultVal: false,
  ),
  const SwitchModel(
    title: '视频播放页使用深色主题',
    leading: Icon(Icons.dark_mode_outlined),
    setKey: SettingBoxKey.darkVideoPage,
    defaultVal: false,
  ),
  SwitchModel(
    title: '动态页启用瀑布流',
    subtitle: '关闭会显示为单列',
    leading: const Icon(Icons.view_array_outlined),
    setKey: SettingBoxKey.dynamicsWaterfallFlow,
    defaultVal: Pref.horizontalScreen,
    needReboot: true,
  ),
  PopupModel(
    title: '动态页UP主显示位置',
    leading: const Icon(Icons.person_outlined),
    value: () => Pref.upPanelPosition,
    items: UpPanelPosition.values,
    onSelected: (value, setState) {
      GStorage.setting
          .put(SettingBoxKey.upPanelPosition, value.index)
          .whenComplete(setState);
      SmartDialog.showToast('重启生效');
    },
  ),
  const SwitchModel(
    title: '动态页显示所有已关注UP主',
    leading: Icon(Icons.people_alt_outlined),
    setKey: SettingBoxKey.dynamicsShowAllFollowedUp,
    defaultVal: false,
    needReboot: true,
  ),
  const SwitchModel(
    title: '动态页展开正在直播UP列表',
    leading: Icon(Icons.live_tv),
    setKey: SettingBoxKey.expandDynLivePanel,
    defaultVal: false,
    needReboot: true,
  ),
  PopupModel(
    title: '动态未读标记',
    leading: const Icon(Icons.motion_photos_on_outlined),
    value: () => Pref.dynamicBadgeType,
    items: DynamicBadgeMode.values,
    onSelected: _setDynBadge,
  ),
  PopupModel(
    title: '消息未读标记',
    leading: const Icon(MdiIcons.bellBadgeOutline),
    value: () => Pref.msgBadgeMode,
    items: DynamicBadgeMode.values,
    onSelected: _setMsgBadge,
  ),
  NormalModel(
    onTap: _showMsgUnReadDialog,
    title: '消息未读类型',
    leading: const Icon(MdiIcons.bellCogOutline),
    getSubtitle: () =>
        '当前消息类型：${Pref.msgUnReadTypeV2.map((item) => item.title).join('、')}',
    popoverBuilder: (context, close, setState) =>
        GlassMultiSelectPopover<MsgUnReadType>(
          title: '消息未读类型',
          initValues: Pref.msgUnReadTypeV2,
          values: {for (final i in MsgUnReadType.values) i: i.title},
          close: close,
          onDone: (res) async {
            final mainController = Get.find<MainController>()
              ..msgUnReadTypes = res;
            if (mainController.msgBadgeMode != DynamicBadgeMode.hidden) {
              mainController.queryUnreadMsg();
            }
            await GStorage.setting.put(
              SettingBoxKey.msgUnReadTypeV2,
              res.map((item) => item.index).toList()..sort(),
            );
            SmartDialog.showToast('设置成功');
            setState();
          },
        ),
  ),
  PopupModel(
    title: '顶/底栏收起类型',
    leading: const Icon(MdiIcons.arrowExpandVertical),
    value: () => Pref.barHideType,
    items: BarHideType.values,
    onSelected: (value, setState) {
      GStorage.setting
          .put(SettingBoxKey.barHideType, value.index)
          .whenComplete(setState);
      SmartDialog.showToast('重启生效');
    },
  ),
  SelectModel<MemberTabType>(
    title: '用户页默认展示TAB',
    leading: const Icon(Icons.tab),
    getSubtitle: () => '当前优先展示「${Pref.memberTab.title}」',
    descOf: (value) => '当前优先展示「${value.title}」',
    value: () => Pref.memberTab,
    values: MemberTabType.values.map((e) => (e, e.title)).toList(),
    onSelected: (_, value, setState) async {
      await GStorage.setting.put(SettingBoxKey.memberTab, value.index);
      setState();
    },
  ),
  SwitchModel(
    title: '显示UP主页小店TAB',
    leading: const Icon(Icons.shop_outlined),
    setKey: SettingBoxKey.showMemberShop,
    defaultVal: false,
    onChanged: (value) => MemberTabType.showMemberShop = value,
  ),
  SwitchModel(
    title: '首页顶栏收起',
    subtitle: '首页列表滑动时，收起顶栏',
    leading: const Icon(Icons.vertical_align_top_outlined),
    setKey: SettingBoxKey.hideTopBar,
    defaultVal: PlatformUtils.isMobile,
    needReboot: true,
  ),
  SwitchModel(
    title: '首页底栏收起',
    subtitle: '首页列表滑动时，收起底栏',
    leading: const Icon(Icons.vertical_align_bottom_outlined),
    setKey: SettingBoxKey.hideBottomBar,
    defaultVal: PlatformUtils.isMobile,
    needReboot: true,
  ),
  NormalModel(
    onTap: (context, setState) => _showQualityDialog(
      context: context,
      title: '图片质量',
      initValue: Pref.picQuality,
      onChanged: (picQuality) => _applyPicQuality(picQuality, setState),
    ),
    popoverBuilder: (context, close, setState) => GlassSliderPopover(
      title: '图片质量',
      value: Pref.picQuality.toDouble(),
      min: 10,
      max: 100,
      divisions: 9,
      suffix: '%',
      precise: 0,
      close: close,
      onDone: (result) {
        SmartDialog.showToast('设置成功');
        _applyPicQuality(result.toInt(), setState);
      },
    ),
    title: '图片质量',
    subtitle: '选择合适的图片清晰度，上限100%',
    leading: const Icon(Icons.image_outlined),
    getTrailing: (theme) => Text(
      '${Pref.picQuality}%',
      style: theme.textTheme.titleSmall,
    ),
  ),
  NormalModel(
    onTap: (context, setState) => _showQualityDialog(
      context: context,
      title: '查看大图质量',
      initValue: Pref.previewQ,
      onChanged: (picQuality) => _applyPreviewQuality(picQuality, setState),
    ),
    popoverBuilder: (context, close, setState) => GlassSliderPopover(
      title: '查看大图质量',
      value: Pref.previewQ.toDouble(),
      min: 10,
      max: 100,
      divisions: 9,
      suffix: '%',
      precise: 0,
      close: close,
      onDone: (result) {
        SmartDialog.showToast('设置成功');
        _applyPreviewQuality(result.toInt(), setState);
      },
    ),
    title: '查看大图质量',
    subtitle: '选择合适的图片清晰度，上限100%',
    leading: const Icon(Icons.image_outlined),
    getTrailing: (theme) => Text(
      '${Pref.previewQ}%',
      style: theme.textTheme.titleSmall,
    ),
  ),
  NormalModel(
    onTap: _showReduceColorDialog,
    title: '深色下图片颜色叠加',
    subtitle: '显示颜色=图片原色x所选颜色，大图查看不受影响',
    leading: const Icon(Icons.format_color_fill_outlined),
    popoverBuilder: (context, close, setState) =>
        _ReduceColorPopoverBody(close: close, setState: setState),
    getTrailing: (theme) => Container(
      width: 20,
      height: 20,
      decoration: BoxDecoration(
        color: Pref.reduceLuxColor ?? Colors.white,
        shape: BoxShape.circle,
      ),
    ),
  ),
  NormalModel(
    leading: const Icon(Icons.opacity_outlined),
    title: '气泡提示不透明度',
    subtitle: '自定义气泡提示(Toast)不透明度',
    getTrailing: (theme) => Text(
      CustomToast.toastOpacity.toStringAsFixed(1),
      style: theme.textTheme.titleSmall,
    ),
    onTap: _showToastDialog,
    popoverBuilder: (context, close, setState) => GlassSliderPopover(
      title: 'Toast不透明度',
      value: CustomToast.toastOpacity,
      min: 0,
      max: 1,
      divisions: 10,
      close: close,
      onDone: (res) async {
        CustomToast.toastOpacity = res;
        await GStorage.setting.put(SettingBoxKey.defaultToastOp, res);
        SmartDialog.showToast('设置成功');
        setState();
      },
    ),
  ),
  PopupModel(
    leading: const Icon(Icons.flashlight_on_outlined),
    title: '主题模式',
    value: () => Pref.themeType,
    items: ThemeType.values,
    onSelected: _setThemeType,
  ),
  SwitchModel(
    leading: const Icon(Icons.invert_colors),
    title: '纯黑主题',
    setKey: SettingBoxKey.isPureBlackTheme,
    defaultVal: false,
    onChanged: (value) {
      if (ThemeUtils.isDarkMode || Pref.darkVideoPage) {
        Get.updateMyAppTheme();
      }
    },
  ),
  NormalModel(
    onTap: (context, setState) => Get.toNamed('/glassSetting'),
    leading: const Icon(Icons.blur_on_outlined),
    title: '液态玻璃',
    getSubtitle: () => Pref.enableGlassEffect
        ? '已开启, 透明度 ${(Pref.glassOpacity * 100).round()}%'
        : '已关闭',
  ),
  NormalModel(
    onTap: (context, setState) => Get.toNamed('/colorSetting'),
    leading: const Icon(Icons.color_lens_outlined),
    title: '应用主题',
    getSubtitle: () => '当前主题：${Pref.dynamicColor ? '动态取色' : '指定颜色'}',
    getTrailing: _themeTrailing,
  ),
  NormalModel(
    onTap: _showMineTabsDialog,
    title: '我的页卡片',
    leading: const Icon(Icons.person_outline),
    getSubtitle: () =>
        '当前显示：${Pref.mineTabs.map((item) => item.label).join('、')}',
    popoverBuilder: (context, close, setState) =>
        GlassOrderedMultiSelectPopover<MineTabType>(
          title: '我的页卡片',
          initValues: Pref.mineTabs,
          values: {for (final i in MineTabType.values) i: i.label},
          close: close,
          onDone: (res) async {
            await GStorage.setting.put(
              SettingBoxKey.mineTabs,
              res.map((item) => item.index).toList(),
            );
            SmartDialog.showToast('重启生效');
            setState();
          },
        ),
  ),
  PopupModel(
    leading: const Icon(Icons.home_outlined),
    title: '默认启动页',
    value: () => Pref.defaultHomePage,
    items: NavigationBarType.values,
    onSelected: (value, setState) {
      GStorage.setting
          .put(SettingBoxKey.defaultHomePage, value.index)
          .whenComplete(setState);
      SmartDialog.showToast('重启生效');
    },
  ),
  NormalModel(
    title: '滑动动画弹簧参数',
    leading: const Icon(Icons.chrome_reader_mode_outlined),
    onTap: _showSpringDialog,
    popoverBuilder: (context, close, setState) =>
        _SpringPopoverBody(close: close),
  ),
  NormalModel(
    onTap: (context, setState) => Get.toNamed(
      '/barSetting',
      arguments: {
        'key': SettingBoxKey.tabBarSort,
        'defaultBars': HomeTabType.values,
        'title': '首页标签页',
      },
    ),
    title: '首页标签页',
    subtitle: '删除或调换首页标签页',
    leading: const Icon(Icons.toc_outlined),
  ),
  NormalModel(
    onTap: (context, setState) => Get.toNamed(
      '/barSetting',
      arguments: {
        'key': SettingBoxKey.navBarSort,
        'defaultBars': NavigationBarType.values,
        'title': 'Navbar',
      },
    ),
    title: 'Navbar编辑',
    subtitle: '删除或调换Navbar',
    leading: const Icon(Icons.toc_outlined),
  ),
  SwitchModel(
    title: '返回时直接退出',
    subtitle: '开启后在主页任意tab按返回键都直接退出，关闭则先回到Navbar的第一个tab',
    leading: const Icon(Icons.exit_to_app_outlined),
    setKey: SettingBoxKey.directExitOnBack,
    defaultVal: false,
    onChanged: (value) => Get.find<MainController>().directExitOnBack = value,
  ),
  if (Platform.isAndroid)
    NormalModel(
      onTap: (context, setState) => Get.toNamed('/displayModeSetting'),
      title: '屏幕帧率',
      leading: const Icon(Icons.autofps_select_outlined),
    ),
];

Future<void> _applyPicQuality(int picQuality, VoidCallback setState) async {
  GlobalData().imgQuality = picQuality;
  await GStorage.setting.put(SettingBoxKey.defaultPicQa, picQuality);
  setState();
}

Future<void> _applyPreviewQuality(
  int picQuality,
  VoidCallback setState,
) async {
  await GStorage.setting.put(SettingBoxKey.previewQuality, picQuality);
  setState();
}

void _showQualityDialog({
  required BuildContext context,
  required String title,
  required int initValue,
  required ValueChanged<int> onChanged,
}) {
  showGlassDialog<double>(
    context: context,
    builder: (context) => SliderDialog(
      value: initValue.toDouble(),
      title: Text(title),
      min: 10,
      max: 100,
      divisions: 9,
      suffix: '%',
      precise: 0,
    ),
  ).then((result) {
    if (result != null) {
      SmartDialog.showToast('设置成功');
      onChanged(result.toInt());
    }
  });
}

/// The 界面缩放 form, expanded out of its row.
///
/// Same slider and field as the dialog it replaces, with the same reset and
/// commit, so the only difference is that it grows out of the row instead of
/// fading in over the page.
class _UiScalePopoverBody extends StatefulWidget {
  const _UiScalePopoverBody({required this.close, required this.setState});

  final VoidCallback close;
  final VoidCallback setState;

  @override
  State<_UiScalePopoverBody> createState() => _UiScalePopoverBodyState();
}

class _UiScalePopoverBodyState extends State<_UiScalePopoverBody> {
  static const double _min = 0.5;
  static const double _max = 2.0;

  late double _uiScale = Pref.uiScale;
  late final TextEditingController _controller = TextEditingController(
    text: _uiScale.toStringAsFixed(2),
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _setScale(double value) {
    _uiScale = value.toPrecision(2);
    _controller.text = _uiScale.toStringAsFixed(2);
  }

  void _reset() {
    widget.close();
    GStorage.setting.delete(SettingBoxKey.uiScale).whenComplete(() {
      widget.setState();
      Get.appUpdate();
      ScaledWidgetsFlutterBinding.instance.scaleFactor = 1.0;
    });
  }

  void _confirm() {
    widget.close();
    GStorage.setting.put(SettingBoxKey.uiScale, _uiScale).whenComplete(() {
      widget.setState();
      Get.appUpdate();
      ScaledWidgetsFlutterBinding.instance.scaleFactor = _uiScale;
    });
  }

  @override
  Widget build(BuildContext context) {
    return GlassDialogBody(
      title: '界面缩放',
      leadingAction: TextButton(
        onPressed: _reset,
        child: const Text('重置'),
      ),
      onCancel: widget.close,
      onConfirm: _confirm,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Column(
          spacing: 20,
          mainAxisSize: MainAxisSize.min,
          children: [
            GlassSliderControl(
              padding: EdgeInsets.zero,
              value: _uiScale,
              min: _min,
              max: _max,
              secondaryTrackValue: 1.0,
              divisions: ((_max - _min) * 20).toInt(),
              label: _controller.text,
              onChanged: (value) => setState(() => _setScale(value)),
            ),
            GlassTextField(
              controller: _controller,
              labelText: '缩放比例',
              hintText: '0.50 - 2.00',
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: [
                LengthLimitingTextInputFormatter(4),
                FilteringTextInputFormatter.allow(RegExp(r'[\d.]+')),
              ],
              onChanged: (value) {
                final parsed = double.tryParse(value);
                if (parsed != null && parsed >= _min && parsed <= _max) {
                  setState(() => _uiScale = parsed);
                }
              },
            ),
          ],
        ),
      ),
    );
  }
}

void _showUiScaleDialog(
  BuildContext context,
  VoidCallback setState,
) {
  const minUiScale = 0.5;
  const maxUiScale = 2.0;

  double uiScale = Pref.uiScale;
  final textController = TextEditingController(
    text: uiScale.toStringAsFixed(2),
  );

  showGlassDialog(
    context: context,
    builder: (context) => GlassAdaptive(
      material: (context) => GlassAlertDialog(
        title: const Text('界面缩放'),
        contentPadding: const EdgeInsets.fromLTRB(24, 20, 24, 12),
        content: StatefulBuilder(
          onDispose: textController.dispose,
          builder: (context, setDialogState) => Column(
            spacing: 20,
            mainAxisSize: MainAxisSize.min,
            children: [
              GlassSliderControl(
                padding: .zero,
                value: uiScale,
                min: minUiScale,
                max: maxUiScale,
                secondaryTrackValue: 1.0,
                divisions: ((maxUiScale - minUiScale) * 20).toInt(),
                label: textController.text,
                onChanged: (value) => setDialogState(() {
                  uiScale = value.toPrecision(2);
                  textController.text = uiScale.toStringAsFixed(2);
                }),
              ),
              TextFormField(
                controller: textController,
                keyboardType: const .numberWithOptions(decimal: true),
                inputFormatters: [
                  LengthLimitingTextInputFormatter(4),
                  FilteringTextInputFormatter.allow(RegExp(r'[\d.]+')),
                ],
                decoration: const InputDecoration(
                  labelText: '缩放比例',
                  hintText: '0.50 - 2.00',
                  border: OutlineInputBorder(),
                ),
                onChanged: (value) {
                  final parsed = double.tryParse(value);
                  if (parsed != null &&
                      parsed >= minUiScale &&
                      parsed <= maxUiScale) {
                    setDialogState(() {
                      uiScale = parsed;
                    });
                  }
                },
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              GStorage.setting.delete(SettingBoxKey.uiScale).whenComplete(() {
                setState();
                Get.appUpdate();
                ScaledWidgetsFlutterBinding.instance.scaleFactor = 1.0;
              });
            },
            child: const Text('重置'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(
              '取消',
              style: TextStyle(color: ColorScheme.of(context).outline),
            ),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              GStorage.setting.put(SettingBoxKey.uiScale, uiScale).whenComplete(
                () {
                  setState();
                  Get.appUpdate();
                  ScaledWidgetsFlutterBinding.instance.scaleFactor = uiScale;
                },
              );
            },
            child: const Text('确定'),
          ),
        ],
      ),
      glass: (context) => GlassAlertDialog(
        contentPadding: EdgeInsets.zero,
        content: StatefulBuilder(
          onDispose: textController.dispose,
          builder: (context, setDialogState) => GlassDialogBody(
            title: '界面缩放',
            leadingAction: TextButton(
              onPressed: () {
                Navigator.pop(context);
                GStorage.setting.delete(SettingBoxKey.uiScale).whenComplete(
                  () {
                    setState();
                    Get.appUpdate();
                    ScaledWidgetsFlutterBinding.instance.scaleFactor = 1.0;
                  },
                );
              },
              child: const Text('重置'),
            ),
            onCancel: () => Navigator.pop(context),
            onConfirm: () {
              Navigator.pop(context);
              GStorage.setting.put(SettingBoxKey.uiScale, uiScale).whenComplete(
                () {
                  setState();
                  Get.appUpdate();
                  ScaledWidgetsFlutterBinding.instance.scaleFactor = uiScale;
                },
              );
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(
                spacing: 20,
                mainAxisSize: MainAxisSize.min,
                children: [
                  GlassSliderControl(
                    padding: .zero,
                    value: uiScale,
                    min: minUiScale,
                    max: maxUiScale,
                    secondaryTrackValue: 1.0,
                    divisions: ((maxUiScale - minUiScale) * 20).toInt(),
                    label: textController.text,
                    onChanged: (value) => setDialogState(() {
                      uiScale = value.toPrecision(2);
                      textController.text = uiScale.toStringAsFixed(2);
                    }),
                  ),
                  GlassTextField(
                    controller: textController,
                    labelText: '缩放比例',
                    hintText: '0.50 - 2.00',
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    inputFormatters: [
                      LengthLimitingTextInputFormatter(4),
                      FilteringTextInputFormatter.allow(RegExp(r'[\d.]+')),
                    ],
                    onChanged: (value) {
                      final parsed = double.tryParse(value);
                      if (parsed != null &&
                          parsed >= minUiScale &&
                          parsed <= maxUiScale) {
                        setDialogState(() {
                          uiScale = parsed;
                        });
                      }
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// The spring-parameter form, expanded out of its row.
///
/// Keeps the dialog's two modes and the same conversion between them, so a
/// value typed in one mode still commits as physical parameters.
class _SpringPopoverBody extends StatefulWidget {
  const _SpringPopoverBody({required this.close});

  final VoidCallback close;

  @override
  State<_SpringPopoverBody> createState() => _SpringPopoverBodyState();
}

class _SpringPopoverBodyState extends State<_SpringPopoverBody> {
  late final List<String> _values = Pref.springDescription
      .map((i) => i.toString())
      .toList(growable: false);
  bool _physicalMode = true;

  void _physical2Duration() {
    final mass = double.parse(_values[0]);
    final stiffness = double.parse(_values[1]);
    final damping = double.parse(_values[2]);

    final duration = math.sqrt(4 * math.pi * math.pi * mass / stiffness);
    final dampingRatio = damping / (2.0 * math.sqrt(mass * stiffness));
    final bounce = dampingRatio < 1.0
        ? 1.0 - dampingRatio
        : 1.0 / dampingRatio - 1;

    _values[0] = duration.toString();
    _values[1] = bounce.toString();
  }

  /// from [SpringDescription.withDurationAndBounce] but with higher precision
  void _duration2Physical() {
    final duration = double.parse(_values[0]);
    final bounce = double.parse(_values[1]).clamp(-1.0, 1.0);

    final stiffness = 4 * math.pi * math.pi / math.pow(duration, 2);
    final dampingRatio = bounce > 0 ? 1.0 - bounce : 1.0 / (bounce + 1);
    final damping = 2 * math.sqrt(stiffness) * dampingRatio;

    _values[0] = '1';
    _values[1] = stiffness.toString();
    _values[2] = damping.toString();
  }

  void _toggleMode() {
    try {
      if (_physicalMode) {
        _physical2Duration();
      } else {
        _duration2Physical();
      }
      setState(() => _physicalMode = !_physicalMode);
    } catch (e) {
      SmartDialog.showToast(e.toString());
    }
  }

  void _reset() {
    widget.close();
    GStorage.setting.delete(SettingBoxKey.springDescription);
    SmartDialog.showToast('重置成功，重启生效');
  }

  void _confirm() {
    try {
      if (!_physicalMode) {
        _duration2Physical();
      }
      final res = _values.map(double.parse).toList();
      widget.close();
      GStorage.setting.put(SettingBoxKey.springDescription, res);
      kSpringDescription = SpringDescription(
        mass: res[0],
        stiffness: res[1],
        damping: res[2],
      );
      SmartDialog.showToast('设置成功');
    } catch (e) {
      SmartDialog.showToast(e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    return GlassDialogBody(
      titleWidget: Row(
        children: [
          const Expanded(child: Text('弹簧参数')),
          TextButton(
            style: TextButton.styleFrom(
              visualDensity: VisualDensity.compact,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            onPressed: _toggleMode,
            child: Text(_physicalMode ? '滑动时间' : '物理参数'),
          ),
        ],
      ),
      leadingAction: TextButton(
        onPressed: _reset,
        child: const Text('重置'),
      ),
      onCancel: widget.close,
      onConfirm: _confirm,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Column(
          key: ValueKey(_physicalMode),
          mainAxisSize: MainAxisSize.min,
          spacing: 12,
          children: List.generate(
            _physicalMode ? 3 : 2,
            (index) => GlassTextField(
              autofocus: index == 0,
              initialValue: _values[index],
              keyboardType: TextInputType.numberWithOptions(
                signed: !_physicalMode && index == 1,
                decimal: true,
              ),
              onChanged: (value) => _values[index] = value,
              inputFormatters: [
                !_physicalMode && index == 1
                    ? FilteringTextInputFormatter.allow(RegExp(r'[-\d\.]+'))
                    : FilteringTextInputFormatter.allow(RegExp(r'[\d\.]+')),
              ],
              labelText: (_physicalMode
                  ? const ['mass', 'stiffness', 'damping']
                  : const ['duration', 'bounce'])[index],
              suffixText: !_physicalMode && index == 0 ? 's' : null,
            ),
          ),
        ),
      ),
    );
  }
}

void _showSpringDialog(BuildContext context, _) {
  final List<String> springDescription = Pref.springDescription
      .map((i) => i.toString())
      .toList(growable: false);
  bool physicalMode = true;

  void physical2Duration() {
    final mass = double.parse(springDescription[0]);
    final stiffness = double.parse(springDescription[1]);
    final damping = double.parse(springDescription[2]);

    final duration = math.sqrt(4 * math.pi * math.pi * mass / stiffness);
    final dampingRatio = damping / (2.0 * math.sqrt(mass * stiffness));
    final bounce = dampingRatio < 1.0
        ? 1.0 - dampingRatio
        : 1.0 / dampingRatio - 1;

    springDescription[0] = duration.toString();
    springDescription[1] = bounce.toString();
  }

  /// from [SpringDescription.withDurationAndBounce] but with higher precision
  void duration2Physical() {
    final duration = double.parse(springDescription[0]);
    final bounce = double.parse(springDescription[1]).clamp(-1.0, 1.0);

    final stiffness = 4 * math.pi * math.pi / math.pow(duration, 2);
    final dampingRatio = bounce > 0 ? 1.0 - bounce : 1.0 / (bounce + 1);
    final damping = 2 * math.sqrt(stiffness) * dampingRatio;

    springDescription[0] = '1';
    springDescription[1] = stiffness.toString();
    springDescription[2] = damping.toString();
  }

  showGlassDialog(
    context: context,
    builder: (context) => GlassAdaptive(
      material: (context) => GlassAlertDialog(
        title: Row(
          mainAxisAlignment: .spaceBetween,
          children: [
            const Text('弹簧参数'),
            TextButton(
              style: TextButton.styleFrom(
                visualDensity: .compact,
                tapTargetSize: .shrinkWrap,
              ),
              onPressed: () {
                try {
                  if (physicalMode) {
                    physical2Duration();
                  } else {
                    duration2Physical();
                  }
                  physicalMode = !physicalMode;
                  (context as Element).markNeedsBuild();
                } catch (e) {
                  SmartDialog.showToast(e.toString());
                }
              },
              child: Text(physicalMode ? '滑动时间' : '物理参数'),
            ),
          ],
        ),
        content: Column(
          key: ValueKey(physicalMode),
          mainAxisSize: .min,
          children: List.generate(
            physicalMode ? 3 : 2,
            (index) => TextFormField(
              autofocus: index == 0,
              initialValue: springDescription[index],
              keyboardType: .numberWithOptions(
                signed: !physicalMode && index == 1,
                decimal: true,
              ),
              onChanged: (value) => springDescription[index] = value,
              inputFormatters: [
                !physicalMode && index == 1
                    ? FilteringTextInputFormatter.allow(RegExp(r'[-\d\.]+'))
                    : FilteringTextInputFormatter.allow(RegExp(r'[\d\.]+')),
              ],
              decoration: InputDecoration(
                labelText: (physicalMode
                    ? const ['mass', 'stiffness', 'damping']
                    : const ['duration', 'bounce'])[index],
                suffixText: !physicalMode && index == 0 ? 's' : null,
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Get.back();
              GStorage.setting.delete(SettingBoxKey.springDescription);
              SmartDialog.showToast('重置成功，重启生效');
            },
            child: const Text('重置'),
          ),
          TextButton(
            onPressed: Get.back,
            child: Text(
              '取消',
              style: TextStyle(color: ColorScheme.of(context).outline),
            ),
          ),
          TextButton(
            onPressed: () {
              try {
                if (!physicalMode) {
                  duration2Physical();
                }
                final res = springDescription.map(double.parse).toList();
                Get.back();
                GStorage.setting.put(SettingBoxKey.springDescription, res);
                kSpringDescription = SpringDescription(
                  mass: res[0],
                  stiffness: res[1],
                  damping: res[2],
                );
                SmartDialog.showToast('设置成功');
              } catch (e) {
                SmartDialog.showToast(e.toString());
              }
            },
            child: const Text('确定'),
          ),
        ],
      ),
      glass: (context) => GlassAlertDialog(
        contentPadding: EdgeInsets.zero,
        content: GlassDialogBody(
          titleWidget: Row(
            children: [
              const Expanded(child: Text('弹簧参数')),
              TextButton(
                style: TextButton.styleFrom(
                  visualDensity: .compact,
                  tapTargetSize: .shrinkWrap,
                ),
                onPressed: () {
                  try {
                    if (physicalMode) {
                      physical2Duration();
                    } else {
                      duration2Physical();
                    }
                    physicalMode = !physicalMode;
                    (context as Element).markNeedsBuild();
                  } catch (e) {
                    SmartDialog.showToast(e.toString());
                  }
                },
                child: Text(physicalMode ? '滑动时间' : '物理参数'),
              ),
            ],
          ),
          leadingAction: TextButton(
            onPressed: () {
              Get.back();
              GStorage.setting.delete(SettingBoxKey.springDescription);
              SmartDialog.showToast('重置成功，重启生效');
            },
            child: const Text('重置'),
          ),
          onCancel: Get.back,
          onConfirm: () {
            try {
              if (!physicalMode) {
                duration2Physical();
              }
              final res = springDescription.map(double.parse).toList();
              Get.back();
              GStorage.setting.put(SettingBoxKey.springDescription, res);
              kSpringDescription = SpringDescription(
                mass: res[0],
                stiffness: res[1],
                damping: res[2],
              );
              SmartDialog.showToast('设置成功');
            } catch (e) {
              SmartDialog.showToast(e.toString());
            }
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              key: ValueKey(physicalMode),
              mainAxisSize: MainAxisSize.min,
              spacing: 12,
              children: List.generate(
                physicalMode ? 3 : 2,
                (index) => GlassTextField(
                  autofocus: index == 0,
                  initialValue: springDescription[index],
                  keyboardType: TextInputType.numberWithOptions(
                    signed: !physicalMode && index == 1,
                    decimal: true,
                  ),
                  onChanged: (value) => springDescription[index] = value,
                  inputFormatters: [
                    !physicalMode && index == 1
                        ? FilteringTextInputFormatter.allow(
                            RegExp(r'[-\d\.]+'),
                          )
                        : FilteringTextInputFormatter.allow(RegExp(r'[\d\.]+')),
                  ],
                  labelText: (physicalMode
                      ? const ['mass', 'stiffness', 'damping']
                      : const ['duration', 'bounce'])[index],
                  suffixText: !physicalMode && index == 0 ? 's' : null,
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

Future<void> _showCardWidthDialog(
  BuildContext context,
  VoidCallback setState,
) async {
  final res = await showGlassDialog<(double, double)>(
    context: context,
    builder: (context) => DualSliderDialog(
      title: const Text('列表最大列宽度（默认240dp）'),
      value1: Pref.recommendCardWidth,
      value2: Pref.smallCardWidth,
      description1: const Text('主页推荐流'),
      description2: const Text('其他'),
      min: 150.0,
      max: 500.0,
      divisions: 35,
      suffix: 'dp',
    ),
  );
  if (res != null) {
    await GStorage.setting.putAll({
      SettingBoxKey.recommendCardWidth: res.$1,
      SettingBoxKey.smallCardWidth: res.$2,
    });
    SmartDialog.showToast('重启生效');
    setState();
  }
}

void _setDynBadge(DynamicBadgeMode value, VoidCallback setState) {
  final mainController = Get.find<MainController>()..dynamicBadgeMode = value;
  if (value != DynamicBadgeMode.hidden) mainController.getUnreadDynamic();
  GStorage.setting
      .put(SettingBoxKey.dynamicBadgeMode, value.index)
      .whenComplete(setState);
}

void _setMsgBadge(DynamicBadgeMode value, VoidCallback setState) {
  final mainController = Get.find<MainController>()..msgBadgeMode = value;
  if (value != DynamicBadgeMode.hidden) {
    mainController.queryUnreadMsg(true);
  } else {
    mainController.clearUnreadMsg();
  }
  GStorage.setting
      .put(SettingBoxKey.msgBadgeMode, value.index)
      .whenComplete(setState);
}

Future<void> _showMsgUnReadDialog(
  BuildContext context,
  VoidCallback setState,
) async {
  final res = await showGlassDialog<Set<MsgUnReadType>>(
    context: context,
    builder: (context) => MultiSelectDialog<MsgUnReadType>(
      title: '消息未读类型',
      initValues: Pref.msgUnReadTypeV2,
      values: {for (final i in MsgUnReadType.values) i: i.title},
    ),
  );
  if (res != null) {
    final mainController = Get.find<MainController>()..msgUnReadTypes = res;
    if (mainController.msgBadgeMode != DynamicBadgeMode.hidden) {
      mainController.queryUnreadMsg();
    }
    await GStorage.setting.put(
      SettingBoxKey.msgUnReadTypeV2,
      res.map((item) => item.index).toList()..sort(),
    );
    SmartDialog.showToast('设置成功');
    setState();
  }
}

/// The colour picker, expanded out of its row.
///
/// The picker draws only its sliders here and the popover's own 确定 commits
/// the colour, so dismissing the card by tapping outside leaves the stored
/// colour alone. The picker's built-in row would close with `Get.back()`,
/// which dismisses the settings page rather than the popover.
class _ReduceColorPopoverBody extends StatefulWidget {
  const _ReduceColorPopoverBody({required this.close, required this.setState});

  final VoidCallback close;
  final VoidCallback setState;

  @override
  State<_ReduceColorPopoverBody> createState() =>
      _ReduceColorPopoverBodyState();
}

class _ReduceColorPopoverBodyState extends State<_ReduceColorPopoverBody> {
  Color? _preview;

  @override
  Widget build(BuildContext context) {
    return GlassDialogBody(
      title: 'Color Picker',
      onConfirm: () {
        _applyReduceLuxColor(context, _preview, widget.setState);
        widget.close();
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: SlideColorPicker(
          color: Pref.reduceLuxColor ?? Colors.white,
          showActions: false,
          onPreview: (color) => _preview = color,
        ),
      ),
    );
  }
}

void _applyReduceLuxColor(
  BuildContext context,
  Color? color,
  VoidCallback setState,
) {
  if (color == null || color == Pref.reduceLuxColor) {
    return;
  }
  if (color == Colors.white) {
    NetworkImgLayer.reduceLuxColor = null;
    GStorage.setting.delete(SettingBoxKey.reduceLuxColor);
    SmartDialog.showToast('设置成功');
    setState();
    return;
  }
  void onConfirm() {
    NetworkImgLayer.reduceLuxColor = color;
    GStorage.setting.put(
      SettingBoxKey.reduceLuxColor,
      color.toARGB32(),
    );
    SmartDialog.showToast('设置成功');
    setState();
  }

  if (color.computeLuminance() < 0.2) {
    showConfirmDialog(
      context: context,
      title: Text(
        '确认使用#${(color.toARGB32() & 0xFFFFFF).toRadixString(16).toUpperCase().padLeft(6)}？',
      ),
      content: const Text('所选颜色过于昏暗，可能会影响图片观看'),
      onConfirm: onConfirm,
    );
  } else {
    onConfirm();
  }
}

void _showReduceColorDialog(
  BuildContext context,
  VoidCallback setState,
) {
  final reduceLuxColor = Pref.reduceLuxColor;
  showGlassDialog(
    context: context,
    builder: (context) {
      void onColorChanged(Color? color) {
        _applyReduceLuxColor(context, color, setState);
      }

      return GlassAdaptive(
        material: (context) => GlassAlertDialog(
          clipBehavior: Clip.hardEdge,
          contentPadding: const EdgeInsets.symmetric(vertical: 16),
          title: const Text('Color Picker'),
          content: SlideColorPicker(
            color: reduceLuxColor ?? Colors.white,
            onChanged: onColorChanged,
          ),
        ),
        glass: (_) {
          var preview = reduceLuxColor;
          return GlassAlertDialog(
            clipBehavior: Clip.hardEdge,
            contentPadding: EdgeInsets.zero,
            content: GlassDialogBody(
              title: 'Color Picker',
              onConfirm: () {
                Get.back();
                _applyReduceLuxColor(context, preview, setState);
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: SlideColorPicker(
                  color: reduceLuxColor ?? Colors.white,
                  showActions: false,
                  onPreview: (color) => preview = color,
                ),
              ),
            ),
          );
        },
      );
    },
  );
}

Future<void> _showToastDialog(
  BuildContext context,
  VoidCallback setState,
) async {
  final res = await showGlassDialog<double>(
    context: context,
    builder: (context) => SliderDialog(
      title: const Text('Toast不透明度'),
      value: CustomToast.toastOpacity,
      min: 0.0,
      max: 1.0,
      divisions: 10,
    ),
  );
  if (res != null) {
    CustomToast.toastOpacity = res;
    await GStorage.setting.put(SettingBoxKey.defaultToastOp, res);
    SmartDialog.showToast('设置成功');
    setState();
  }
}

void _setThemeType(ThemeType value, VoidCallback setState) {
  try {
    Get.find<MineController>().themeType.value = value;
  } catch (_) {}
  GStorage.setting.put(SettingBoxKey.themeMode, value.index);
  Get.changeThemeMode(ThemeUtils.themeMode = value.toThemeMode);
  setState();
}

NormalModel _useSSDModel() {
  final file = File(path.join(appSupportDirPath, 'use_ssd'));
  void onChanged(BuildContext context, VoidCallback setState) {
    (file.existsSync() ? file.tryDel() : file.create()).whenComplete(setState);
  }

  return NormalModel(
    title: '使用SSD（Server-Side Decoration）',
    leading: const Icon(Icons.web_asset),
    onTap: onChanged,
    getTrailing: (theme) => Builder(
      builder: (context) => GlassToggleSwitch(
        value: file.existsSync(),
        onChanged: (_) =>
            onChanged(context, (context as Element).markNeedsBuild),
      ),
    ),
  );
}

Widget _themeTrailing(ThemeData theme) {
  if (Pref.dynamicColor) {
    return Icon(Icons.color_lens_rounded, color: theme.colorScheme.primary);
  }
  final customColor = Pref.customColor;
  final color =
      colorThemeTypes.elementAtOrNull(customColor)?.color ?? Color(customColor);
  return SizedBox.square(
    dimension: 20,
    child: ColorPalette(
      colorScheme: color.asColorSchemeSeed(
        Pref.schemeVariant,
        theme.brightness,
      ),
      selected: false,
      showBgColor: false,
    ),
  );
}

void _onHorizontalScreenChanged(bool value) {
  if (value) {
    fullMode();
  } else {
    portraitUpMode();
  }
}

Future<void> _showMineTabsDialog(
  BuildContext context,
  VoidCallback setState,
) async {
  final res = await showGlassDialog<List<MineTabType>>(
    context: context,
    builder: (context) => OrderedMultiSelectDialog<MineTabType>(
      title: const Text('我的页卡片'),
      initValues: Pref.mineTabs,
      values: {for (final i in MineTabType.values) i: i.label},
    ),
  );
  if (res != null) {
    await GStorage.setting.put(
      SettingBoxKey.mineTabs,
      res.map((item) => item.index).toList(),
    );
    SmartDialog.showToast('重启生效');
    setState();
  }
}
