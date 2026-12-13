import 'package:PiliPlus/common/widgets/custom_icon.dart';
import 'package:PiliPlus/common/widgets/flutter/list_tile.dart';
import 'package:PiliPlus/common/widgets/glass_dialog.dart';
import 'package:PiliPlus/common/widgets/glass_overlay.dart';
import 'package:PiliPlus/common/widgets/glass_popover_trigger.dart';
import 'package:PiliPlus/common/widgets/glass_surface.dart';
import 'package:PiliPlus/common/widgets/glass_typography.dart';
import 'package:PiliPlus/common/widgets/scaffold/simple_scaffold.dart';
import 'package:PiliPlus/common/widgets/view_safe_area.dart';
import 'package:PiliPlus/http/login.dart';
import 'package:PiliPlus/models/common/setting_type.dart';
import 'package:PiliPlus/pages/about/view.dart';
import 'package:PiliPlus/pages/login/controller.dart';
import 'package:PiliPlus/pages/setting/common_setting.dart';
import 'package:PiliPlus/pages/setting/widgets/multi_select_dialog.dart';
import 'package:PiliPlus/pages/webdav/view.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/accounts/account.dart';
import 'package:PiliPlus/utils/utils.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_design_icons_flutter/material_design_icons_flutter.dart';
import 'package:material_ui/material_ui.dart' hide ListTile;

class _SettingsModel {
  final SettingType type;
  final String? subtitle;
  final Icon icon;

  const _SettingsModel({
    required this.type,
    this.subtitle,
    required this.icon,
  });
}

class SettingPage extends StatefulWidget {
  const SettingPage({super.key});

  @override
  State<SettingPage> createState() => _SettingPageState();
}

class _SettingPageState extends State<SettingPage> {
  late SettingType _type = .privacySetting;
  final RxBool _noAccount = Accounts.account.isEmpty.obs;
  late bool _isPortrait;
  late ThemeData theme;

