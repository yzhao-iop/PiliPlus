import 'dart:math';

import 'package:PiliPlus/common/assets.dart';
import 'package:PiliPlus/common/style.dart';
import 'package:PiliPlus/common/widgets/custom_icon.dart';
import 'package:PiliPlus/common/widgets/dialog/dialog.dart';
import 'package:PiliPlus/common/widgets/dialog/report.dart';
import 'package:PiliPlus/common/widgets/glass_bottom_sheet.dart';
import 'package:PiliPlus/common/widgets/glass_context_menu.dart';
import 'package:PiliPlus/common/widgets/glass_dialog.dart';
import 'package:PiliPlus/common/widgets/glass_overlay.dart';
import 'package:PiliPlus/common/widgets/glass_surface.dart';
import 'package:PiliPlus/common/widgets/glass_typography.dart';
import 'package:PiliPlus/common/widgets/pendant_avatar.dart';
import 'package:PiliPlus/common/widgets/translucent_row.dart';
import 'package:PiliPlus/http/constants.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/reply.dart';
import 'package:PiliPlus/http/user.dart';
import 'package:PiliPlus/http/video.dart';
import 'package:PiliPlus/models/dynamics/result.dart';
import 'package:PiliPlus/pages/dynamics/controller.dart';
import 'package:PiliPlus/pages/save_panel/view.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/ban_word_utils.dart';
import 'package:PiliPlus/utils/bili_utils.dart';
import 'package:PiliPlus/utils/color_utils.dart';
import 'package:PiliPlus/utils/date_utils.dart';
import 'package:PiliPlus/utils/extension/num_ext.dart';
import 'package:PiliPlus/utils/extension/theme_ext.dart';
import 'package:PiliPlus/utils/feed_back.dart';
import 'package:PiliPlus/utils/image_utils.dart';
import 'package:PiliPlus/utils/page_utils.dart';
import 'package:PiliPlus/utils/request_utils.dart';
import 'package:PiliPlus/utils/share_utils.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:cached_network_image_ce/cached_network_image.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:material_ui/material_ui.dart';

class AuthorPanel extends StatelessWidget {
  final DynamicItemModel item;
  final bool isSave;
  final bool isDetail;
  final ValueChanged<Object>? onRemove;
  final void Function(bool isTop, Object dynId)? onSetTop;
  final VoidCallback? onBlock;
  final Future<LoadingState> Function(bool isPrivate, Object dynId)?
  onSetPubSetting;
  final VoidCallback? onEdit;
  final ValueChanged<int>? onSetReplySubject;

