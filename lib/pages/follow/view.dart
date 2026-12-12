import 'package:PiliPlus/common/widgets/dialog/dialog.dart';
import 'package:PiliPlus/common/widgets/dialog/simple_dialog_option.dart';
import 'package:PiliPlus/common/widgets/glass_dialog.dart';
import 'package:PiliPlus/common/widgets/glass_extended_fab.dart';
import 'package:PiliPlus/common/widgets/glass_overlay.dart';
import 'package:PiliPlus/common/widgets/glass_popover_trigger.dart';
import 'package:PiliPlus/common/widgets/glass_popup_menu.dart';
import 'package:PiliPlus/common/widgets/loading_widget/loading_widget.dart';
import 'package:PiliPlus/common/widgets/scaffold/simple_scaffold.dart';
import 'package:PiliPlus/common/widgets/scroll_physics.dart' show tabBarView;
import 'package:PiliPlus/common/widgets/view_safe_area.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models/member/tags.dart';
import 'package:PiliPlus/pages/common/fab_mixin.dart';
import 'package:PiliPlus/pages/follow/child/child_controller.dart';
import 'package:PiliPlus/pages/follow/child/child_view.dart';
import 'package:PiliPlus/pages/follow/controller.dart';
import 'package:PiliPlus/pages/follow_tag_sort/view.dart';
import 'package:PiliPlus/pages/setting/widgets/glass_setting_popover.dart';
import 'package:PiliPlus/utils/bili_utils.dart';
import 'package:PiliPlus/utils/parse_int.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:PiliPlus/utils/request_utils.dart';
import 'package:PiliPlus/utils/utils.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class FollowPage extends StatefulWidget {
  const FollowPage({super.key});

  @override
  State<FollowPage> createState() => _FollowPageState();

  static void toFollowPage({dynamic mid, String? name}) {
    if (mid == null) return;
    Get.toNamed(
      '/follow',
      arguments: {
        'mid': safeToInt(mid),
        'name': name,
      },
    );
  }
}