  static const List<_SettingsModel> _items = [
    _SettingsModel(
      type: .privacySetting,
      subtitle: '账号、黑名单',
      icon: Icon(Icons.privacy_tip_outlined),
    ),
    _SettingsModel(
      type: .recommendSetting,
      subtitle: '推荐来源（web/app）、刷新保留内容、过滤器',
      icon: Icon(Icons.explore_outlined),
    ),
    _SettingsModel(
      type: .videoSetting,
      subtitle: '画质、音质、解码、缓冲、音频输出等',
      icon: Icon(Icons.video_settings_outlined),
    ),
    _SettingsModel(
      type: .playSetting,
      subtitle: '双击/长按、全屏、后台播放、弹幕、字幕、底部进度条等',
      icon: Icon(Icons.touch_app_outlined),
    ),
    _SettingsModel(
      type: .dmSetting,
      subtitle: '点击弹幕、弹幕行高、彩色弹幕、合并弹幕',
      icon: Icon(CustomIcons.dm_settings),
    ),
    _SettingsModel(
      type: .replySetting,
      subtitle: '过滤、屏蔽、记录、默认展示等',
      icon: Icon(Icons.comment_outlined),
    ),
    _SettingsModel(
      type: .dynSetting,
      subtitle: '过滤、屏蔽、默认展示等',
      icon: Icon(CustomIcons.motion_photos_on_outlined),
    ),
    _SettingsModel(
      type: .styleSetting,
      subtitle: '横屏适配（平板）、侧栏、列宽、首页、动态红点、主题、字号、图片、帧率等',
      icon: Icon(Icons.style_outlined),
    ),
    _SettingsModel(
      type: .extraSetting,
      subtitle: '震动、搜索、收藏、ai、评论、动态、代理、更新检查等',
      icon: Icon(Icons.extension_outlined),
    ),
    _SettingsModel(
      type: .webdavSetting,
      icon: Icon(MdiIcons.databaseCogOutline),
    ),
    _SettingsModel(
      type: .about,
      icon: Icon(Icons.info_outline),
    ),
  ];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    theme = Theme.of(context);
    _isPortrait = MediaQuery.isPortraitOf(context);
  }

  @override
  Widget build(BuildContext context) {
    return SimpleScaffold(
      appBar: AppBar(
        title: _isPortrait ? const Text('设置') : Text(_type.title),
      ),
      body: ViewSafeArea(
        child: _isPortrait
            ? _buildList(theme)
            : Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 4,
                    child: _buildList(theme),
                  ),
                  VerticalDivider(
                    width: 1,
                    color: theme.colorScheme.outline.withValues(alpha: 0.1),
                  ),
                  Expanded(
                    flex: 6,
                    child: switch (_type) {
                      .webdavSetting => const WebDavSettingPage(
                        showAppBar: false,
                      ),
                      .about => const AboutPage(showAppBar: false),
                      _ => CommonSetting(settingType: _type, showAppBar: false),
                    },
                  ),
                ],
              ),
      ),
    );
  }

  @override
  void dispose() {
    _noAccount.close();
    super.dispose();
  }

  void _toPage(SettingType type) {
    if (_isPortrait) {
      Get.to(
        () => switch (type) {
          .webdavSetting => const WebDavSettingPage(),
          .about => const AboutPage(),
          _ => CommonSetting(settingType: type),
        },
      );
    } else {
      _type = type;
      setState(() {});
    }
  }

  Color? _getTileColor(ThemeData theme, SettingType type) {
    if (_isPortrait) {
      return null;
    } else {
      return type == _type ? theme.colorScheme.onInverseSurface : null;
    }
  }

  Widget _buildList(ThemeData theme) {
    final padding = MediaQuery.viewPaddingOf(context);
    TextStyle titleStyle = theme.textTheme.titleMedium!;
    TextStyle subTitleStyle = theme.textTheme.labelMedium!.copyWith(
      color: theme.colorScheme.outline,
    );
    return ListView(
      padding: EdgeInsets.only(bottom: padding.bottom + 100),
      children: [
        _buildSearchItem(theme),
        ..._items
            .take(_items.length - 1)
            .map(
              (item) => ListTile(
                tileColor: _getTileColor(theme, item.type),
                onTap: () => _toPage(item.type),
                leading: item.icon,
                title: Text(item.type.title, style: titleStyle),
                subtitle: item.subtitle == null
                    ? null
                    : Text(item.subtitle!, style: subTitleStyle),
              ),
            ),
        ListTile(
          onTap: () => LoginPageController.switchAccountDialog(context),
          leading: const Icon(Icons.switch_account_outlined),
          title: Text('切换账号', style: titleStyle),
        ),
        Obx(
          () => _noAccount.value
              ? const SizedBox.shrink()
              : GlassPopoverTrigger(
                  onPressed: () => _logoutDialog(context),
                  builder: (context, toggle) => ListTile(
                    leading: const Icon(Icons.logout_outlined),
                    onTap: toggle,
                    title: Text('退出登录', style: titleStyle),
                  ),
                  contentBuilder: (context, close) => _LogoutPopover(
                    close: close,
                    onRemove: _removeAccounts,
                    onLogout: _logoutAccounts,
                  ),
                ),
        ),
        ListTile(
          tileColor: _getTileColor(theme, _items.last.type),
          onTap: () => _toPage(_items.last.type),
          leading: _items.last.icon,
          title: Text(_items.last.type.title, style: titleStyle),
        ),
      ],
    );
  }

  Future<void> _removeAccounts(Set<LoginAccount> accounts) async {
    await Accounts.deleteAll(accounts);
    if (mounted) _noAccount.value = Accounts.account.isEmpty;
  }

  static Future<LoginAccount?> _logoutWrapper(LoginAccount account) async {
    try {
      final res = await LoginHttp.logout(account);
      return res.isSuccess ? account : null;
    } catch (e, s) {
      Utils.reportError(e, s);
      return null;
    }
  }

  /// Signs [accounts] out on the server and reports the ones that succeeded.
  ///
  /// The card that hosts this owns the failure toast, so this only does the
  /// network work and the loading veil.
  static Future<Set<LoginAccount>> _logoutAccounts(
    Set<LoginAccount> accounts,
  ) async {
    SmartDialog.showLoading();
    final res = await Future.wait(accounts.map(_logoutWrapper));
    SmartDialog.dismiss();
    return res.nonNulls.toSet();
  }

  Future<void> _logoutDialog(BuildContext context) async {
    final result = await showGlassDialog<Set<LoginAccount>>(
      context: context,
      builder: (context) => MultiSelectDialog<LoginAccount>(
        title: '选择要登出的账号uid',
        initValues: const Iterable.empty(),
        values: {
          for (final i in Accounts.account.values) i: i.mid.toString(),
        },
      ),
    );
    if (!context.mounted || result == null || result.isEmpty) return;

    showGlassDialog(
      context: context,
      builder: (context) {
        return GlassAdaptive(
          material: (context) => GlassAlertDialog(
            title: const Text('提示'),
            content: Text(
              "确认要退出以下账号登录吗\n\n${result.map((i) => i.mid).join('\n')}",
            ),
            actions: [
              TextButton(
                onPressed: Get.back,
                child: Text(
                  '点错了',
                  style: TextStyle(color: theme.colorScheme.outline),
                ),
              ),
              TextButton(
                onPressed: () {
                  Get.back();
                  _removeAccounts(result);
                },
                child: Text(
                  '仅登出',
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ),
              TextButton(
                onPressed: () async {
                  SmartDialog.showLoading();
                  final res = await Future.wait(result.map(_logoutWrapper));
                  SmartDialog.dismiss();
                  final logoutAccounts = res.nonNulls.toSet();
                  if (logoutAccounts.isEmpty) {
                    SmartDialog.showToast('所选账号均退出登录失败');
                  } else {
                    Get.back();
                    _removeAccounts(logoutAccounts);
                    if (logoutAccounts.length != result.length) {
                      result.removeWhere(logoutAccounts.contains);
                      SmartDialog.showToast(
                        '账号 ${result.map((i) => i.mid).join(",")} 退出登录失败',
                      );
                    }
                  }
                },
                child: const Text('确认'),
              ),
            ],
          ),
          glass: (context) => GlassAlertDialog(
            contentPadding: EdgeInsets.zero,
            content: GlassDialogBody(
              title: '提示',
              actions: [
                TextButton(
                  onPressed: Get.back,
                  child: Text(
                    '点错了',
                    style: TextStyle(color: theme.colorScheme.outline),
                  ),
                ),
                TextButton(
                  onPressed: () {
                    Get.back();
                    _removeAccounts(result);
                  },
                  child: Text(
                    '仅登出',
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                ),
                TextButton(
                  onPressed: () async {
                    SmartDialog.showLoading();
                    final res = await Future.wait(result.map(_logoutWrapper));
                    SmartDialog.dismiss();
                    final logoutAccounts = res.nonNulls.toSet();
                    if (logoutAccounts.isEmpty) {
                      SmartDialog.showToast('所选账号均退出登录失败');
                    } else {
                      Get.back();
                      _removeAccounts(logoutAccounts);
                      if (logoutAccounts.length != result.length) {
                        result.removeWhere(logoutAccounts.contains);
                        SmartDialog.showToast(
                          '账号 ${result.map((i) => i.mid).join(",")} 退出登录失败',
                        );
                      }
                    }
                  },
                  child: const Text('确认'),
                ),
              ],
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                  "确认要退出以下账号登录吗\n\n${result.map((i) => i.mid).join('\n')}",
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  /// The 搜索 pill above the settings list.
  ///
  /// It used to be a plain Material chip, which left one opaque control on a
  /// glass page. It is now a glass capsule while the effect is on and the
  /// original pill when it is off. The capsule is a nominal 40dp tall, so the
  /// radius comes from [GlassRadii.capsule] and the ends stay perfect
  /// semicircles; a larger text scale grows the pill while the corners keep
  /// that radius.
  Widget _buildSearchItem(ThemeData theme) {
    final radius = GlassRadii.capsule(40);
    final shape = BorderRadius.all(Radius.circular(radius));
    void openSearch() => Get.toNamed('/settingsSearch');
    Widget content({required bool glass}) => ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 40),
      child: Center(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              size: 18,
              applyTextScaling: true,
              Icons.search,
              color: glass ? GlassTypography.iconColor(context) : null,
            ),
            Text(
              ' 搜索',
              style: glass
                  ? GlassTypography.primary(
                      context,
                      const TextStyle(height: 1),
                    )
                  : const TextStyle(height: 1),
              strutStyle: const StrutStyle(height: 1, leading: 0),
            ),
          ],
        ),
      ),
    );
    final materialPill = Material(
      color: theme.colorScheme.onInverseSurface,
      borderRadius: shape,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: openSearch,
        borderRadius: shape,
        child: content(glass: false),
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(
        left: 16,
        right: 16,
        bottom: 8,
      ),
      child: GlassSurface(
        borderRadius: radius,
        fallback: materialPill,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: openSearch,
            borderRadius: shape,
            child: content(glass: true),
          ),
        ),
      ),
    );
  }
}

