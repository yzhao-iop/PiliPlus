import 'dart:io' show Platform, Directory;

import 'package:PiliPlus/common/widgets/custom_icon.dart';
import 'package:PiliPlus/common/widgets/dialog/simple_dialog_option.dart';
import 'package:PiliPlus/common/widgets/flutter/refresh_indicator.dart'
    show RefreshIndicator, displacement, refreshDragExtent;
import 'package:PiliPlus/common/widgets/gesture/horizontal_drag_gesture_recognizer.dart'
    show deviceTouchSlop, touchSlopH;
import 'package:PiliPlus/common/widgets/glass_controls.dart';
import 'package:PiliPlus/common/widgets/glass_context_menu.dart';
import 'package:PiliPlus/common/widgets/glass_dialog.dart';
import 'package:PiliPlus/common/widgets/glass_overlay.dart';
import 'package:PiliPlus/common/widgets/glass_surface.dart';
import 'package:PiliPlus/common/widgets/glass_typography.dart';
import 'package:PiliPlus/common/widgets/image_grid/image_grid_view.dart'
    show ImageGridView, ImageModel;
import 'package:PiliPlus/common/widgets/stateful_builder.dart';
import 'package:PiliPlus/http/fav.dart';
import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models/common/sponsor_block/skip_type.dart';
import 'package:PiliPlus/models_new/fav/fav_folder/list.dart' show FavFolderInfo;
import 'package:PiliPlus/pages/common/slide/common_slide_page.dart';
import 'package:PiliPlus/pages/home/controller.dart';
import 'package:PiliPlus/pages/setting/models/model.dart';
import 'package:PiliPlus/pages/setting/widgets/glass_setting_popover.dart';
import 'package:PiliPlus/pages/setting/widgets/slider_dialog.dart';
import 'package:PiliPlus/services/download/download_service.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/ai_copy_service.dart';
import 'package:PiliPlus/utils/android/bindings.g.dart';
import 'package:PiliPlus/utils/app_icon.dart';
import 'package:PiliPlus/utils/desktop/window_controller.dart';
import 'package:PiliPlus/utils/extension/num_ext.dart';
import 'package:PiliPlus/utils/feed_back.dart';
import 'package:PiliPlus/utils/filtering_text.dart';
import 'package:PiliPlus/utils/image_utils.dart';
import 'package:PiliPlus/utils/path_utils.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:PiliPlus/utils/update.dart';
import 'package:PiliPlus/utils/utils.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart' show FilteringTextInputFormatter;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_design_icons_flutter/material_design_icons_flutter.dart';
import 'package:material_ui/material_ui.dart' hide RefreshIndicator, StatefulBuilder;

