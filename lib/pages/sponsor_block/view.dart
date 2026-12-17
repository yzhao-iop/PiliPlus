import 'package:PiliPlus/common/widgets/glass_controls.dart';
import 'package:PiliPlus/common/widgets/glass_dialog.dart';
import 'package:PiliPlus/common/widgets/glass_overlay.dart';
import 'package:PiliPlus/common/widgets/glass_popover_trigger.dart';
import 'package:PiliPlus/common/widgets/glass_popup_menu.dart';
import 'package:PiliPlus/common/widgets/glass_typography.dart';
import 'package:PiliPlus/common/widgets/pair.dart';
import 'package:PiliPlus/common/widgets/scaffold/simple_scaffold.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/sponsor_block.dart';
import 'package:PiliPlus/http/sponsor_block_api.dart';
import 'package:PiliPlus/models/common/sponsor_block/segment_type.dart';
import 'package:PiliPlus/models/common/sponsor_block/skip_type.dart';
import 'package:PiliPlus/models_new/sponsor_block/user_info.dart';
import 'package:PiliPlus/pages/setting/slide_color_picker.dart';
import 'package:PiliPlus/pages/setting/widgets/glass_setting_popover.dart';
import 'package:PiliPlus/pages/sponsor_block/widgets/server_picker.dart';
import 'package:PiliPlus/services/local_segment_db.dart';
import 'package:PiliPlus/utils/accounts/account_manager/account_mgr.dart';
import 'package:PiliPlus/utils/filtering_text.dart';
import 'package:PiliPlus/utils/page_utils.dart';
import 'package:PiliPlus/utils/sponsor_block_server.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:flutter/services.dart' show FilteringTextInputFormatter;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_design_icons_flutter/material_design_icons_flutter.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/v4.dart';
import 'package:PiliPlus/common/widgets/glass_switch.dart';

class SponsorBlockPage extends StatefulWidget {
  const SponsorBlockPage({super.key});

  @override
  State<SponsorBlockPage> createState() => _SponsorBlockPageState();
}

class _SponsorBlockPageState extends State<SponsorBlockPage> {
  final _url = SponsorBlockApi.bsbUrl;
  double _blockLimit = Pref.blockLimit;
  final _blockSettings = Pref.blockSettings;
  final List<Color> _blockColor = Pref.blockColor;
  String _userId = Pref.blockUserID;
  bool _blockToast = Pref.blockToast;
  bool _blockMute = Pref.blockMute;
  String _blockServer = Pref.blockServer;
  String _blockFallbackServer = Pref.blockFallbackServer;
  bool _blockTrack = Pref.blockTrack;
  final _serverStatus = Rxn<bool>();
  final _userInfo = LoadingState<UserInfo>.loading().obs;
  LocalSegmentDbStatus? _localDbStatus;
  bool _localDbBusy = false;

  /// The colour the open picker is previewing, held apart from [_blockColor]
  /// so a dismissed picker leaves nothing behind: the array is only written
  /// when the colour is committed.
  Color? _colorPreview;

  Box setting = GStorage.setting;

  @override
  void initState() {
    super.initState();
    _checkServerStatus();
    _getUserInfo();
    _refreshLocalDb();
  }

  Future<void> _refreshLocalDb() async {
    final status = await LocalSegmentDatabase.instance.status();
    if (mounted) {
      setState(() => _localDbStatus = status);
    }
  }