/// The two steps of logging out, inside one card that grows out of the row.
///
/// The dialog flow asked for the accounts, closed, then asked to confirm in a
/// second card; here the confirm replaces the picker inside the same platter,
/// so the whole flow keeps one anchor and one morph.
class _LogoutPopover extends StatefulWidget {
  const _LogoutPopover({
    required this.close,
    required this.onRemove,
    required this.onLogout,
  });

  /// Dismisses the card.
  final VoidCallback close;

  /// Drops the accounts from this device, without touching the server.
  final Future<void> Function(Set<LoginAccount> accounts) onRemove;

  /// Signs the accounts out on the server, returning the ones that succeeded.
  final Future<Set<LoginAccount>> Function(Set<LoginAccount> accounts)
      onLogout;

  @override
  State<_LogoutPopover> createState() => _LogoutPopoverState();
}

class _LogoutPopoverState extends State<_LogoutPopover> {
  final Set<LoginAccount> _selected = {};
  bool _confirming = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (_confirming) {
      return GlassDialogBody(
        title: '提示',
        actions: [
          TextButton(
            onPressed: () => setState(() => _confirming = false),
            child: Text(
              '点错了',
              style: TextStyle(color: theme.colorScheme.outline),
            ),
          ),
          TextButton(
            onPressed: () {
              widget.close();
              widget.onRemove(Set.of(_selected));
            },
            child: Text(
              '仅登出',
              style: TextStyle(color: theme.colorScheme.error),
            ),
          ),
          TextButton(onPressed: _logout, child: const Text('确认')),
        ],
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text(
            "确认要退出以下账号登录吗\n\n${_selected.map((i) => i.mid).join('\n')}",
          ),
        ),
      );
    }
    return GlassDialogBody(
      title: '选择要登出的账号uid',
      actions: [
        TextButton(
          onPressed: widget.close,
          child: Text(
            '取消',
            style: TextStyle(color: theme.colorScheme.outline),
          ),
        ),
        // Nothing to confirm until an account is picked, so 确定 stays
        // disabled rather than disappearing.
        TextButton(
          onPressed: _selected.isEmpty
              ? null
              : () => setState(() => _confirming = true),
          child: const Text('确定'),
        ),
      ],
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 380),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final account in Accounts.account.values)
                SettingOverlayRow(
                  title: account.mid.toString(),
                  selected: _selected.contains(account),
                  onTap: () => setState(() {
                    if (!_selected.remove(account)) {
                      _selected.add(account);
                    }
                  }),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _logout() async {
    final accounts = Set<LoginAccount>.of(_selected);
    final loggedOut = await widget.onLogout(accounts);
    if (!mounted) return;
    if (loggedOut.isEmpty) {
      SmartDialog.showToast('所选账号均退出登录失败');
      return;
    }
    widget.close();
    await widget.onRemove(loggedOut);
    if (loggedOut.length != accounts.length) {
      final failed = accounts.difference(loggedOut);
      SmartDialog.showToast(
        '账号 ${failed.map((i) => i.mid).join(",")} 退出登录失败',
      );
    }
  }
}