List<SettingsModel> get extraSettings => [
  if (PlatformUtils.isDesktop) ...[
    SwitchModel(
      title: '退出时最小化',
      leading: const Icon(Icons.exit_to_app),
      setKey: SettingBoxKey.minimizeOnExit,
      defaultVal: true,
      onChanged: (value) => WindowController.instance.minimizeOnExit = value,
    ),
    NormalModel(
      title: '缓存路径',
      getSubtitle: () => downloadPath,
      leading: const Icon(Icons.storage),
      onTap: _showDownPathDialog,
      popoverBuilder: (context, close, setState) =>
          _downPathPopoverBody(close, setState),
    ),
  ] else if (Platform.isAndroid) ...[
    SwitchModel(
      title: '允许三方APP访问私有存储',
      subtitle: '允许三方APP（例如MT管理器）通过访问外部存储的方式访问私有存储下的文件',
      leading: const Icon(Icons.storage),
      setKey: SettingBoxKey.enableDocProvider,
      defaultVal: Pref.enableDocProvider,
      onChanged: AndroidHelper.updateDocProvider,
    ),
    NormalModel(
      title: '应用图标',
      getSubtitle: () => '当前:「${AppIcon.label}」',
      leading: const Icon(Icons.apps_outlined),
      onTap: _showIconPicker,
      popoverBuilder: (context, close, setState) =>
          _AppIconPicker(close: close, onChanged: setState),
    ),
  ],
  SplitModel(
    normalModel: const NormalModel.split(
      title: '空降助手',
      subtitle: '点击配置',
      leading: Icon(CustomIcons.shield_play_arrow),
    ),
    switchModel: SwitchModel.split(
      defaultVal: false,
      setKey: SettingBoxKey.enableSponsorBlock,
      onTap: (context) => Get.toNamed('/sponsorBlock'),
    ),
  ),
  PopupModel<SkipType>(
    title: '番剧片头/片尾跳过类型',
    leading: const Icon(MdiIcons.debugStepOver),
    value: () => Pref.pgcSkipType,
    items: SkipType.values,
    onSelected: (value, setState) => GStorage.setting
        .put(SettingBoxKey.pgcSkipType, value.index)
        .whenComplete(setState),
  ),
  const SwitchModel(
    title: '禁用 SSL 证书验证',
    subtitle: '谨慎开启，禁用容易受到中间人攻击',
    leading: Icon(Icons.security),
    needReboot: true,
    setKey: SettingBoxKey.badCertificateCallback,
  ),
  const SwitchModel(
    title: '使用外部浏览器打开链接',
    leading: Icon(Icons.open_in_browser),
    setKey: SettingBoxKey.openInBrowser,
    defaultVal: false,
  ),
  NormalModel(
    title: '横向滑动阈值',
    getSubtitle: () => '当前:「${Pref.touchSlopH}」，系统默认值: $deviceTouchSlop',
    onTap: _showTouchSlopDialog,
    popoverBuilder: (context, close, setState) => GlassTextInputPopover(
      title: '横向滑动阈值',
      close: close,
      initialValue: Pref.touchSlopH.toString(),
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: FilteringText.decimal,
      onConfirm: (value) => _saveTouchSlop(value, setState),
    ),
    leading: const Icon(Icons.pan_tool_alt_outlined),
  ),
  NormalModel(
    title: '刷新指示器高度',
    leading: const Icon(Icons.height),
    getSubtitle: () =>
        '当前指示器高度: ${Pref.refreshDisplacement}, 刷新滑动距离: $refreshDragExtent',
    onTap: _showRefreshDialog,
    popoverBuilder: (context, close, setState) => GlassSliderPopover(
      title: '刷新指示器高度',
      value: Pref.refreshDisplacement,
      min: 10,
      max: 100,
      divisions: 9,
      close: close,
      onDone: (res) => _applyRefreshDisplacement(res, setState),
    ),
  ),
  const SwitchModel(
    title: '显示热门推荐',
    subtitle: '热门页面显示每周必看等推荐内容入口',
    leading: Icon(Icons.local_fire_department_outlined),
    setKey: SettingBoxKey.showHotRcmd,
    defaultVal: false,
    needReboot: true,
  ),
  const SwitchModel(
    title: '搜索建议',
    leading: Icon(Icons.search),
    setKey: SettingBoxKey.searchSuggestion,
    defaultVal: true,
  ),
  const SwitchModel(
    title: '记录搜索历史',
    leading: Icon(Icons.history),
    setKey: SettingBoxKey.recordSearchHistory,
    defaultVal: true,
  ),
  SwitchModel(
    title: '预览 Live Photo',
    subtitle: '开启则以视频形式预览 Live Photo，否则预览静态图片',
    leading: const Icon(Icons.image_outlined),
    setKey: SettingBoxKey.enableLivePhoto,
    defaultVal: true,
    onChanged: (value) => ImageModel.enableLivePhoto = value,
  ),
  SwitchModel(
    title: '侧滑关闭二级页面',
    leading: const Icon(CustomIcons.touch_app_rotate_270),
    setKey: SettingBoxKey.slideDismissReplyPage,
    defaultVal: Platform.isIOS,
    onChanged: (value) => CommonSlideMixin.slideDismissReplyPage = value,
  ),
  const SwitchModel(
    title: '展示追番时间表',
    leading: Icon(MdiIcons.chartTimelineVariantShimmer),
    setKey: SettingBoxKey.showPgcTimeline,
    defaultVal: true,
    needReboot: true,
  ),
  SwitchModel(
    title: '静默下载图片',
    subtitle: '不显示下载 Loading 弹窗',
    leading: const Icon(Icons.download_for_offline_outlined),
    setKey: SettingBoxKey.silentDownImg,
    defaultVal: false,
    onChanged: (value) => ImageUtils.silentDownImg = value,
  ),
  SwitchModel(
    title: '长按/右键显示图片菜单',
    leading: const Icon(Icons.menu),
    setKey: SettingBoxKey.enableImgMenu,
    defaultVal: false,
    onChanged: (value) => ImageGridView.enableImgMenu = value,
  ),
  SwitchModel(
    setKey: SettingBoxKey.feedBackEnable,
    onChanged: (value) {
      enableFeedback = value;
      feedBack();
    },
    leading: const Icon(Icons.vibration_outlined),
    title: '震动反馈',
    subtitle: '请确定手机设置中已开启震动反馈',
  ),
  const SwitchModel(
    title: '大家都在搜',
    subtitle: '是否展示「大家都在搜」',
    leading: Icon(Icons.data_thresholding_outlined),
    setKey: SettingBoxKey.enableHotKey,
    defaultVal: true,
  ),
  const SwitchModel(
    title: '搜索发现',
    subtitle: '是否展示「搜索发现」',
    leading: Icon(Icons.search_outlined),
    setKey: SettingBoxKey.enableSearchRcmd,
    defaultVal: true,
  ),
  SwitchModel(
    title: '搜索默认词',
    subtitle: '是否展示搜索框默认词',
    leading: const Icon(Icons.whatshot_outlined),
    setKey: SettingBoxKey.enableSearchWord,
    defaultVal: false,
    onChanged: (val) {
      try {
        final controller = Get.find<HomeController>()..enableSearchWord = val;
        if (val) {
          controller.querySearchDefault();
        } else {
          controller.defaultSearch.value = '';
        }
      } catch (_) {}
    },
  ),
  const SwitchModel(
    title: '快速收藏',
    subtitle: '点击设置默认收藏夹\n点按收藏至默认，长按选择文件夹',
    leading: Icon(Icons.bookmark_add_outlined),
    setKey: SettingBoxKey.enableQuickFav,
    onTap: _showFavDialog,
    popoverBuilder: _favFolderPopoverBuilder,
    defaultVal: false,
  ),
  const SwitchModel(
    title: '启用AI总结',
    subtitle: '视频页显示B站官方的AI视频总结，与下方的AI文案检测无关',
    leading: Icon(Icons.engineering_outlined),
    setKey: SettingBoxKey.enableAi,
    defaultVal: false,
  ),
  NormalModel(
    title: 'AI 文案检测',
    subtitle: '判断视频标题和简介是否像 AI 生成的营销文案',
    leading: const Icon(Icons.auto_awesome_outlined),
    onTap: _showAiCopyHelp,
    popoverBuilder: _aiCopyHelpPopoverBuilder,
  ),
  NormalModel(
    title: 'AI 账号检测',
    subtitle: '在评论菜单判断账号是否像 AI 或机器人，可一键屏蔽',
    leading: const Icon(Icons.person_search_outlined),
    onTap: _showAiAccountHelp,
    popoverBuilder: _aiAccountHelpPopoverBuilder,
  ),
  NormalModel(
    title: 'AI 检测接口',
    subtitle: Pref.aiBaseUrl.isEmpty ? '未配置，视频页暂不显示「AI 检测文案」' : Pref.aiBaseUrl,
    leading: const Icon(Icons.link),
    onTap: (context, setState) => _showAiTextDialog(
      context,
      setState,
      title: 'AI 检测接口',
      key: SettingBoxKey.aiBaseUrl,
      initialValue: Pref.aiBaseUrl,
      description: 'OpenAI 兼容的接口地址，例如 https://api.openai.com/v1',
      hintText: 'https://api.openai.com/v1',
    ),
    popoverBuilder: (context, close, setState) => GlassTextInputPopover(
      title: 'AI 检测接口',
      description: 'OpenAI 兼容的接口地址，例如 https://api.openai.com/v1',
      close: close,
      initialValue: Pref.aiBaseUrl,
      hintText: 'https://api.openai.com/v1',
      keyboardType: TextInputType.url,
      onConfirm: (value) => _saveAiText(SettingBoxKey.aiBaseUrl, value, setState),
    ),
  ),
  NormalModel(
    title: 'AI 检测模型',
    subtitle: Pref.aiModel.isEmpty ? '未配置' : Pref.aiModel,
    leading: const Icon(Icons.smart_toy_outlined),
    onTap: (context, setState) => _showAiTextDialog(
      context,
      setState,
      title: 'AI 检测模型',
      key: SettingBoxKey.aiModel,
      initialValue: Pref.aiModel,
      description: '接口支持的模型名，例如 gpt-4o-mini、deepseek-chat 或本地模型名',
      hintText: 'gpt-4o-mini',
    ),
    popoverBuilder: (context, close, setState) => GlassTextInputPopover(
      title: 'AI 检测模型',
      description: '接口支持的模型名，例如 gpt-4o-mini、deepseek-chat 或本地模型名',
      close: close,
      initialValue: Pref.aiModel,
      hintText: 'gpt-4o-mini',
      onConfirm: (value) => _saveAiText(SettingBoxKey.aiModel, value, setState),
    ),
  ),
  NormalModel(
    title: 'AI 接口密钥',
    subtitle: Pref.aiApiKey.isEmpty ? '未配置，本地模型可留空' : '已配置',
    leading: const Icon(Icons.key_outlined),
    onTap: (context, setState) => _showAiTextDialog(
      context,
      setState,
      title: 'AI 接口密钥',
      key: SettingBoxKey.aiApiKey,
      initialValue: Pref.aiApiKey,
      description: '作为 Bearer 令牌发送，只保存在本机；Ollama 等本地接口可留空',
      hintText: 'sk-...',
      obscureText: true,
    ),
    popoverBuilder: (context, close, setState) => GlassTextInputPopover(
      title: 'AI 接口密钥',
      description: '作为 Bearer 令牌发送，只保存在本机；Ollama 等本地接口可留空',
      close: close,
      initialValue: Pref.aiApiKey,
      hintText: 'sk-...',
      obscureText: true,
      onConfirm: (value) => _saveAiText(SettingBoxKey.aiApiKey, value, setState),
    ),
  ),
  NormalModel(
    title: '测试 AI 连接',
    subtitle: '确认地址、模型和密钥可用',
    leading: const Icon(Icons.network_check),
    onTap: (context, setState) => _testAiConnection(),
  ),
  const SwitchModel(
    title: '消息页禁用"收到的赞"功能',
    subtitle: '禁止打开入口，降低网络社交依赖',
    leading: Icon(Icons.beach_access_outlined),
    setKey: SettingBoxKey.disableLikeMsg,
    defaultVal: false,
  ),
  if (Platform.isAndroid)
    SwitchModel(
      title: 'Rust 网络内核 (实验)',
      subtitle: '使用 Rust 传输层，自动协商 HTTP/2 并在后台解压；切换立即生效，禁用 SSL 验证时回退旧栈',
      leading: const Icon(Icons.memory),
      setKey: SettingBoxKey.enableRustNet,
      defaultVal: false,
      onChanged: (_) => Request.reloadAdapter(),
    ),
  const SwitchModel(
    title: '启用HTTP/2',
    leading: Icon(Icons.swap_horizontal_circle_outlined),
    setKey: SettingBoxKey.enableHttp2,
    defaultVal: false,
    needReboot: true,
  ),
  NormalModel(
    title: '连接重试次数',
    subtitle: '为0时禁用',
    leading: const Icon(Icons.repeat),
    onTap: _showReplyCountDialog,
    popoverBuilder: (context, close, setState) => GlassSliderPopover(
      title: '连接重试次数',
      value: Pref.retryCount.toDouble(),
      min: 0,
      max: 8,
      divisions: 8,
      precise: 0,
      close: close,
      onDone: (res) => _applyReplyCount(res, setState),
    ),
  ),
  NormalModel(
    title: '连接重试间隔',
    subtitle: '实际间隔 = 间隔 * 第x次重试',
    leading: const Icon(Icons.more_time_outlined),
    onTap: _showReplyDelayDialog,
    popoverBuilder: (context, close, setState) => GlassSliderPopover(
      title: '连接重试间隔',
      value: Pref.retryDelay.toDouble(),
      min: 0,
      max: 1000,
      divisions: 10,
      precise: 0,
      suffix: 'ms',
      close: close,
      onDone: (res) => _applyReplyDelay(res, setState),
    ),
  ),
  const SplitModel(
    normalModel: NormalModel.split(
      title: '设置代理',
      subtitle: '设置代理 host:port',
      leading: Icon(Icons.airplane_ticket_outlined),
    ),
    switchModel: SwitchModel.split(
      defaultVal: false,
      setKey: SettingBoxKey.enableSystemProxy,
      onTap: _showProxyDialog,
    ),
  ),
  NormalModel(
    title: '最大缓存大小',
    getSubtitle: () => '当前最大缓存大小: 「${Pref.maxCacheSize.formatSize}」',
    leading: const Icon(Icons.delete_outlined),
    onTap: _showCacheDialog,
    popoverBuilder: (context, close, setState) => GlassTextInputPopover(
      title: '最大缓存大小',
      close: close,
      maxLength: 6,
      keyboardType: TextInputType.number,
      inputFormatters: FilteringText.decimal,
      suffixText: 'MB',
      onConfirm: (value) => _saveMaxCacheSize(value, setState),
    ),
  ),
  SwitchModel(
    title: '检查更新',
    subtitle: '每次启动时检查是否需要更新',
    leading: const Icon(Icons.system_update_alt),
    setKey: SettingBoxKey.autoUpdate,
    defaultVal: true,
    onChanged: (val) {
      if (val) {
        Update.checkUpdate(false);
      }
    },
  ),
];