class _FollowPageState extends State<FollowPage>
    with SingleTickerProviderStateMixin, BaseFabMixin, LazyFabMixin {
  final _tag = Utils.generateRandomString(8);
  late final FollowController _followController;

  @override
  void initState() {
    super.initState();
    _followController = Get.put(FollowController(_tag), tag: _tag);
  }

  @override
  bool onNotification(UserScrollNotification notification) {
    if (notification.metrics.axisDirection == .down) {
      return super.onNotification(notification);
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.viewPaddingOf(context);
    return SimpleScaffold(
      appBar: _buildAppBar,
      body: _followController.isOwner
          ? fabAnimWrapper(
              child: Obx(() => _buildBody(_followController.followState.value)),
            )
          : _childPage(),
      fab: _followController.isOwner
          ? SlideTransition(
              position: fabAnimation,
              child: Padding(
                padding: .only(
                  right: kFloatingActionButtonMargin + padding.right,
                  bottom: kFloatingActionButtonMargin + padding.bottom,
                ),
                child: GlassExtendedFab(
                  tooltip: '切换排序',
                  onPressed: _followController.toggleOrderType,
                  icon: Icons.format_list_bulleted,
                  label: Obx(
                    () => Text(_followController.orderType.value.title),
                  ),
                ),
              ),
            )
          : null,
    );
  }

  PreferredSizeWidget get _buildAppBar => AppBar(
    title: _followController.isOwner
        ? const Text('我的关注')
        : Obx(() {
            final name = _followController.name.value;
            if (name != null) return Text('$name的关注');
            return const SizedBox.shrink();
          }),
    actions: _followController.isOwner
        ? [
            GlassPopoverTrigger(
              onPressed: () => RequestUtils.createFavTag(
                context,
                _followController.onCreateFavTag,
              ),
              builder: (context, toggle) => IconButton(
                onPressed: toggle,
                icon: const Icon(Icons.add),
                tooltip: '新建分组',
              ),
              // The form grows out of the button that was pressed instead of
              // fading in over the page.
              contentBuilder: (context, close) =>
                  RequestUtils.buildFavTagPopover(
                    close,
                    _followController.onCreateFavTag,
                  ),
            ),
            IconButton(
              onPressed: () {
                if (_followController.followState.value is! Success) {
                  return;
                }
                Get.to(FollowTagSortPage(controller: _followController));
              },
              icon: const Icon(Icons.sort),
              tooltip: '分组排序',
            ),
            IconButton(
              onPressed: () => Get.toNamed(
                '/followSearch',
                arguments: {
                  'mid': _followController.mid,
                },
              ),
              icon: const Icon(Icons.search_outlined),
              tooltip: '搜索',
            ),
            GlassPopupMenuButton(
              icon: const Icon(Icons.more_vert),
              itemBuilder: (context) => [
                PopupMenuItem(
                  onTap: () => Get.toNamed('/blackListPage'),
                  child: const Row(
                    spacing: 10,
                    mainAxisSize: .min,
                    children: [
                      Icon(Icons.block, size: 19),
                      Text('黑名单管理'),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(width: 6),
          ]
        : null,
  );

  Widget _childPage([MemberTagItemModel? item]) => FollowChildPage(
    tag: _tag,
    controller: _followController,
    mid: _followController.mid,
    tagid: item?.tagid,
  );

  Widget _buildBody(LoadingState loadingState) {
    return switch (loadingState) {
      Loading() => m3eLoading,
      Success() => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ViewSafeArea(
            child: TabBar(
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              controller: _followController.tabController,
              tabs: List.generate(_followController.tabs.length, (index) {
                return Obx(() {
                  final item = _followController.tabs[index];
                  int? count = item.count;
                  if (BiliUtils.isCustomFollowTag(item.tagid)) {
                    // The group menu grows out of the tab it belongs to, and
                    // the rename form replaces it inside the same card.
                    return GlassPopoverTrigger(
                      width: 320,
                      onPressed: () => _onHandleTag(index, item),
                      builder: (context, toggle) => GestureDetector(
                        behavior: HitTestBehavior.translucent,
                        onLongPress: () {
                          Feedback.forLongPress(context);
                          toggle();
                        },
                        onSecondaryTap: PlatformUtils.isMobile
                            ? null
                            : toggle,
                        child: Tab(
                          child: Row(
                            children: [
                              Text(
                                '${item.name}${count != null ? '($count)' : ''} ',
                              ),
                              const Icon(Icons.menu, size: 18),
                            ],
                          ),
                        ),
                      ),
                      contentBuilder: (context, close) => _TagMenuCard(
                        item: item,
                        close: close,
                        onRename: (name) =>
                            _followController.onUpdateTag(item, name),
                        onDelete: () => _confirmDelTag(index, item),
                      ),
                    );
                  }
                  return Tab(
                    text: '${item.name}${count != null ? '($count)' : ''}',
                  );
                });
              }),
              onTap: (value) {
                if (!_followController.tabController!.indexIsChanging) {
                  final item = _followController.tabs[value];
                  // if (_isCustomTag(item.tagid)) {
                  //   _onHandleTag(value, item);
                  // }
                  try {
                    Get.find<FollowChildController>(
                      tag: '$_tag${item.tagid}',
                    ).animateToTop();
                  } catch (_) {}
                }
              },
            ),
          ),
          Expanded(
            child: tabBarView(
              controller: _followController.tabController,
              children: _followController.tabs.map(_childPage).toList(),
            ),
          ),
        ],
      ),
      Error() => _childPage(),
    };
  }

  /// Deletes a group after the usual confirmation.
  ///
  /// The confirmation is shown from the page rather than from the card's own
  /// context, which is gone by the time the card has closed.
  void _confirmDelTag(int index, MemberTagItemModel item) {
    showConfirmDialog(
      context: context,
      title: const Text('删除分组'),
      content: const Text('删除后，该分组下的用户依旧保留？'),
      onConfirm: () => _followController.onDelTag(index, item.tagid!),
    );
  }

  void _onHandleTag(int index, MemberTagItemModel item) {
    showGlassDialog(
      context: context,
      builder: (_) => GlassSimpleDialog(
        clipBehavior: Clip.hardEdge,
        contentPadding: const EdgeInsets.symmetric(vertical: 12),
        children: [
          DialogOption(
            onPressed: () async {
              Get.back();
              final tagName = await showGlassInputDialog(
                context: context,
                title: '编辑分组名称',
                initialValue: item.name,
                maxLength: 16,
                autofocus: true,
              );
              if (tagName != null && tagName.isNotEmpty) {
                _followController.onUpdateTag(item, tagName);
              }
            },
            child: const Text('修改名称', style: TextStyle(fontSize: 14)),
          ),
          DialogOption(
            onPressed: () {
              Get.back();
              _confirmDelTag(index, item);
            },
            child: const Text('删除分组', style: TextStyle(fontSize: 14)),
          ),
        ],
      ),
    );
  }
}

/// The long-press menu of a custom follow group, hosted by its own tab.
///
/// Renaming replaces the menu inside the same card instead of opening a
/// centered input dialog, so the form grows out of the tab the menu did; the
/// card is re-measured as it swaps, which is what makes the reshape read as
/// one surface rather than two.
class _TagMenuCard extends StatefulWidget {
  const _TagMenuCard({
    required this.item,
    required this.close,
    required this.onRename,
    required this.onDelete,
  });

  final MemberTagItemModel item;
  final VoidCallback close;
  final ValueChanged<String> onRename;
  final VoidCallback onDelete;

  @override
  State<_TagMenuCard> createState() => _TagMenuCardState();
}

class _TagMenuCardState extends State<_TagMenuCard> {
  bool _renaming = false;

  @override
  Widget build(BuildContext context) {
    if (_renaming) {
      return GlassTextInputPopover(
        title: '编辑分组名称',
        initialValue: widget.item.name,
        maxLength: 16,
        confirmText: '确定',
        close: widget.close,
        onConfirm: (value) {
          final name = value.trim();
          if (name.isEmpty) {
            SmartDialog.showToast('分组名称不能为空');
            return false;
          }
          if (name == widget.item.name) {
            SmartDialog.showToast('与原名称相同');
            return false;
          }
          widget.onRename(name);
          return true;
        },
      );
    }
    return GlassDialogBody(
      title: '分组管理',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SettingOverlayRow(
            title: '修改名称',
            icon: const Icon(Icons.drive_file_rename_outline),
            onTap: () => setState(() => _renaming = true),
          ),
          SettingOverlayRow(
            title: '删除分组',
            icon: const Icon(Icons.delete_outline),
            titleColor: Theme.of(context).colorScheme.error,
            onTap: () {
              widget.close();
              widget.onDelete();
            },
          ),
        ],
      ),
    );
  }
}
