import 'package:PiliPlus/common/widgets/custom_icon.dart';
import 'package:PiliPlus/common/widgets/glass_dialog.dart';
import 'package:PiliPlus/common/widgets/glass_overlay.dart';
import 'package:PiliPlus/common/widgets/glass_surface.dart';
import 'package:PiliPlus/common/widgets/stateful_builder.dart';
import 'package:PiliPlus/models/common/account_type.dart';
import 'package:PiliPlus/pages/setting/models/model.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/accounts/account.dart';
import 'package:PiliPlus/utils/accounts/api_type.dart';
import 'package:PiliPlus/utils/login_utils.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart' hide StatefulBuilder;

List<SettingsModel> get privacySettings => [
  NormalModel(
    onTap: (context, setState) => Get.toNamed('/blackListPage'),
    title: '黑名单管理',
    subtitle: '已拉黑用户',
    leading: const Icon(Icons.block),
  ),
  const NormalModel(
    title: 'buvid设置',
    leading: Icon(CustomIcons.identifier_circle),
    onTap: _showBuvidDialog,
    popoverBuilder: _buvidPopoverBuilder,
  ),
  NormalModel(
    onTap: (context, setState) {
      showGlassDialog(
        context: context,
        builder: (context) => GlassAdaptive(
          material: (context) => GlassAlertDialog(
            title: const Text('账号模式详情'),
            content: SelectionArea(
              child: SingleChildScrollView(
                child: _getAccountDetail(context),
              ),
            ),
            actions: [
              TextButton(
                onPressed: Get.back,
                child: const Text('确认'),
              ),
            ],
          ),
          glass: (context) => GlassAlertDialog(
            constraints: const BoxConstraints.tightFor(
              width: GlassOverlayMetrics.popoverWidth,
            ),
            contentPadding: EdgeInsets.zero,
            content: GlassDialogBody(
              title: '账号模式详情',
              onConfirm: Get.back,
              confirmText: '确认',
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 420),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: SelectionArea(child: _getAccountDetail(context)),
                ),
              ),
            ),
          ),
        ),
      );
    },
    leading: const Icon(Icons.flag_outlined),
    title: '了解账号模式',
    subtitle: '查看各个账号模式作用的API列表',
    popoverBuilder: _accountModePopoverBuilder,
  ),
];

Widget _getAccountDetail(BuildContext context) {
  final children = <Widget>[];
  final theme = TextTheme.of(context);
  for (final i in AccountType.values) {
    final url = ApiType.apiTypeSet[i];
    if (url == null) continue;

    children
      ..add(Center(child: Text(i.title, style: theme.titleMedium)))
      ..add(Text(url.join('\n')));
  }
  return Column(
    spacing: 8,
    mainAxisSize: .min,
    crossAxisAlignment: .start,
    children: children,
  );
}

Widget _accountModePopoverBuilder(
  BuildContext context,
  VoidCallback close,
  VoidCallback setState,
) {
  return GlassDialogBody(
    title: '账号模式详情',
    onConfirm: close,
    confirmText: '确认',
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 420),
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: SelectionArea(child: _getAccountDetail(context)),
      ),
    ),
  );
}

Widget _buvidPopoverBuilder(
  BuildContext context,
  VoidCallback close,
  VoidCallback setState,
) => _BuvidPopoverBody(close: close);

class _BuvidPopoverBody extends StatefulWidget {
  const _BuvidPopoverBody({required this.close});

  final VoidCallback close;

  @override
  State<_BuvidPopoverBody> createState() => _BuvidPopoverBodyState();
}

class _BuvidPopoverBodyState extends State<_BuvidPopoverBody> {
  static final _filter = [
    FilteringTextInputFormatter.allow(
      RegExp(r"[a-z\d\-_]+", caseSensitive: false),
    ),
  ];

  late final List<(Account, TextEditingController)> _controllers = [
    (
      AnonymousAccount(),
      TextEditingController(text: AnonymousAccount().buvid),
    ),
    ...Accounts.account.values.map(
      (i) => (i, TextEditingController(text: i.buvid)),
    ),
  ];

  @override
  void dispose() {
    for (var (_, ctr) in _controllers) {
      ctr.dispose();
    }
    super.dispose();
  }

  void _apply() {
    for (var (account, ctr) in _controllers) {
      if (ctr.text case final text when text.isNotEmpty) {
        account.buvid = text;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return GlassDialogBody(
      title: 'buvid',
      onCancel: widget.close,
      onConfirm: () {
        widget.close();
        _apply();
      },
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 420),
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(
            spacing: 12,
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var (account, ctr) in _controllers)
                GlassTextField(
                  controller: ctr,
                  labelText: 'mid: ${account.mid}',
                  inputFormatters: _filter,
                  suffixIcon: IconButton(
                    onPressed: () => ctr.text = LoginUtils.generateBuvid(),
                    iconSize: 20,
                    tooltip: '随机',
                    icon: const Icon(Icons.casino_outlined),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

void _showBuvidDialog(BuildContext context, VoidCallback setState) {
  final filter = [
    FilteringTextInputFormatter.allow(
      RegExp(r"[a-z\d\-_]+", caseSensitive: false),
    ),
  ];
  final controllers = [
    (
      AnonymousAccount(),
      TextEditingController(text: AnonymousAccount().buvid),
    ),
    ...Accounts.account.values.map(
      (i) => (i, TextEditingController(text: i.buvid)),
    ),
  ];
  showGlassDialog<bool>(
    context: context,
    builder: (context) {
      final theme = Theme.of(context);

      void apply() {
        for (var (account, ctr) in controllers) {
          if (ctr.text case final text when text.isNotEmpty) {
            account.buvid = text;
          }
        }
      }

      return StatefulBuilder(
        onDispose: () {
          for (var (_, ctr) in controllers) {
            ctr.dispose();
          }
          controllers.clear();
        },
        builder: (context, _) => GlassAdaptive(
          material: (context) => GlassAlertDialog(
            title: const Text('buvid'),
            content: SingleChildScrollView(
              child: Column(
                spacing: 8,
                mainAxisSize: .min,
                children: controllers
                    .map(
                      (i) => TextField(
                        controller: i.$2,
                        decoration: InputDecoration(
                          isDense: true,
                          labelText: 'mid: ${i.$1.mid}',
                          labelStyle: theme.textTheme.titleMedium,
                          suffixIcon: IconButton(
                            onPressed: () =>
                                i.$2.text = LoginUtils.generateBuvid(),
                            iconSize: 24,
                            tooltip: '随机',
                            icon: const Icon(Icons.casino_outlined),
                          ),
                        ),
                        inputFormatters: filter,
                      ),
                    )
                    .toList(),
              ),
            ),
            actions: [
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
                  apply();
                },
                child: const Text('确定'),
              ),
            ],
          ),
          glass: (context) => GlassAlertDialog(
            constraints: const BoxConstraints.tightFor(
              width: GlassOverlayMetrics.popoverWidth,
            ),
            contentPadding: EdgeInsets.zero,
            content: GlassDialogBody(
              title: 'buvid',
              onCancel: Get.back,
              onConfirm: () {
                Get.back();
                apply();
              },
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 420),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Column(
                    spacing: 12,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (var (account, ctr) in controllers)
                        GlassTextField(
                          controller: ctr,
                          labelText: 'mid: ${account.mid}',
                          inputFormatters: filter,
                          suffixIcon: IconButton(
                            onPressed: () =>
                                ctr.text = LoginUtils.generateBuvid(),
                            iconSize: 20,
                            tooltip: '随机',
                            icon: const Icon(Icons.casino_outlined),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}