Future<void> _showIconPicker(
  BuildContext context,
  VoidCallback setState,
) async {
  await AppIcon.load();
  if (!context.mounted) return;
  await showGlassDialog<void>(
    context: context,
    builder: (context) => _AppIconPicker(onChanged: setState),
  );
  setState();
}

/// Picks the launcher icon and, for the glass variants, how much of the
/// wallpaper shows through.
///
/// Nothing is switched while the picker is open: hiding the alias that hosts
/// the running task requires starting the app again on the chosen one, so a
/// tap only marks the choice and 完成 applies it once. That also lets the user
/// slide through the opacity stops without restarting on every step.
///
/// With the glass effect on the same picker expands out of its row instead,
/// so the dialog and the popover share one implementation.
class _AppIconPicker extends StatefulWidget {
  const _AppIconPicker({this.close, this.onChanged});

  /// When set, the picker is a popover body that closes through it.
  final VoidCallback? close;

  /// Refreshes the row's subtitle after a change.
  final VoidCallback? onChanged;

  @override
  State<_AppIconPicker> createState() => _AppIconPickerState();
}

class _AppIconPickerState extends State<_AppIconPicker> {
  String _variant = AppIcon.current;
  int _level = AppIcon.levels.contains(AppIcon.level)
      ? AppIcon.level
      : AppIcon.defaultLevel;