  const AuthorPanel({
    super.key,
    required this.item,
    this.isDetail = false,
    this.onRemove,
    this.isSave = false,
    this.onSetTop,
    this.onBlock,
    this.onSetPubSetting,
    this.onEdit,
    this.onSetReplySubject,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final moduleAuthor = item.modules.moduleAuthor!;
    final pubTime = moduleAuthor.pubTs != null
        ? isSave
              ? DateFormatUtils.format(
                  moduleAuthor.pubTs,
                  format: DateFormatUtils.longFormatDs,
                )
              : DateFormatUtils.dateFormat(moduleAuthor.pubTs)
        : moduleAuthor.pubTime;
    Widget? pubTs;
    if (pubTime != null) {
      pubTs = Text(
        '$pubTime${moduleAuthor.pubAction != null ? ' ${moduleAuthor.pubAction}' : ''}',
        style: TextStyle(
          color: theme.colorScheme.outline,
          fontSize: theme.textTheme.labelSmall!.fontSize,
        ),
      );
      if (moduleAuthor.badgeText case final badgeText?) {
        pubTs = Row(
          mainAxisSize: .min,
          spacing: 5,
          children: [
            pubTs,
            Text(
              badgeText,
              style: TextStyle(
                color: theme.colorScheme.secondary,
                fontSize: theme.textTheme.labelSmall!.fontSize,
              ),
            ),
          ],
        );
      }
    }
    final children = [
      PendantAvatar(
        size: 40,
        moduleAuthor.face,
        pendantImage: moduleAuthor.pendant?.image,
      ),
      Flexible(
        child: Column(
          crossAxisAlignment: .start,
          children: [
            Text(
              moduleAuthor.name!,
              maxLines: 1,
              overflow: .ellipsis,
              style: TextStyle(
                color:
                    moduleAuthor.vip != null &&
                        moduleAuthor.vip!.status > 0 &&
                        moduleAuthor.vip!.type == 2
                    ? theme.colorScheme.vipColor
                    : theme.colorScheme.onSurface,
                fontSize: theme.textTheme.titleSmall!.fontSize,
              ),
            ),
            ?pubTs,
          ],
        ),
      ),
    ];
    Widget header;
    if (moduleAuthor.type == 'AUTHOR_TYPE_NORMAL') {
      header = GestureDetector(
        onTap: () => {
          feedBack(),
          Get.toNamed('/member?mid=${moduleAuthor.mid}'),
        },
        child: TranslucentRow(
          spacing: 10,
          extraWidth: 50,
          children: children,
        ),
      );
    } else {
      header = Row(spacing: 10, children: children);
    }
    Widget? moreBtn = isSave
        ? null
        : ValueListenableBuilder<int>(
            valueListenable: GlassEffect.activeRevision,
            builder: (_, _, _) {
              if (!GlassEffect.isActive) {
                return SizedBox(
                  width: 32,
                  height: 32,
                  child: IconButton(
                    tooltip: '更多',
                    style: const ButtonStyle(
                      padding: WidgetStatePropertyAll(EdgeInsets.zero),
                    ),
                    onPressed: () => morePanel(context),
                    icon: const Icon(Icons.more_vert_outlined, size: 18),
                  ),
                );
              }
              // The menu every other three-dot in the app opens, morphed out
              // of the button. Unlike the platter it scrolls, so this card's
              // longer menu still fits on screen.
              return _AuthorGlassMenu(
                items: _glassItems(context),
                trigger: SizedBox(
                  width: 32,
                  height: 32,
                  child: ColoredBox(
                    color: Colors.transparent,
                    child: Center(
                      child: Icon(
                        Icons.more_vert_outlined,
                        size: 18,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              );
            },
          );
    final moduleTagText = !isDetail ? item.modules.moduleTag?.text : null;
    if (moduleTagText != null) {
      header = Row(
        children: [
          Expanded(child: header),
          Container(
            padding: const .symmetric(horizontal: 4, vertical: 2),
            decoration: BoxDecoration(
              borderRadius: const .all(.circular(4)),
              border: .all(width: 1.25, color: theme.colorScheme.primary),
            ),
            child: Text(
              moduleTagText,
              style: TextStyle(
                height: 1,
                fontSize: 12,
                color: theme.colorScheme.primary,
              ),
              strutStyle: const StrutStyle(height: 1, leading: 0, fontSize: 12),
            ),
          ),
          ?moreBtn,
        ],
      );
    } else if (moduleAuthor.decorate != null) {
      const height = 32.0;
      header = Stack(
        clipBehavior: .none,
        children: [
          Positioned(
            top: 0,
            right: 0,
            bottom: 0,
            child: Center(
              child: CachedNetworkImage(
                height: height,
                memCacheHeight: height.cacheSize(context),
                imageUrl: ImageUtils.safeThumbnailUrl(
                  moduleAuthor.decorate!.cardUrl,
                ),
                placeholder: (_, _) => const SizedBox.shrink(),
              ),
            ),
          ),
          if (moduleAuthor.decorate!.fan?.numStr?.isNotEmpty == true)
            Positioned(
              top: 0,
              bottom: 0,
              right: height,
              child: Center(
                child: Text(
                  moduleAuthor.decorate!.fan!.numStr!.toString(),
                  style: TextStyle(
                    height: 1,
                    fontSize: 11,
                    fontFamily: Assets.digitalNum,
                    color: ColourUtils.parseColor(
                      moduleAuthor.decorate!.fan!.color!,
                    ),
                  ),
                ),
              ),
            ),
          Padding(
            padding: const .only(right: 80),
            child: header,
          ),
        ],
      );
      if (moreBtn != null) {
        header = Row(
          children: [
            Expanded(child: header),
            moreBtn,
          ],
        );
      }
    } else if (moreBtn != null) {
      header = Row(
        children: [
          Expanded(child: header),
          moreBtn,
        ],
      );
    }
    return header;
  }

  /// Opens the card's more menu at [anchor], for the long press that opens it
  /// from the finger.
  ///
  /// With the glass effect on this is the anchored platter the reply list uses;
  /// with it off the Material sheet stays exactly as it was. The three-dot
  /// does not come through here: it is a [GlassMenu] trigger, so the menu
  /// scrolls and stays on screen however many rows it has.
  void morePanel(BuildContext context, [Rect? anchor]) {
    final target = anchor ?? contextMenuRectOf(context);
    final items = _moreItems(context, () => target);
    if (GlassEffect.isActive) {
      showAppContextMenu(context: context, targetRect: target, items: items);
      return;
    }
    _moreSheet(context, items);
  }

  /// The Material sheet, kept as the glass-off appearance of [morePanel].
  void _moreSheet(BuildContext context, List<AppContextMenuItem> items) {
    final theme = Theme.of(context);
    showGlassModalBottomSheet(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      constraints: BoxConstraints(
        maxWidth: min(640, MediaQuery.shortestSideOf(context)),
      ),
      builder: (context1) {
        return Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.viewPaddingOf(context1).bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              InkWell(
                onTap: Get.back,
                borderRadius: Style.bottomSheetRadius,
                child: SizedBox(
                  height: 35,
                  child: Center(
                    child: Container(
                      width: 32,
                      height: 3,
                      decoration: BoxDecoration(
                        color: theme.colorScheme.outline,
                        borderRadius: const .all(.circular(1.5)),
                      ),
                    ),
                  ),
                ),
              ),
              for (final menuItem in items)
                GlassMenuRow(
                  title: menuItem.label,
                  icon: menuItem.icon,
                  enabled: menuItem.enabled,
                  titleColor: menuItem.isDestructive
                      ? theme.colorScheme.error
                      : null,
                  iconColor: menuItem.isDestructive
                      ? theme.colorScheme.error
                      : null,
                  onTap: () {
                    Get.back();
                    menuItem.onPressed?.call();
                  },
                ),
              const Divider(thickness: 0.1, height: 1),
              ListTile(
                onTap: Get.back,
                minLeadingWidth: 0,
                dense: true,
                title: Text(
                  '取消',
                  style: TextStyle(color: theme.colorScheme.outline),
                  textAlign: TextAlign.center,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  /// The rows of [morePanel], shared by the platter, the sheet and the
  /// three-dot's menu.
  ///
  /// [anchor] is read when a row that opens a submenu is tapped, not when the
  /// list is built: the menu has grown out of that place, and the panel may
  /// have scrolled since this list was built.
  List<AppContextMenuItem> _moreItems(
    BuildContext context,
    Rect Function() anchor,
  ) {
    String? bvid;
    try {
      String? getBvid(String? type, DynamicMajorModel? major) => switch (type) {
        'DYNAMIC_TYPE_AV' => major?.archive?.bvid,
        'DYNAMIC_TYPE_UGC_SEASON' => major?.ugcSeason?.bvid,
        _ => null,
      };
      bvid = getBvid(item.type, item.modules.moduleDynamic?.major);
      if (bvid == null && item.orig != null) {
        bvid = getBvid(
          item.orig!.type,
          item.orig!.modules.moduleDynamic?.major,
        );
      }
    } catch (_) {}
    // Built during build for the three-dot's menu, so it must not throw on a
    // card without a basic block; the rows that need one keep their `!`.
    final commentType = item.basic?.commentType;
    final moduleAuthor = item.modules.moduleAuthor!;

    return [
      if (bvid != null)
        AppContextMenuItem(
          '稍后再看',
          icon: Icons.watch_later_outlined,
          onPressed: () => UserHttp.toViewLater(bvid: bvid),
        ),
      AppContextMenuItem(
        '保存动态',
        icon: Icons.save_alt,
        onPressed: () => SavePanel.toSavePanel(item: item),
      ),
      AppContextMenuItem(
        '分享动态',
        icon: Icons.share_outlined,
        onPressed: () => ShareUtils.shareText(
          '${HttpString.opusBaseUrl}/${item.idStr}',
        ),
      ),
      if (BiliUtils.isDynOrArticle(commentType) &&
          item.modules.moduleDynamic?.major?.blocked == null)
        AppContextMenuItem(
          '分享至消息',
          icon: Icons.forward_to_inbox,
          onPressed: () {
            try {
              final isDyn = commentType == 17;
              final id = isDyn ? item.idStr : item.basic!.ridStr!;
              final source = switch (commentType) {
                11 => 2,
                12 => 6,
                17 => 11,
                _ => throw UnsupportedError(commentType.toString()),
              };
              final moduleDynamic = item.modules.moduleDynamic!;
              final title =
                  moduleDynamic.desc?.text ??
                  moduleDynamic.major!.opus!.summary!.text!;
              final thumb = isDyn
                  ? moduleAuthor.face
                  : moduleDynamic.major?.opus?.pics?.firstOrNull?.url;
              PageUtils.pmShare(
                context,
                content: {
                  "id": id,
                  "title": title,
                  "headline": "",
                  "source": source,
                  if (thumb?.isNotEmpty == true) "thumb": thumb,
                  "author": moduleAuthor.name,
                  "author_id": moduleAuthor.mid.toString(),
                },
              );
            } catch (e) {
              SmartDialog.showToast(e.toString());
            }
          },
        ),
      AppContextMenuItem(
        '临时屏蔽：${moduleAuthor.name}',
        icon: Icons.visibility_off_outlined,
        onPressed: () {
          onBlock?.call();
          try {
            Get.find<DynamicsController>().tempBannedList.add(
              moduleAuthor.mid!,
            );
            SmartDialog.showToast(
              '已临时屏蔽${moduleAuthor.name}(${moduleAuthor.mid!})，重启恢复',
            );
          } catch (_) {}
        },
      ),
      AppContextMenuItem(
        '屏蔽关键词',
        icon: Icons.filter_alt_off_outlined,
        onPressed: () => BanWordUtils.showShortcut(
          context: context,
          scope: '动态关键词过滤',
          append: BanWordUtils.appendForDyn,
        ),
      ),
      if (kDebugMode || moduleAuthor.mid == Accounts.main.mid) ...[
        AppContextMenuItem(
          '检查动态',
          icon: CustomIcons.shield_published,
          onPressed: () => RequestUtils.checkCreatedDyn(
            id: item.idStr,
            isManual: true,
          ),
        ),
        if (onSetTop != null)
          AppContextMenuItem(
            '${moduleAuthor.isTop == true ? '取消' : ''}置顶',
            icon: Icons.vertical_align_top,
            onPressed: () => onSetTop!(moduleAuthor.isTop ?? false, item.idStr),
          ),
        if (onSetReplySubject != null)
          AppContextMenuItem(
            '互动设置',
            icon: Icons.mark_unread_chat_alt_outlined,
            onPressed: () async {
              final res = await ReplyHttp.replyInteraction(
                oid: item.basic!.commentIdStr!,
                type: commentType!,
              );
              if (res case Success(:final response)) {
                if (context.mounted) {
                  final selection = response.upReplySelection;
                  final enableSelection = selection.status == 1;

                  final reply = response.upReply;
                  final enableReply = reply.status == 1;

                  showAnchoredMenuOr(
                    context: context,
                    targetRect: anchor(),
                    items: [
                      AppContextMenuItem(
                        '${enableSelection ? '停止' : '开启'}评论精选',
                        enabled: selection.canModify,
                        onPressed: () =>
                            onSetReplySubject!(enableSelection ? 2 : 1),
                      ),
                      AppContextMenuItem(
                        '${enableReply ? '关闭' : '恢复'}评论',
                        enabled: reply.canModify,
                        onPressed: () =>
                            onSetReplySubject!(enableReply ? 3 : 4),
                      ),
                    ],
                    fallback: () => showGlassDialog(
                      context: context,
                      builder: (context) => GlassAdaptive(
                        material: (context) => GlassSimpleDialog(
                          clipBehavior: .hardEdge,
                          contentPadding: const .symmetric(vertical: 12),
                          children: [
                            ListTile(
                              dense: true,
                              enabled: selection.canModify,
                              title: Text(
                                '${enableSelection ? '停止' : '开启'}评论精选',
                                style: const TextStyle(fontSize: 14),
                              ),
                              onTap: () {
                                Get.back();
                                onSetReplySubject!(enableSelection ? 2 : 1);
                              },
                            ),
                            ListTile(
                              dense: true,
                              enabled: reply.canModify,
                              title: Text(
                                '${enableReply ? '关闭' : '恢复'}评论',
                                style: const TextStyle(fontSize: 14),
                              ),
                              onTap: () {
                                Get.back();
                                onSetReplySubject!(enableReply ? 3 : 4);
                              },
                            ),
                          ],
                        ),
                        glass: (context) => GlassSimpleDialog(
                          clipBehavior: .hardEdge,
                          contentPadding: const .symmetric(vertical: 8),
                          children: [
                            SettingOverlayRow(
                              title: '${enableSelection ? '停止' : '开启'}评论精选',
                              enabled: selection.canModify,
                              onTap: () {
                                Get.back();
                                onSetReplySubject!(enableSelection ? 2 : 1);
                              },
                            ),
                            SettingOverlayRow(
                              title: '${enableReply ? '关闭' : '恢复'}评论',
                              enabled: reply.canModify,
                              onTap: () {
                                Get.back();
                                onSetReplySubject!(enableReply ? 3 : 4);
                              },
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }
              } else {
                res.toast();
              }
            },
          ),
        if (onSetPubSetting != null)
          AppContextMenuItem(
            '可见范围',
            icon: Icons.visibility,
            onPressed: () {
              final isPrivate = moduleAuthor.badgeText != null;
              Future<void> apply() async {
                if ((await onSetPubSetting!(isPrivate, item.idStr)).isSuccess) {
                  if (context.mounted) {
                    (context as Element).markNeedsBuild();
                  }
                }
              }

              showAnchoredMenuOr(
                context: context,
                targetRect: anchor(),
                items: [
                  AppContextMenuItem(
                    '所有用户可见',
                    enabled: isPrivate,
                    onPressed: apply,
                  ),
                  AppContextMenuItem(
                    '仅自己可见',
                    enabled: !isPrivate,
                    onPressed: apply,
                  ),
                ],
                fallback: () => showGlassDialog(
                  context: context,
                  builder: (context) => GlassAdaptive(
                    material: (context) => GlassSimpleDialog(
                      clipBehavior: Clip.hardEdge,
                      contentPadding: const .symmetric(vertical: 12),
                      children: [
                        ListTile(
                          dense: true,
                          enabled: isPrivate,
                          title: const Text(
                            '所有用户可见',
                            style: TextStyle(fontSize: 14),
                          ),
                          onTap: () {
                            Get.back();
                            apply();
                          },
                        ),
                        ListTile(
                          dense: true,
                          enabled: !isPrivate,
                          title: const Text(
                            '仅自己可见',
                            style: TextStyle(fontSize: 14),
                          ),
                          onTap: () {
                            Get.back();
                            apply();
                          },
                        ),
                      ],
                    ),
                    glass: (context) => GlassSimpleDialog(
                      clipBehavior: Clip.hardEdge,
                      contentPadding: const .symmetric(vertical: 8),
                      children: [
                        SettingOverlayRow(
                          title: '所有用户可见',
                          enabled: isPrivate,
                          onTap: () {
                            Get.back();
                            apply();
                          },
                        ),
                        SettingOverlayRow(
                          title: '仅自己可见',
                          enabled: !isPrivate,
                          onTap: () {
                            Get.back();
                            apply();
                          },
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        if (onEdit != null)
          AppContextMenuItem(
            '编辑动态',
            icon: Icons.edit_note,
            onPressed: onEdit!,
          ),
        if (onRemove != null)
          AppContextMenuItem(
            '删除',
            icon: Icons.delete_outline,
            isDestructive: true,
            onPressed: () => showConfirmDialog(
              context: context,
              title: const Text('确定删除该动态?'),
              onConfirm: () => onRemove!(item.idStr),
            ),
          ),
      ],
      if (!Accounts.main.isLogin)
        AppContextMenuItem(
          '屏蔽',
          icon: Icons.error_outline_outlined,
          isDestructive: true,
          onPressed: () {
            Pref.setBlackMid(moduleAuthor.mid!);
            SmartDialog.showToast('屏蔽成功');
          },
        )
      else
        AppContextMenuItem(
          '举报',
          icon: Icons.error_outline_outlined,
          isDestructive: true,
          onPressed: () => autoWrapReportDialog(
            context,
            mid: () => moduleAuthor.mid!,
            ReportOptions.dynamicReport,
            (reasonType, reasonDesc, banUid) {
              if (banUid) {
                VideoHttp.relationMod(
                  mid: moduleAuthor.mid!,
                  act: 5,
                  reSrc: 11,
                );
              }
              return UserHttp.dynamicReport(
                mid: moduleAuthor.mid!,
                dynId: item.idStr,
                reasonType: reasonType,
                reasonDesc: reasonDesc,
              );
            },
          ),
        ),
    ];
  }

  /// The same rows as [GlassMenu] items, for the three-dot's trigger.
  List<GlassMenuItem> _glassItems(BuildContext context) {
    final labelStyle = GlassTypography.primary(
      context,
      const TextStyle(fontSize: GlassOverlayMetrics.titleSize),
    );
    return [
      for (final item in _moreItems(context, () => contextMenuRectOf(context)))
        GlassMenuItem(
          title: item.label,
          icon: item.icon == null
              ? null
              : Icon(item.icon, size: GlassOverlayMetrics.iconSize),
          isDestructive: item.isDestructive,
          isSelected: item.isSelected,
          enabled: item.enabled && item.onPressed != null,
          height: GlassOverlayMetrics.rowHeight,
          titleStyle: labelStyle,
          onTap: item.onPressed ?? () {},
        ),
    ];
  }
}

/// The author card's three-dot menu with a route pop entry, so system back
/// closes the open menu instead of popping the page underneath.
class _AuthorGlassMenu extends StatefulWidget {
  const _AuthorGlassMenu({required this.items, required this.trigger});

  final List<GlassMenuItem> items;
  final Widget trigger;

  @override
  State<_AuthorGlassMenu> createState() => _AuthorGlassMenuState();
}

class _AuthorGlassMenuState extends State<_AuthorGlassMenu>
    implements PopEntry<Object> {
  final _menuController = GlassMenuController();
  ModalRoute<dynamic>? _route;
  Widget? _cachedBuild;

  @override
  late final ValueNotifier<bool> canPopNotifier = ValueNotifier<bool>(true);

  @override
  void didUpdateWidget(_AuthorGlassMenu oldWidget) {
    super.didUpdateWidget(oldWidget);
    _cachedBuild = null;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (!identical(route, _route)) {
      _cachedBuild = null;
      _route?.unregisterPopEntry(this);
      _route = route?..registerPopEntry(this);
    }
  }

  @override
  void onPopInvoked(bool didPop) {
    if (!didPop) _menuController.close();
  }

  @override
  void onPopInvokedWithResult(bool didPop, Object? result) {
    if (!didPop) _menuController.close();
  }

  @override
  void dispose() {
    _route?.unregisterPopEntry(this);
    canPopNotifier.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Route visibility changes rebuild this state through ModalRoute.of;
    // reuse the built glass menu so a page transition does not rebuild it.
    final cached = _cachedBuild;
    if (cached != null) return cached;
    return _cachedBuild = GlassOpticsBuilder(
      builder: (context) => GlassMenu(
        trigger: widget.trigger,
        controller: _menuController,
        onOpen: () {
          if (mounted) canPopNotifier.value = false;
        },
        onClose: () {
          if (mounted) canPopNotifier.value = true;
        },
        semanticLabel: '更多',
        autoAdjustToScreen: true,
        menuPadding: const EdgeInsets.all(12),
        settings: glassOverlaySettings(context),
        quality: GlassEffect.quality,
        morphSpeed: MorphSpeed.fast,
        items: widget.items,
      ),
    );
  }
}