  Future<void> _importLocalDb() async {
    setState(() => _localDbBusy = true);
    final progress = ValueNotifier<double?>(null);
    var importing = false;
    var dialogOpen = true;
    showGlassDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => GlassAlertDialog(
        title: const Text('本地数据库'),
        content: ValueListenableBuilder<double?>(
          valueListenable: progress,
          builder: (_, value, _) {
            final text = value == null
                ? (importing ? '正在建立索引…' : '正在连接…')
                : '正在下载 ${(value * 100).toStringAsFixed(0)}%';
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(text, style: const TextStyle(fontSize: 14)),
                const SizedBox(height: 12),
                LinearProgressIndicator(value: value),
              ],
            );
          },
        ),
        actions: const [],
      ),
    ).whenComplete(() => dialogOpen = false);
    try {
      final status = await LocalSegmentDatabase.instance.downloadAndImport(
        onProgress: (received, total) {
          if (total > 0) {
            progress.value = received / total;
          }
        },
        onImportStart: () {
          importing = true;
          progress.value = null;
        },
      );
      if (mounted) {
        setState(() => _localDbStatus = status);
      }
      SmartDialog.showToast('本地数据库已更新：${status.count} 条片段');
    } catch (e) {
      SmartDialog.showToast('导入失败：$e');
    } finally {
      if (dialogOpen) {
        Get.back();
      }
      if (mounted) {
        setState(() => _localDbBusy = false);
      }
      WidgetsBinding.instance.addPostFrameCallback((_) => progress.dispose());
    }
  }

  Future<void> _deleteLocalDb() async {
    setState(() => _localDbBusy = true);
    try {
      await LocalSegmentDatabase.instance.delete();
      if (mounted) {
        setState(() => _localDbStatus = null);
      }
      SmartDialog.showToast('本地数据库已删除');
    } catch (e) {
      SmartDialog.showToast('删除失败：$e');
    } finally {
      if (mounted) {
        setState(() => _localDbBusy = false);
      }
    }
  }

  Future<void> _checkServerStatus() async {
    _serverStatus.value = (await SponsorBlock.readyStatus()).isSuccess;
  }

  Future<void> _getUserInfo() async {
    _userInfo.value = await SponsorBlock.userInfo();
  }

  Widget _blockLimitItem(
    ThemeData theme,
    TextStyle titleStyle,
    TextStyle subTitleStyle,
  ) => GlassPopoverTrigger(
    onPressed: () async {
      final result = await showGlassInputDialog(
        context: context,
        title: '最短片段时长',
        description: '忽略短于此时长的片段',
        initialValue: _blockLimit.toString(),
        suffixText: 's',
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: FilteringText.decimal,
        onConfirm: (value) {
          if (double.tryParse(value) == null) {
            SmartDialog.showToast('请输入数字');
            return false;
          }
          return true;
        },
      );
      if (result == null || !context.mounted) {
        return;
      }
      _blockLimit = double.parse(result);
      setting.put(SettingBoxKey.blockLimit, _blockLimit);
      (context as Element).markNeedsBuild();
    },
    builder: (context, toggle) => ListTile(
      dense: true,
      onTap: toggle,
      title: Text('最短片段时长', style: titleStyle),
      subtitle: Text(
        '忽略短于此时长的片段',
        style: subTitleStyle,
      ),
      trailing: Text(
        '${_blockLimit}s',
        style: const TextStyle(fontSize: 13),
      ),
    ),
    // The form grows out of the row that was pressed instead of fading in
    // over the page.
    contentBuilder: (context, close) => GlassTextInputPopover(
      title: '最短片段时长',
      description: '忽略短于此时长的片段',
      initialValue: _blockLimit.toString(),
      suffixText: 's',
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: FilteringText.decimal,
      confirmText: '确定',
      close: close,
      onConfirm: (value) {
        final limit = double.tryParse(value);
        if (limit == null) {
          SmartDialog.showToast('请输入数字');
          return false;
        }
        _blockLimit = limit;
        setting.put(SettingBoxKey.blockLimit, _blockLimit);
        (this.context as Element).markNeedsBuild();
        return true;
      },
    ),
  );

  Widget _aboutItem(TextStyle titleStyle, TextStyle subTitleStyle) => ListTile(
    dense: true,
    title: Text('关于空降助手', style: titleStyle),
    subtitle: Text(_url, style: subTitleStyle),
    onTap: () => PageUtils.launchURL(_url),
  );

  Widget _userIdItem(
    ThemeData theme,
    TextStyle titleStyle,
    TextStyle subTitleStyle,
  ) => GlassPopoverTrigger(
    onPressed: () async {
      final result = await showGlassInputDialog(
        context: context,
        title: '用户ID',
        initialValue: _userId,
        minLines: 1,
        maxLines: 4,
        inputFormatters: [
          FilteringTextInputFormatter.allow(RegExp(r'[a-fA-F\d-]+')),
        ],
        leadingActionText: '随机',
        onLeadingAction: _randomUserId,
        onConfirm: (value) {
          if (!Pref.blockUserIDRegExp.hasMatch(value)) {
            SmartDialog.showToast('用户ID必须为UUID格式的安装令牌');
            return false;
          }
          return true;
        },
      );
      if (result == null || !context.mounted) {
        return;
      }
      _applyUserId(result);
    },
    builder: (context, toggle) => ListTile(
      dense: true,
      title: Text('用户ID', style: titleStyle),
      subtitle: Text(_userId, style: subTitleStyle),
      onTap: toggle,
    ),
    // The form grows out of the row that was pressed instead of fading in
    // over the page.
    contentBuilder: (context, close) => GlassTextInputPopover(
      title: '用户ID',
      initialValue: _userId,
      minLines: 1,
      maxLines: 4,
      inputFormatters: [
        FilteringTextInputFormatter.allow(RegExp(r'[a-fA-F\d-]+')),
      ],
      leadingAction: TextButton(
        onPressed: _randomUserId,
        child: const Text('随机'),
      ),
      confirmText: '确定',
      close: close,
      onConfirm: (value) {
        if (!Pref.blockUserIDRegExp.hasMatch(value)) {
          SmartDialog.showToast('用户ID必须为UUID格式的安装令牌');
          return false;
        }
        _applyUserId(value);
        return true;
      },
    ),
  );

  void _randomUserId() {
    _userId = const UuidV4().generate().toLowerCase();
    setting.put(SettingBoxKey.blockUserID, _userId);
    if (mounted) {
      (context as Element).markNeedsBuild();
    }
  }

  void _applyUserId(String value) {
    _userId = value.toLowerCase();
    setting.put(SettingBoxKey.blockUserID, _userId);
    (context as Element).markNeedsBuild();
  }

  Widget _blockToastItem(TextStyle titleStyle) => Builder(
    builder: (context) {
      void update() {
        _blockToast = !_blockToast;
        setting.put(SettingBoxKey.blockToast, _blockToast);
        (context as Element).markNeedsBuild();
      }

      return ListTile(
        dense: true,
        onTap: update,
        title: Text(
          '显示跳过Toast',
          style: titleStyle,
        ),
        trailing: GlassToggleSwitch(
          value: _blockToast,
          onChanged: (val) => update(),
        ),
      );
    },
  );

  Widget _blockMuteItem(TextStyle titleStyle, TextStyle subTitleStyle) =>
      Builder(
        builder: (context) {
          void update() {
            _blockMute = !_blockMute;
            setting.put(SettingBoxKey.blockMute, _blockMute);
            (context as Element).markNeedsBuild();
          }

          return ListTile(
            dense: true,
            onTap: update,
            title: Text(
              '静音片段',
              style: titleStyle,
            ),
            subtitle: Text(
              '对标记为静音的片段自动静音，而不是跳过',
              style: subTitleStyle,
            ),
            trailing: GlassToggleSwitch(
              value: _blockMute,
              onChanged: (val) => update(),
            ),
          );
        },
      );

  Widget _blockTrackItem(
    TextStyle titleStyle,
    TextStyle subTitleStyle,
  ) => Builder(
    builder: (context) {
      void update() {
        _blockTrack = !_blockTrack;
        setting.put(SettingBoxKey.blockTrack, _blockTrack);
        (context as Element).markNeedsBuild();
      }

      return ListTile(
        dense: true,
        onTap: update,
        title: Text(
          '跳过次数统计跟踪',
          style: titleStyle,
        ),
        subtitle: Text(
          // from origin extension
          '此功能追踪您跳过了哪些片段，让用户知道他们提交的片段帮助了多少人。同时点赞会作为依据，确保垃圾信息不会污染数据库。在您每次跳过片段时，我们都会向服务器发送一条消息。希望大家开启此项设置，以便得到更准确的统计数据。:)',
          style: subTitleStyle,
        ),
        trailing: GlassToggleSwitch(
          value: _blockTrack,
          onChanged: (val) => update(),
        ),
      );
    },
  );

  Widget _blockUserInfo(
    ThemeData theme,
    TextStyle titleStyle,
    TextStyle subTitleStyle,
  ) => Obx(
    () {
      return ListTile(
        dense: true,
        onTap: () {
          _userInfo.value = LoadingState.loading();
          _getUserInfo();
        },
        title: Text(
          '您的信息',
          style: titleStyle,
        ),
        subtitle: switch (_userInfo.value) {
          Loading() => const SizedBox.shrink(),
          Success<UserInfo>(:final response) => Text(
            response.toString(),
            style: subTitleStyle,
          ),
          Error(:final errMsg) => Text(
            errMsg ?? '服务器错误',
            style: subTitleStyle.copyWith(color: theme.colorScheme.error),
          ),
        },
      );
    },
  );

  Widget _blockServerItem(
    TextStyle titleStyle,
    TextStyle subTitleStyle,
  ) => GlassPopoverTrigger(
    onPressed: () async {
      final result = await showSponsorBlockServerPicker(
        context,
        current: _blockServer,
        titleStyle: titleStyle,
      );
      if (result == null || !mounted) {
        return;
      }
      _applyServer(result);
    },
    builder: (context, toggle) => ListTile(
      dense: true,
      onTap: toggle,
      title: Text(
        '服务器地址',
        style: titleStyle,
      ),
      subtitle: Text(
        _blockServer,
        style: subTitleStyle,
      ),
    ),
    contentBuilder: (context, close) => SponsorBlockServerPickerPopover(
      current: _blockServer,
      close: close,
      onSelected: _applyServer,
    ),
  );

  /// Stores the chosen address and refreshes everything that was read from the
  /// old one.
  void _applyServer(String result) {
    final server = SponsorBlockServer.normalize(result);
    if (server == SponsorBlockServer.normalize(_blockServer)) {
      return;
    }
    _blockServer = server;
    setting.put(SettingBoxKey.blockServer, server);
    AccountManager.blockServer = server;
    _serverStatus.value = null;
    _checkServerStatus();
    _getUserInfo();
    if (mounted) {
      setState(() {});
    }
  }

  /// The second address a read falls back to. Clearing it turns the fallback
  /// off, so the row reads "未启用" rather than pretending to have a server.
  Widget _blockFallbackServerItem(
    TextStyle titleStyle,
    TextStyle subTitleStyle,
  ) {
    final fallback = SponsorBlockServer.normalize(_blockFallbackServer);
    final String subtitle;
    if (fallback.isEmpty) {
      subtitle = '未启用';
    } else if (fallback == SponsorBlockServer.normalize(_blockServer)) {
      subtitle = '与服务器地址相同, 不会启用';
    } else {
      subtitle = fallback;
    }
    return GlassPopoverTrigger(
      onPressed: () async {
        final result = await showSponsorBlockServerPicker(
          context,
          current: fallback,
          allowDisable: true,
          titleStyle: titleStyle,
        );
        if (result == null || !mounted) {
          return;
        }
        _applyFallbackServer(result);
      },
      builder: (context, toggle) => ListTile(
        dense: true,
        onTap: toggle,
        title: Text('备用服务器地址', style: titleStyle),
        subtitle: Text(subtitle, style: subTitleStyle),
      ),
      contentBuilder: (context, close) => SponsorBlockServerPickerPopover(
        current: fallback,
        allowDisable: true,
        close: close,
        onSelected: _applyFallbackServer,
      ),
    );
  }

  void _applyFallbackServer(String result) {
    final server = SponsorBlockServer.normalize(result);
    if (server == SponsorBlockServer.normalize(_blockFallbackServer)) {
      return;
    }
    _blockFallbackServer = server;
    setting.put(SettingBoxKey.blockFallbackServer, server);
    if (mounted) {
      setState(() {});
    }
  }

  Widget _localDbItem(
    ThemeData theme,
    TextStyle titleStyle,
    TextStyle subTitleStyle,
  ) {
    final status = _localDbStatus;
    return GlassPopoverTrigger(
      onPressed: _localDbBusy
          ? null
          : () => _showLocalDbDialog(theme, titleStyle),
      builder: (context, toggle) => ListTile(
        dense: true,
        enabled: !_localDbBusy,
        onTap: _localDbBusy ? null : toggle,
        title: Text('本地数据库', style: titleStyle),
        subtitle: Text(
          status == null
              ? '下载社区快照后可离线匹配历史视频，并减少服务器请求'
              : '${status.count} 条片段 · ${status.videos} 个视频 · 快照 ${status.version}',
          style: subTitleStyle,
        ),
        trailing: _localDbBusy
            ? const GlassProgress(size: 16, strokeWidth: 2)
            : Text(
                status == null ? '未导入' : '已导入',
                style: TextStyle(
                  fontSize: 13,
                  color: status == null
                      ? theme.colorScheme.outline
                      : theme.colorScheme.primary,
                ),
              ),
      ),
      contentBuilder: (context, close) => _localDbPopover(context, close),
    );
  }

  /// The local database card, grown out of its row.
  ///
  /// It carries the same three actions the dialog did, in the same order, but
  /// drawn by [GlassDialogBody] so the title, the secondary text and the
  /// buttons match every other settings platter.
  Widget _localDbPopover(BuildContext context, VoidCallback close) {
    final theme = Theme.of(context);
    final status = _localDbStatus;
    return GlassDialogBody(
      title: '本地数据库',
      leadingAction: status == null
          ? null
          : TextButton(
              onPressed: () {
                close();
                _deleteLocalDb();
              },
              child: Text(
                '删除',
                style: TextStyle(color: theme.colorScheme.error),
              ),
            ),
      onCancel: close,
      cancelText: '关闭',
      onConfirm: () {
        close();
        _importLocalDb();
      },
      confirmText: status == null ? '下载' : '更新',
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 420),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                status == null
                    ? '下载社区公开快照（约 7 MB）并建立本地索引。之后查询片段时先查本地再合并在线结果，服务器不可用时也能跳过历史视频的片段。'
                    : '已导入 ${status.count} 条片段，覆盖 ${status.videos} 个视频，快照版本 ${status.version}。',
                style: GlassTypography.body(
                  context,
                  theme.textTheme.bodySmall?.copyWith(height: 1.5),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                LocalSegmentDatabase.snapshotLicense,
                style: GlassTypography.secondary(
                  context,
                  theme.textTheme.labelSmall,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showLocalDbDialog(ThemeData theme, TextStyle titleStyle) {
    final status = _localDbStatus;
    showGlassDialog(
      context: context,
      builder: (_) => GlassAlertDialog(
        title: Text('本地数据库', style: titleStyle),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              status == null
                  ? '下载社区公开快照（约 7 MB）并建立本地索引。之后查询片段时先查本地再合并在线结果，服务器不可用时也能跳过历史视频的片段。'
                  : '已导入 ${status.count} 条片段，覆盖 ${status.videos} 个视频，快照版本 ${status.version}。',
              style: const TextStyle(fontSize: 14),
            ),
            const SizedBox(height: 8),
            Text(
              LocalSegmentDatabase.snapshotLicense,
              style: TextStyle(fontSize: 12, color: theme.colorScheme.outline),
            ),
          ],
        ),
        actions: [
          if (status != null)
            TextButton(
              onPressed: () {
                Get.back();
                _deleteLocalDb();
              },
              child: Text(
                '删除',
                style: TextStyle(color: theme.colorScheme.error),
              ),
            ),
          TextButton(
            onPressed: Get.back,
            child: Text(
              '取消',
              style: TextStyle(color: theme.colorScheme.outline),
            ),
          ),
          TextButton(
            onPressed: () {
              Get.back();
              _importLocalDb();
            },
            child: Text(status == null ? '下载' : '更新'),
          ),
        ],
      ),
    );
  }

  Widget _serverStatusItem(ThemeData theme, TextStyle titleStyle) => Obx(
    () {
      String status;
      Color? color;
      switch (_serverStatus.value) {
        case null:
          status = '——';
        case true:
          status = '正常';
          color = theme.colorScheme.primary;
        case false:
          status = '错误';
          color = theme.colorScheme.error;
      }
      return ListTile(
        dense: true,
        onTap: () {
          _serverStatus.value = null;
          _checkServerStatus();
        },
        title: Text('服务器状态', style: titleStyle),
        trailing: Text(
          status,
          style: TextStyle(fontSize: 13, color: color),
        ),
      );
    },
  );

  void onSelectColor(
    BuildContext context,
    int index,
    Color color,
    Pair<SegmentType, SkipType> item,
  ) {
    showGlassDialog(
      context: context,
      builder: (_) => GlassAlertDialog(
        clipBehavior: Clip.hardEdge,
        contentPadding: const EdgeInsets.symmetric(vertical: 16),
        title: Text.rich(
          TextSpan(
            children: [
              const TextSpan(
                text: 'Color Picker ',
                style: TextStyle(fontSize: 15),
              ),
              WidgetSpan(
                alignment: PlaceholderAlignment.middle,
                child: Container(
                  height: 10,
                  width: 10,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: color,
                  ),
                ),
                style: const TextStyle(fontSize: 13, height: 1),
              ),
              TextSpan(
                text: ' ${item.first.title}',
                style: const TextStyle(fontSize: 13, height: 1),
              ),
            ],
          ),
        ),
        content: SlideColorPicker(
          color: color,
          showResetBtn: true,
          onChanged: (Color? color) {
            _blockColor[index] = color ?? item.first.color;
            setting.put(
              SettingBoxKey.blockColor,
              _blockColor
                  .map((item) => item.toARGB32().toRadixString(16).substring(2))
                  .toList(),
            );
            (context as Element).markNeedsBuild();
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    const titleStyle = TextStyle(fontSize: 15);

    final subTitleStyle = TextStyle(
      fontSize: 13,
      color: theme.colorScheme.outline,
    );

    final divider = Divider(
      height: 1,
      color: theme.colorScheme.outline.withValues(alpha: 0.1),
    );

    final sliverDivider = SliverToBoxAdapter(child: divider);

    final dividerL = SliverToBoxAdapter(
      child: Divider(
        thickness: 16,
        color: theme.colorScheme.outline.withValues(alpha: 0.1),
      ),
    );

    return SimpleScaffold(
      appBar: AppBar(title: const Text('空降助手')),
      body: CustomScrollView(
        slivers: [
          dividerL,
          SliverToBoxAdapter(child: _serverStatusItem(theme, titleStyle)),
          dividerL,
          SliverToBoxAdapter(
            child: _blockLimitItem(theme, titleStyle, subTitleStyle),
          ),
          sliverDivider,
          SliverToBoxAdapter(child: _blockToastItem(titleStyle)),
          sliverDivider,
          SliverToBoxAdapter(
            child: _blockMuteItem(titleStyle, subTitleStyle),
          ),
          sliverDivider,
          SliverToBoxAdapter(child: _blockTrackItem(titleStyle, subTitleStyle)),
          sliverDivider,
          SliverToBoxAdapter(
            child: _blockUserInfo(theme, titleStyle, subTitleStyle),
          ),
          dividerL,
          SliverList.separated(
            itemCount: _blockSettings.length,
            itemBuilder: (context, index) =>
                _buildItem(theme, index, _blockSettings[index]),
            separatorBuilder: (context, index) => divider,
          ),
          dividerL,
          SliverToBoxAdapter(
            child: _userIdItem(theme, titleStyle, subTitleStyle),
          ),
          sliverDivider,
          SliverToBoxAdapter(
            child: _blockServerItem(titleStyle, subTitleStyle),
          ),
          sliverDivider,
          SliverToBoxAdapter(
            child: _blockFallbackServerItem(titleStyle, subTitleStyle),
          ),
          sliverDivider,
          SliverToBoxAdapter(
            child: _localDbItem(theme, titleStyle, subTitleStyle),
          ),
          dividerL,
          SliverToBoxAdapter(child: _aboutItem(titleStyle, subTitleStyle)),
          dividerL,
          SliverToBoxAdapter(
            child: SizedBox(
              height: 55 + MediaQuery.viewPaddingOf(context).bottom,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildItem(
    ThemeData theme,
    int index,
    Pair<SegmentType, SkipType> item,
  ) {
    return Builder(
      builder: (rowContext) {
        Color color = _blockColor[index];
        final isDisable = item.second == SkipType.disable;
        return GlassPopoverTrigger(
          onPressed: isDisable
              ? null
              : () => onSelectColor(rowContext, index, color, item),
          onOpen: () => _colorPreview = null,
          builder: (context, toggle) => ListTile(
            dense: true,
            enabled: !isDisable,
            onTap: isDisable ? null : toggle,
            title: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text.rich(
                  TextSpan(
                    children: [
                      WidgetSpan(
                        alignment: PlaceholderAlignment.middle,
                        child: Container(
                          height: 10,
                          width: 10,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: color,
                          ),
                        ),
                        style: const TextStyle(fontSize: 14, height: 1),
                      ),
                      TextSpan(
                        text: ' ${item.first.title}',
                        style: const TextStyle(fontSize: 14, height: 1),
                      ),
                    ],
                  ),
                ),
                Builder(
                  builder: (btnContext) {
                    return GlassPopupMenuButton<SkipType>(
                      initialValue: item.second,
                      onSelected: (e) {
                        final updateItem = isDisable || e == SkipType.disable;
                        item.second = e;
                        setting.put(
                          SettingBoxKey.blockSettings,
                          _blockSettings.map((e) => e.second.index).toList(),
                        );
                        if (updateItem) {
                          (rowContext as Element).markNeedsBuild();
                        } else {
                          (btnContext as Element).markNeedsBuild();
                        }
                      },
                      itemBuilder: (context) => SkipType.values
                          .map(
                            (item) => PopupMenuItem<SkipType>(
                              value: item,
                              child: Text(item.label),
                            ),
                          )
                          .toList(),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Text.rich(
                          style: TextStyle(
                            height: 1,
                            fontSize: 14,
                            color: isDisable
                                ? theme.colorScheme.outline.withValues(
                                    alpha: 0.7,
                                  )
                                : theme.colorScheme.secondary,
                          ),
                          strutStyle: const StrutStyle(
                            height: 1,
                            leading: 0,
                            fontSize: 14,
                          ),
                          TextSpan(
                            children: [
                              TextSpan(text: item.second.label),
                              WidgetSpan(
                                alignment: .middle,
                                child: Icon(
                                  size: 14,
                                  MdiIcons.unfoldMoreHorizontal,
                                  color: isDisable
                                      ? theme.colorScheme.outline.withValues(
                                          alpha: 0.7,
                                        )
                                      : theme.colorScheme.secondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
            subtitle: Text(
              item.first.description,
              style: TextStyle(
                fontSize: 12,
                color: isDisable ? null : theme.colorScheme.outline,
              ),
            ),
          ),
          contentBuilder: (context, close) =>
              _blockColorPopover(context, index, item, close),
        );
      },
    );
  }

  /// The colour picker, grown out of its row.
  ///
  /// The picker previews live through [onPreview] and nothing is written until
  /// 完成, so dismissing the card by tapping outside leaves the stored colour
  /// alone — the same outcome the dialog's 取消 had.
  Widget _blockColorPopover(
    BuildContext context,
    int index,
    Pair<SegmentType, SkipType> item,
    VoidCallback close,
  ) {
    final original = _blockColor[index];
    return GlassDialogBody(
      title: item.first.title,
      leadingAction: TextButton(
        onPressed: () {
          _commitBlockColor(index, item.first.color);
          _colorPreview = null;
          close();
        },
        child: const Text('重置'),
      ),
      onCancel: () {
        _colorPreview = null;
        close();
      },
      onConfirm: () {
        _commitBlockColor(index, _colorPreview ?? original);
        _colorPreview = null;
        close();
      },
      confirmText: '完成',
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: SlideColorPicker(
          color: original,
          showActions: false,
          onPreview: (color) => _colorPreview = color,
        ),
      ),
    );
  }

  void _commitBlockColor(int index, Color color) {
    _blockColor[index] = color;
    setting.put(
      SettingBoxKey.blockColor,
      _blockColor
          .map((item) => item.toARGB32().toRadixString(16).substring(2))
          .toList(),
    );
    if (mounted) {
      setState(() {});
    }
  }
}