  Future<void> _apply() async {
    final unchanged = _variant == AppIcon.current &&
        (!AppIcon.isGlass(_variant) || _level == AppIcon.level);
    if (unchanged) return;
    await AppIcon.set(_variant, _level);
    if (!mounted) return;
    setState(() {});
    widget.onChanged?.call();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final adjustable = AppIcon.isGlass(_variant);
    final options = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final variant in AppIcon.variants)
          _AppIconOption(
            variant: variant,
            level: _level,
            selected: variant == _variant,
            onTap: () => setState(() => _variant = variant),
          ),
        Divider(
          height: 18,
          indent: 16,
          endIndent: 16,
          color: scheme.outlineVariant.withValues(alpha: .5),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              Text('壁纸透出', style: theme.textTheme.titleSmall),
              const Spacer(),
              Text(
                adjustable ? '不透明度 $_level%' : '固定样式',
                style: TextStyle(fontSize: 12, color: scheme.outline),
              ),
            ],
          ),
        ),
        GlassSliderControl(
          value: AppIcon.levels.indexOf(_level).toDouble(),
          max: (AppIcon.levels.length - 1).toDouble(),
          divisions: AppIcon.levels.length - 1,
          label: '$_level%',
          onChanged: adjustable
              ? (value) =>
                    setState(() => _level = AppIcon.levels[value.round()])
              : null,
        ),
        Padding(
          padding: const EdgeInsets.only(left: 16, right: 16, bottom: 6),
          child: Text(
            '桌面图标是静态资源, 只能在预置档位之间切换. '
            '点"完成"后应用, 应用会重启一次.',
            style: TextStyle(fontSize: 11, color: scheme.outline),
          ),
        ),
      ],
    );

    final close = widget.close;
    if (close == null) {
      return GlassAlertDialog(
        clipBehavior: Clip.hardEdge,
        title: const Text('应用图标'),
        contentPadding: const EdgeInsets.only(top: 6, bottom: 4),
        content: SingleChildScrollView(child: options),
        actions: [
          TextButton(
            onPressed: () {
              // Close first: applying starts the app again on the chosen
              // alias, and a later pop would take the page behind with it.
              Get.back();
              _apply();
            },
            child: const Text('完成'),
          ),
        ],
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('应用图标', style: theme.textTheme.titleMedium),
          const SizedBox(height: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 430),
            child: SingleChildScrollView(child: options),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () {
                close();
                _apply();
              },
              child: const Text('完成'),
            ),
          ),
        ],
      ),
    );
  }
}

