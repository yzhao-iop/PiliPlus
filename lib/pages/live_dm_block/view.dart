import 'package:PiliPlus/common/widgets/dialog/dialog.dart';
import 'package:PiliPlus/common/widgets/glass_fab.dart';
import 'package:PiliPlus/common/widgets/keep_alive_wrapper.dart';
import 'package:PiliPlus/common/widgets/scaffold/simple_scaffold.dart';
import 'package:PiliPlus/common/widgets/scroll_physics.dart' show tabBarView;
import 'package:PiliPlus/models_new/live/live_info_by_user/shield_user_list.dart';
import 'package:PiliPlus/pages/live_dm_block/controller.dart';
import 'package:PiliPlus/pages/search/widgets/search_text.dart';
import 'package:PiliPlus/utils/utils.dart';
import 'package:collection/collection.dart';
import 'package:flutter/services.dart' show FilteringTextInputFormatter;
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class LiveDmBlockPage extends StatefulWidget {
  const LiveDmBlockPage({super.key});

  @override
  State<LiveDmBlockPage> createState() => _LiveDmBlockPageState();
}

class _LiveDmBlockPageState extends State<LiveDmBlockPage> {
  final _controller = Get.put(
    LiveDmBlockController(),
    tag: Utils.generateRandomString(8),
  );
  late EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    padding = MediaQuery.viewPaddingOf(context);
    Widget tabBar = Obx(
      () => TabBar(
        controller: _controller.tabController,
        tabs: [
          Tab(text: '关键词 (${_controller.keywordList.length})'),
          Tab(text: '用户 (${_controller.shieldUserList.length})'),
        ],
      ),
    );

    Widget view = tabBarView(
      hitTestBehavior: .translucent,
      controller: _controller.tabController,
      children: [
        KeepAliveWrapper(
          child: Obx(
            () => _buildList(_controller.keywordList, isUser: false),
          ),
        ),
        KeepAliveWrapper(
          child: Obx(
            () => _buildList(_controller.shieldUserList, isUser: true),
          ),
        ),
      ],
    );

    return SimpleScaffold(
      appBar: AppBar(title: const Text('弹幕屏蔽')),
      body: Padding(
        padding: .only(left: padding.left, right: padding.right),
        child: Column(
          children: [
            tabBar,
            Expanded(child: view),
          ],
        ),
      ),
      fab: Padding(
        padding: .only(
          right: kFloatingActionButtonMargin + padding.right,
          bottom: kFloatingActionButtonMargin + padding.bottom,
        ),
        child: GlassFab(
          tooltip: '添加',
          onPressed: _addShieldKeyword,
          icon: const Icon(Icons.add),
        ),
      ),
    );
  }

  Widget _buildList(List list, {required bool isUser}) {
    final theme = Theme.of(context);
    if (list.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            isUser ? '暂无直播间屏蔽用户\n点击弹幕中的用户名可快速屏蔽或拉黑' : '暂无屏蔽关键词\n点击右下角按钮添加',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              height: 1.6,
              color: theme.colorScheme.outline,
            ),
          ),
        ),
      );
    }
    return SingleChildScrollView(
      padding: EdgeInsets.only(
        top: 12,
        left: 12,
        right: 12,
        bottom: padding.bottom + 100,
      ),
      child: Column(
        crossAxisAlignment: .start,
        children: [
          if (isUser)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(
                '点击直播间弹幕中的用户名可快速屏蔽或拉黑',
                style: TextStyle(
                  fontSize: 12,
                  color: theme.colorScheme.outline,
                ),
              ),
            ),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: list.mapIndexed(
              (i, e) {
                final user = e is ShieldUserList ? e : null;
                return SearchText(
                  text: user == null
                      ? e as String
                      : '${user.uname}（${user.uid}）',
                  onTap: (value) => showConfirmDialog(
                    context: context,
                    title: Text(
                      user == null ? '确定删除该关键词？' : '确定取消屏蔽该用户？',
                    ),
                    onConfirm: () => _controller.onRemove(i, e),
                  ),
                );
              },
            ).toList(),
          ),
        ],
      ),
    );
  }

  void _addShieldKeyword() {
    bool isKeyword = _controller.tabController.index == 0;
    String value = '';
    showConfirmDialog(
      context: context,
      title: Text(isKeyword ? '添加屏蔽关键词' : '屏蔽用户'),
      content: TextFormField(
        autofocus: true,
        initialValue: value,
        onChanged: (val) => value = val,
        decoration: InputDecoration(
          hintText: isKeyword ? '输入弹幕关键词' : '输入 UID',
        ),
        keyboardType: isKeyword ? null : TextInputType.number,
        inputFormatters: isKeyword
            ? null
            : [FilteringTextInputFormatter.digitsOnly],
        onFieldSubmitted: (val) {
          value = val;
        },
      ),
      onConfirm: () {
        final trimmed = value.trim();
        if (trimmed.isNotEmpty) {
          _controller.addShieldKeyword(isKeyword, trimmed);
        }
      },
    );
  }
}
