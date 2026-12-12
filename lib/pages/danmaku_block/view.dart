import 'dart:async';

import 'package:PiliPlus/common/widgets/button/icon_button.dart';
import 'package:PiliPlus/common/widgets/dialog/dialog.dart';
import 'package:PiliPlus/common/widgets/glass_fab.dart';
import 'package:PiliPlus/common/widgets/glass_overlay.dart';
import 'package:PiliPlus/common/widgets/glass_popover_trigger.dart';
import 'package:PiliPlus/common/widgets/keep_alive_wrapper.dart';
import 'package:PiliPlus/common/widgets/loading_widget/loading_widget.dart';
import 'package:PiliPlus/common/widgets/scaffold/simple_scaffold.dart';
import 'package:PiliPlus/common/widgets/scroll_physics.dart' show tabBarView;
import 'package:PiliPlus/models/common/dm_block_type.dart';
import 'package:PiliPlus/models/user/danmaku_block.dart';
import 'package:PiliPlus/models/user/danmaku_rule.dart';
import 'package:PiliPlus/pages/danmaku_block/controller.dart';
import 'package:PiliPlus/pages/setting/widgets/glass_setting_popover.dart';
import 'package:PiliPlus/plugin/pl_player/controller.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:flutter/services.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class DanmakuBlockPage extends StatefulWidget {
  const DanmakuBlockPage({super.key});

  @override
  State<DanmakuBlockPage> createState() => _DanmakuBlockPageState();
}

class _DanmakuBlockPageState extends State<DanmakuBlockPage> {
  final DanmakuBlockController _controller = Get.put(DanmakuBlockController());
  late PlPlayerController plPlayerController;
  late EdgeInsets padding;

  @override
  void initState() {
    super.initState();
    plPlayerController = Get.arguments as PlPlayerController;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    padding = MediaQuery.viewPaddingOf(context);
  }

  @override
  void dispose() {
    final ruleFilter = RuleFilter.fromRuleTypeEntries(_controller.rules);
    plPlayerController.filters = ruleFilter;
    GStorage.localCache.put(LocalCacheKey.danmakuFilterRules, ruleFilter);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SimpleScaffold(
      appBar: AppBar(title: const Text('弹幕屏蔽')),
      body: Column(
        children: [
          TabBar(
            controller: _controller.tabController,
            tabs: DmBlockType.values
                .map(
                  (e) => Obx(
                    () => Tab(
                      text: '${e.label}(${_controller.rules[e.index].length})',
                    ),
                  ),
                )
                .toList(),
          ),
          Expanded(
            child: tabBarView(
              controller: _controller.tabController,
              children: DmBlockType.values
                  .map(
                    (e) => KeepAliveWrapper(
                      child: Obx(
                        () =>
                            tabViewBuilder(e.index, _controller.rules[e.index]),
                      ),
                    ),
                  )
                  .toList(),
            ),
          ),
        ],
      ),
      fab: Padding(
        padding: .only(
          right: kFloatingActionButtonMargin + padding.right,
          bottom: kFloatingActionButtonMargin + padding.bottom,
        ),
        child: GlassPopoverTrigger(
          onPressed: () => _showAddDialog(
            DmBlockType.values[_controller.tabController.index],
          ),
          builder: (context, toggle) => GlassFab(
            tooltip: '添加',
            onPressed: toggle,
            icon: const Icon(Icons.add),
          ),
          // The form grows out of the button that was pressed instead of
          // fading in over the page.
          contentBuilder: (context, close) => _buildAddPopover(
            DmBlockType.values[_controller.tabController.index],
            close: close,
          ),
        ),
      ),
    );
  }