class _AppIconOption extends StatelessWidget {
  const _AppIconOption({
    required this.variant,
    required this.level,
    required this.selected,
    required this.onTap,
  });

  final String variant;
  final int level;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(GlassRadii.card),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Row(
          spacing: 12,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Image.asset(
                AppIcon.previewOf(variant, level),
                width: 42,
                height: 42,
                fit: BoxFit.cover,
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    AppIcon.labelOf(variant),
                    style: theme.textTheme.titleSmall,
                  ),
                  Text(
                    AppIcon.descriptionOf(variant),
                    style: TextStyle(
                      fontSize: 11,
                      color: theme.colorScheme.outline,
                    ),
                  ),
                ],
              ),
            ),
            GlassRadioMark(value: selected, size: 22),
          ],
        ),
      ),
    );
  }
}

/// The cache-path actions, expanded out of their row.
///
/// The four actions are the dialog's four options; they close the popover
/// first so the file picker opens over the page rather than over the card.
Widget _downPathPopoverBody(VoidCallback close, VoidCallback setState) {
  return GlassDialogBody(
    title: '缓存路径',
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SettingOverlayRow(
          title: '打开',
          icon: const Icon(Icons.folder_open_outlined),
          onTap: () {
            close();
            PathUtils.openDir(downloadPath);
          },
        ),
        SettingOverlayRow(
          title: '复制',
          icon: const Icon(Icons.copy_outlined),
          onTap: () {
            close();
            Utils.copyText(downloadPath);
          },
        ),
        SettingOverlayRow(
          title: '重置',
          icon: const Icon(Icons.restart_alt),
          onTap: () {
            close();
            final defPath = defDownloadPath;
            if (downloadPath == defPath) return;
            downloadPath = defPath;
            setState();
            Get.find<DownloadService>().initDownloadList();
            GStorage.setting.delete(SettingBoxKey.downloadPath);
          },
        ),
        SettingOverlayRow(
          title: '设置新路径',
          icon: const Icon(Icons.drive_folder_upload_outlined),
          onTap: () async {
            close();
            final path = await FilePicker.getDirectoryPath(
              initialDirectory: Directory(downloadPath).existsSync()
                  ? downloadPath
                  : null,
            );
            if (path == null || path == downloadPath) return;
            downloadPath = path;
            setState();
            Get.find<DownloadService>().initDownloadList();
            GStorage.setting.put(SettingBoxKey.downloadPath, path);
          },
        ),
      ],
    ),
  );
}

void _showDownPathDialog(BuildContext context, VoidCallback setState) {
  // One list for both modes: the glass menu grows out of the row, and the
  // Material dialog is rebuilt from the same rows.
  final items = [
    AppContextMenuItem(
      '打开',
      onPressed: () => PathUtils.openDir(downloadPath),
    ),
    AppContextMenuItem(
      '复制',
      onPressed: () => Utils.copyText(downloadPath),
    ),
    AppContextMenuItem(
      '重置',
      onPressed: () {
        final defPath = defDownloadPath;
        if (downloadPath == defPath) return;
        downloadPath = defPath;
        setState();
        Get.find<DownloadService>().initDownloadList();
        GStorage.setting.delete(SettingBoxKey.downloadPath);
      },
    ),
    AppContextMenuItem(
      '设置新路径',
      onPressed: () async {
        final path = await FilePicker.getDirectoryPath(
          initialDirectory: Directory(downloadPath).existsSync()
              ? downloadPath
              : null,
        );
        if (path == null || path == downloadPath) return;
        downloadPath = path;
        setState();
        Get.find<DownloadService>().initDownloadList();
        GStorage.setting.put(SettingBoxKey.downloadPath, path);
      },
    ),
  ];
  showAnchoredMenuOr(
    context: context,
    targetRect: contextMenuRectOf(context),
    items: items,
    fallback: () => showGlassDialog(
      context: context,
      builder: (context) => GlassSimpleDialog(
        clipBehavior: Clip.hardEdge,
        contentPadding: const EdgeInsets.symmetric(vertical: 12),
        children: [
          for (final item in items)
            DialogOption(
              onPressed: () {
                Get.back();
                item.onPressed?.call();
              },
              child: Text(item.label, style: const TextStyle(fontSize: 14)),
            ),
        ],
      ),
    ),
  );
}

void _showTouchSlopDialog(BuildContext context, VoidCallback setState) {
  showGlassInputDialog(
    context: context,
    title: '横向滑动阈值',
    initialValue: Pref.touchSlopH.toString(),
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    inputFormatters: FilteringText.decimal,
    onConfirm: (value) => _saveTouchSlop(value, setState),
  );
}

bool _saveTouchSlop(String value, VoidCallback setState) {
  final double val;
  try {
    val = double.parse(value);
  } catch (e) {
    SmartDialog.showToast(e.toString());
    return false;
  }
  touchSlopH = val;
  GStorage.setting.put(SettingBoxKey.touchSlopH, val).whenComplete(setState);
  return true;
}

Future<void> _applyRefreshDisplacement(
  double res,
  VoidCallback setState,
) async {
  displacement = res;
  await GStorage.setting.put(SettingBoxKey.refreshDisplacement, res);
  if (WidgetsBinding.instance.rootElement case final context?) {
    context.visitChildElements(_visitor);
  }
  setState();
}

Future<void> _showRefreshDialog(
  BuildContext context,
  VoidCallback setState,
) async {
  final res = await showGlassDialog<double>(
    context: context,
    builder: (context) => SliderDialog(
      title: const Text('刷新指示器高度'),
      min: 10.0,
      max: 100.0,
      divisions: 9,
      value: Pref.refreshDisplacement,
    ),
  );
  if (res != null) {
    await _applyRefreshDisplacement(res, setState);
  }
}

void _visitor(Element context) {
  if (!context.mounted) return;
  if (context.widget is RefreshIndicator) {
    context.markNeedsBuild();
  } else {
    context.visitChildren(_visitor);
  }
}

/// The default-folder picker, expanded out of the 快速收藏 row.
///
/// The folders are fetched when the card opens, so the popover morphs out of
/// the row at once and fills in; the dialog it replaces did the same fetch
/// before it could be shown at all.
Widget _favFolderPopoverBuilder(
  BuildContext context,
  VoidCallback close,
  VoidCallback setState,
) {
  return GlassDialogBody(
    title: '选择默认收藏夹',
    child: _FavFolderPopoverList(close: close),
  );
}

class _FavFolderPopoverList extends StatefulWidget {
  const _FavFolderPopoverList({required this.close});

  final VoidCallback close;

  @override
  State<_FavFolderPopoverList> createState() => _FavFolderPopoverListState();
}

class _FavFolderPopoverListState extends State<_FavFolderPopoverList> {
  List<FavFolderInfo>? _list;
  bool _loading = true;
  bool _loggedOut = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!Accounts.main.isLogin) {
      _loggedOut = true;
      _loading = false;
      setState(() {});
      return;
    }
    final res = await FavHttp.allFavFolders(Accounts.main.mid);
    if (!mounted) return;
    setState(() {
      _loading = false;
      if (res case Success(:final response)) {
        _list = response.list;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const SizedBox(
        height: 80,
        child: Center(child: GlassProgress(size: 36)),
      );
    }
    if (_loggedOut) {
      return const SizedBox(
        height: 80,
        child: Center(child: Text('请先登录')),
      );
    }
    final list = _list;
    if (list == null || list.isEmpty) {
      return const SizedBox(
        height: 80,
        child: Center(child: Text('暂无收藏夹')),
      );
    }
    final quickFavId = Pref.quickFavId;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 380),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final item in list)
              SettingOverlayRow(
                title: item.title,
                selected: item.id == quickFavId,
                onTap: () {
                  widget.close();
                  GStorage.setting.put(SettingBoxKey.quickFavId, item.id);
                  SmartDialog.showToast('设置成功');
                },
              ),
          ],
        ),
      ),
    );
  }
}