  Widget tabViewBuilder(int tabIndex, List<SimpleRule> list) {
    if (list.isEmpty) {
      return scrollableError;
    }
    return ListView.builder(
      itemCount: list.length,
      padding: .only(bottom: padding.bottom + 100),
      itemBuilder: (context, itemIndex) {
        final SimpleRule item = list[itemIndex];
        final child = iconButton(
          iconSize: 20,
          tooltip: '删除',
          icon: const Icon(Icons.delete_outlined),
          onPressed: () => showConfirmDialog(
            context: context,
            title: const Text('确定删除该规则？'),
            onConfirm: () => _controller.danmakuFilterDel(
              tabIndex,
              itemIndex,
              item.id,
            ),
          ),
        );
        return ListTile(
          title: Text(
            item.filter,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          trailing: tabIndex == 2
              ? child
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    GlassPopoverTrigger(
                      onPressed: () => _showAddDialog(
                        DmBlockType.values[_controller.tabController.index],
                        initFilter: item.filter,
                        itemIndex: itemIndex,
                        itemId: item.id,
                      ),
                      builder: (context, toggle) => iconButton(
                        iconSize: 20,
                        tooltip: '编辑',
                        icon: const Icon(Icons.edit_outlined),
                        onPressed: toggle,
                      ),
                      // The form grows out of the button that was pressed
                      // instead of fading in over the page.
                      contentBuilder: (context, close) => _buildAddPopover(
                        DmBlockType.values[_controller.tabController.index],
                        close: close,
                        initFilter: item.filter,
                        itemIndex: itemIndex,
                        itemId: item.id,
                      ),
                    ),
                    child,
                  ],
                ),
        );
      },
    );
  }

  ({String hint, bool isUid}) _addFormInfo(DmBlockType type) =>
      switch (type) {
        DmBlockType.keyword => (
          hint: '输入过滤的关键词，其它类别请切换标签页后添加',
          isUid: false,
        ),
        DmBlockType.regex => (
          hint: '输入//之间的正则表达式，无需包含头尾的"/"',
          isUid: false,
        ),
        DmBlockType.uid => (hint: '输入用户UID', isUid: true),
      };

  Future<void> _showAddDialog(
    DmBlockType type, {
    String initFilter = '',
    int? itemIndex,
    int? itemId,
  }) async {
    assert((itemIndex == null) == (itemId == null));
    final (:hint, :isUid) = _addFormInfo(type);
    final filter = await showGlassInputDialog(
      context: context,
      title: '${itemId != null ? "编辑" : "添加新的"}${type.label}规则',
      description: hint,
      initialValue: initFilter,
      keyboardType: isUid ? TextInputType.number : null,
      inputFormatters: isUid
          ? [FilteringTextInputFormatter.digitsOnly]
          : null,
      onConfirm: (value) {
        if (value == initFilter) {
          SmartDialog.showToast(
            '输入内容${value.isEmpty ? "不能为空" : "与上次相同"}',
          );
          return false;
        }
        return true;
      },
    );
    if (filter == null) {
      return;
    }
    await _applyFilter(
      type,
      filter,
      itemIndex: itemIndex,
      itemId: itemId,
    );
  }

  /// The add/edit rule form as a card, for the button that grows it out of
  /// itself instead of fading a dialog in over the page.
  Widget _buildAddPopover(
    DmBlockType type, {
    required VoidCallback close,
    String initFilter = '',
    int? itemIndex,
    int? itemId,
  }) {
    assert((itemIndex == null) == (itemId == null));
    final (:hint, :isUid) = _addFormInfo(type);
    return GlassTextInputPopover(
      title: '${itemId != null ? "编辑" : "添加新的"}${type.label}规则',
      description: hint,
      initialValue: initFilter,
      close: close,
      keyboardType: isUid ? TextInputType.number : null,
      inputFormatters: isUid ? [FilteringTextInputFormatter.digitsOnly] : null,
      confirmText: '确定',
      onConfirm: (value) {
        if (value == initFilter) {
          SmartDialog.showToast(
            '输入内容${value.isEmpty ? "不能为空" : "与上次相同"}',
          );
          return false;
        }
        // The card closes right away and the rule lands behind it.
        unawaited(
          _applyFilter(
            type,
            value,
            itemIndex: itemIndex,
            itemId: itemId,
          ),
        );
        return true;
      },
    );
  }

  Future<void> _applyFilter(
    DmBlockType type,
    String filter, {
    int? itemIndex,
    int? itemId,
  }) async {
    if (itemId != null) {
      await _controller.danmakuFilterDel(
        type.index,
        itemIndex!,
        itemId,
      );
    }
    await _controller.danmakuFilterAdd(
      filter: filter,
      type: type.index,
    );
  }
}