Future<void> _showFavDialog(BuildContext context) async {
  if (Accounts.main.isLogin) {
    final res = await FavHttp.allFavFolders(Accounts.main.mid);
    if (res case Success(:final response)) {
      final list = response.list;
      if (list == null || list.isEmpty) {
        return;
      }
      final quickFavId = Pref.quickFavId;
      if (!context.mounted) return;
      showGlassDialog(
        context: context,
        builder: (context) => GlassAdaptive(
          material: (context) => GlassAlertDialog(
            clipBehavior: Clip.hardEdge,
            title: const Text('选择默认收藏夹'),
            contentPadding: const EdgeInsets.only(top: 5, bottom: 18),
            content: SingleChildScrollView(
              child: RadioGroup(
                onChanged: (value) {
                  Get.back();
                  GStorage.setting.put(SettingBoxKey.quickFavId, value);
                  SmartDialog.showToast('设置成功');
                },
                groupValue: quickFavId,
                child: Column(
                  children: list
                      .map(
                        (item) => RadioListTile(
                          toggleable: true,
                          dense: true,
                          title: Text(item.title),
                          value: item.id,
                        ),
                      )
                      .toList(),
                ),
              ),
            ),
          ),
          glass: (context) => GlassAlertDialog(
            constraints: const BoxConstraints.tightFor(
              width: GlassOverlayMetrics.popoverWidth,
            ),
            contentPadding: EdgeInsets.zero,
            content: GlassDialogBody(
              title: '选择默认收藏夹',
              onCancel: Get.back,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 380),
                child: SingleChildScrollView(
                  child: Column(
                    children: [
                      for (final item in list)
                        SettingOverlayRow(
                          title: item.title,
                          selected: item.id == quickFavId,
                          onTap: () {
                            Get.back();
                            GStorage.setting.put(
                              SettingBoxKey.quickFavId,
                              item.id,
                            );
                            SmartDialog.showToast('设置成功');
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
    } else {
      res.toast();
    }
  }
}

Future<void> _applyReplyCount(double res, VoidCallback setState) async {
  await GStorage.setting.put(SettingBoxKey.retryCount, res.toInt());
  setState();
  SmartDialog.showToast('重启生效');
}

Future<void> _showReplyCountDialog(
  BuildContext context,
  VoidCallback setState,
) async {
  final res = await showGlassDialog<double>(
    context: context,
    builder: (context) => SliderDialog(
      title: const Text('连接重试次数'),
      min: 0,
      max: 8,
      divisions: 8,
      precise: 0,
      value: Pref.retryCount.toDouble(),
    ),
  );
  if (res != null) {
    await _applyReplyCount(res, setState);
  }
}

Future<void> _applyReplyDelay(double res, VoidCallback setState) async {
  await GStorage.setting.put(SettingBoxKey.retryDelay, res.toInt());
  setState();
  SmartDialog.showToast('重启生效');
}

Future<void> _showReplyDelayDialog(
  BuildContext context,
  VoidCallback setState,
) async {
  final res = await showGlassDialog<double>(
    context: context,
    builder: (context) => SliderDialog(
      title: const Text('连接重试间隔'),
      min: 0,
      max: 1000,
      divisions: 10,
      precise: 0,
      value: Pref.retryDelay.toDouble(),
      suffix: 'ms',
    ),
  );
  if (res != null) {
    await _applyReplyDelay(res, setState);
  }
}

void _showProxyDialog(BuildContext context) {
  final hostController = TextEditingController(text: Pref.systemProxyHost);
  final portController = TextEditingController(text: Pref.systemProxyPort);

  void apply() {
    GStorage.setting.put(
      SettingBoxKey.systemProxyHost,
      hostController.text,
    );
    GStorage.setting.put(SettingBoxKey.systemProxyPort, portController.text);
  }

  showGlassDialog(
    context: context,
    builder: (context) => GlassAdaptive(
      material: (context) => GlassAlertDialog(
        title: const Text('设置代理'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 6),
            TextField(
              controller: hostController,
              decoration: const InputDecoration(
                isDense: true,
                labelText: '请输入Host，使用 . 分割',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.all(Radius.circular(6)),
                ),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: portController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                isDense: true,
                labelText: '请输入Port',
                border: OutlineInputBorder(borderRadius: .all(.circular(6))),
              ),
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            ),
          ],
        ),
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
              Get.back();
              apply();
            },
            child: const Text('确认'),
          ),
        ],
      ),
      glass: (context) => StatefulBuilder(
        onDispose: () {
          hostController.dispose();
          portController.dispose();
        },
        builder: (context, _) => GlassAlertDialog(
          constraints: const BoxConstraints.tightFor(
            width: GlassOverlayMetrics.popoverWidth,
          ),
          contentPadding: EdgeInsets.zero,
          content: GlassDialogBody(
            title: '设置代理',
            onCancel: Get.back,
            onConfirm: () {
              Get.back();
              apply();
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  GlassTextField(
                    controller: hostController,
                    labelText: '请输入Host，使用 . 分割',
                  ),
                  const SizedBox(height: 10),
                  GlassTextField(
                    controller: portController,
                    labelText: '请输入Port',
                    keyboardType: TextInputType.number,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                    ],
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

void _showCacheDialog(BuildContext context, VoidCallback setState) {
  showGlassInputDialog(
    context: context,
    title: '最大缓存大小',
    maxLength: 6,
    keyboardType: TextInputType.number,
    inputFormatters: FilteringText.decimal,
    suffixText: 'MB',
    onConfirm: (value) => _saveMaxCacheSize(value, setState),
  );
}

bool _saveMaxCacheSize(String value, VoidCallback setState) {
  final num val;
  try {
    val = num.parse(value);
  } catch (e) {
    SmartDialog.showToast(e.toString());
    return false;
  }
  GStorage.setting
      .put(SettingBoxKey.maxCacheSize, val * 1024 * 1024)
      .whenComplete(setState);
  return true;
}

void _showAiTextDialog(
  BuildContext context,
  VoidCallback setState, {
  required String title,
  required String key,
  required String initialValue,
  String? description,
  String? hintText,
  bool obscureText = false,
}) {
  showGlassInputDialog(
    context: context,
    title: title,
    description: description,
    initialValue: initialValue,
    hintText: hintText,
    obscureText: obscureText,
    keyboardType: obscureText ? null : TextInputType.url,
    onConfirm: (value) => _saveAiText(key, value, setState),
  );
}

bool _saveAiText(String key, String value, VoidCallback setState) {
  GStorage.setting.put(key, value.trim()).whenComplete(setState);
  return true;
}

Future<void> _testAiConnection() async {
  if (!AiCopyService.isConfigured) {
    SmartDialog.showToast('请先填写接口地址和模型');
    return;
  }
  SmartDialog.showLoading(msg: '正在测试 AI 连接');
  final error = await AiCopyService.testConnection();
  SmartDialog.dismiss();
  SmartDialog.showToast(error ?? '连接成功');
}

/// What the AI copy check is, where it runs and what it sends.
///
/// The interface, model and key rows only say how to configure the feature,
/// never what it does, which left the section unreadable on its own. This
/// row explains it in the same popover every other settings row uses.
Widget _aiCopyHelpContent(BuildContext context) {
  final theme = Theme.of(context);
  final heading = GlassTypography.primary(context, theme.textTheme.titleSmall);
  final body = GlassTypography.body(context, theme.textTheme.bodySmall);
  Widget section(String title, String text) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: heading),
        const SizedBox(height: 2),
        Text(text, style: body.copyWith(height: 1.5)),
      ],
    ),
  );
  return Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      section(
        '用途',
        '在视频页「更多」菜单里判断标题和简介是否像批量生成的营销或引流文案，'
            '给出 0-100 分。70 分及以上显示为「疑似 AI 文案」，'
            '可一键把 UP 主标记为「疑似 AI 文案」，同时加入本地黑名单。',
      ),
      section(
        '触发方式',
        '填写接口地址和模型后，视频页三点菜单出现「AI 检测文案」。'
            '只在点击时请求，不会在后台自动检测。',
      ),
      section(
        '发送的数据',
        '只发送视频标题和简介（简介最多 800 字）到你填写的接口，不发送账号信息。'
            '结果按视频缓存，同一视频再次检测不会重复请求，缓存最多保留 200 条。',
      ),
      section(
        '接口要求',
        '任意 OpenAI 兼容的 /chat/completions 接口都可以，例如 OpenAI、DeepSeek、'
            'Ollama、LM Studio；本地模型密钥可以留空。',
      ),
    ],
  );
}

void _showAiCopyHelp(BuildContext context, VoidCallback setState) {
  showGlassDialog<void>(
    context: context,
    builder: (context) => GlassAlertDialog(
      title: const Text('AI 文案检测'),
      content: SingleChildScrollView(child: _aiCopyHelpContent(context)),
      actions: [
        TextButton(onPressed: Get.back, child: const Text('知道了')),
      ],
    ),
  );
}

Widget _aiCopyHelpPopoverBuilder(
  BuildContext context,
  VoidCallback close,
  VoidCallback setState,
) {
  return GlassDialogBody(
    title: 'AI 文案检测',
    onConfirm: close,
    confirmText: '知道了',
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 420),
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: _aiCopyHelpContent(context),
      ),
    ),
  );
}

/// What the AI account check is, where the rules run and what a check costs.
Widget _aiAccountHelpContent(BuildContext context) {
  final theme = Theme.of(context);
  final heading = GlassTypography.primary(context, theme.textTheme.titleSmall);
  final body = GlassTypography.body(context, theme.textTheme.bodySmall);
  Widget section(String title, String text) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: heading),
        const SizedBox(height: 2),
        Text(text, style: body.copyWith(height: 1.5)),
      ],
    ),
  );
  return Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      section(
        '用途',
        '在评论长按菜单里判断这条评论的作者是否像 AI 机器人或批量运营号，'
            '给出 0-99 分。60 分及以上显示为「疑似 AI 账号」，'
            '可一键屏蔽并标记为「AI 评论」，标记只保存在本机。',
      ),
      section(
        '本地规则',
        '昵称、等级、认证、会员状态和评论内容全部在本机比对，'
            '不联网、不消耗 token，结果立即返回。',
      ),
      section(
        'AI 精判（可选）',
        '配置 AI 接口后，检测窗口会出现「AI 精判」。'
            '只有点击才会请求一次，发送昵称、等级、认证信息和这条评论（最多 300 字），'
            '单次约 300-800 token，属于很低的消耗；同一账号 7 天内只请求一次。',
      ),
      section(
        '触发方式',
        '只在评论菜单点击「检测 AI 账号」时运行，不会在后台自动检测。',
      ),
    ],
  );
}

void _showAiAccountHelp(BuildContext context, VoidCallback setState) {
  showGlassDialog<void>(
    context: context,
    builder: (context) => GlassAlertDialog(
      title: const Text('AI 账号检测'),
      content: SingleChildScrollView(child: _aiAccountHelpContent(context)),
      actions: [
        TextButton(onPressed: Get.back, child: const Text('知道了')),
      ],
    ),
  );
}

Widget _aiAccountHelpPopoverBuilder(
  BuildContext context,
  VoidCallback close,
  VoidCallback setState,
) {
  return GlassDialogBody(
    title: 'AI 账号检测',
    onConfirm: close,
    confirmText: '知道了',
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 420),
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: _aiAccountHelpContent(context),
      ),
    ),
  );
}
