part of 'package:PiliPlus/pages/video/reply/widgets/reply_item_grpc.dart';

/// Confirms a comment-author blacklist.
///
/// A local block always works; the server-side one is offered only while
/// signed in.
void showReplyBlacklistDialog({
  required BuildContext context,
  required ReplyInfo item,
  VoidCallback? onRemove,
}) {
  final mid = item.mid.toInt();
  final name = item.member.name;
  showGlassDialog(
    context: context,
    builder: (context) {
      final colorScheme = ColorScheme.of(context);
      return GlassAlertDialog(
        title: const Text('加入黑名单'),
        content: Text(
          '确定将 $name($mid) 加入黑名单吗？'
          '\n\n注：本地屏蔽只在本机生效，可在隐私设置-黑名单管理中解除',
        ),
        actions: [
          TextButton(
            onPressed: () {
              Get.back();
              Pref.setBlackMid(mid);
              onRemove?.call();
              SmartDialog.showToast('已本地屏蔽');
            },
            child: const Text('本地屏蔽'),
          ),
          TextButton(
            onPressed: Get.back,
            child: Text(
              '取消',
              style: TextStyle(color: colorScheme.outline),
            ),
          ),
          if (Accounts.main.isLogin)
            TextButton(
              onPressed: () async {
                Get.back();
                final res = await VideoHttp.relationMod(
                  mid: mid,
                  act: 5,
                  reSrc: 11,
                );
                if (res.isSuccess) {
                  onRemove?.call();
                  SmartDialog.showToast('已加入黑名单');
                } else {
                  res.toast();
                }
              },
              child: const Text('确认'),
            ),
        ],
      );
    },
  );
}

/// Opens the comment text for selection; the toolbar's 屏蔽 button appends
/// the selected words to the comment keyword filter.
void showReplyKeywordFilterDialog(BuildContext context, String message) {
  Widget content(BuildContext context, {required bool scroll}) {
    final body = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '选中要屏蔽的词语，再点按工具栏中的"屏蔽"',
          style: TextStyle(
            fontSize: 12,
            color: ColorScheme.of(context).outline,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          message,
          style: const TextStyle(fontSize: 15, height: 1.7),
        ),
      ],
    );
    return SelectionArea(
      contextMenuBuilder: (_, state) {
        final buttonItems = state.contextMenuButtonItems;
        if (state.isUncollapsed) {
          buttonItems.add(
            ContextMenuButtonItem(
              onPressed: () {
                final selected = state.selectedText?.trim();
                state.hideAndClear();
                if (selected == null || selected.isEmpty) {
                  return;
                }
                if (!BanWordUtils.appendForReply(selected)) {
                  SmartDialog.showToast('该关键词已在屏蔽列表中');
                  return;
                }
                Navigator.of(context).pop();
                SmartDialog.showToast('已添加屏蔽关键词');
              },
              label: '屏蔽',
            ),
          );
        }
        return AdaptiveTextSelectionToolbar.buttonItems(
          buttonItems: buttonItems,
          anchors: state.contextMenuAnchors,
        );
      },
      child: scroll ? SingleChildScrollView(child: body) : body,
    );
  }

  showGlassDialog(
    context: context,
    builder: (context) => GlassAdaptive(
      material: (context) => Dialog(
        constraints: const BoxConstraints.tightFor(width: 380),
        child: Padding(
          padding: const .symmetric(horizontal: 20, vertical: 16),
          child: content(context, scroll: true),
        ),
      ),
      glass: (context) => GlassAlertDialog(
        contentPadding: EdgeInsets.zero,
        scrollable: true,
        constraints: const BoxConstraints.tightFor(width: 380),
        content: GlassDialogBody(
          title: '屏蔽关键词',
          onConfirm: Get.back,
          confirmText: '关闭',
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: content(context, scroll: false),
          ),
        ),
      ),
    ),
  );
}

void showReplyCopyDialog(
  BuildContext context,
  String message,
  Map<String, Emote> emotes,
) {
  bool showEmote = false;
  Widget content(BuildContext context, {required bool scroll}) {
    final body = Text.rich(
      showEmote
          ? TextSpan(
              children: emotes.entries.mapIndexed(
                (i, e) {
                  final emote = e.value;
                  final size = emote.size.toInt() * 25.0;
                  return TextSpan(
                    children: [
                      if (i != 0) const TextSpan(text: '\n\n'),
                      WidgetSpan(
                        child: NetworkImgLayer(
                          src: emote.url,
                          type: .emote,
                          width: size,
                          height: size,
                        ),
                      ),
                      TextSpan(text: '\n${e.key}\n${emote.url}'),
                    ],
                  );
                },
              ).toList(),
            )
          : TextSpan(text: message),
      style: const TextStyle(fontSize: 15, height: 1.7),
    );
    return SelectionArea(
      contextMenuBuilder: (_, state) {
        final buttonItems = state.contextMenuButtonItems;
        if (emotes.isNotEmpty) {
          buttonItems.insertOrAdd(
            3,
            ContextMenuButtonItem(
              label: showEmote ? '文本' : '表情',
              onPressed: () {
                state.hideAndClear();
                showEmote = !showEmote;
                (context as Element).markNeedsBuild();
              },
            ),
          );
        }
        state.addLaunchMenuIfNeeded(buttonItems, index: 4);
        if (state.isUncollapsed) {
          buttonItems.add(
            ContextMenuButtonItem(
              onPressed: () {
                String text = RegExp.escape(state.selectedText!);
                if (ReplyGrpc.enableFilter) text = '|$text';

                showConfirmDialog(
                  context: context,
                  title: const Text('是否确认评论过滤的变更：'),
                  content: Text.rich(
                    TextSpan(
                      text: ReplyGrpc.replyRegExp.pattern,
                      children: [
                        TextSpan(
                          text: text,
                          style: const TextStyle(
                            color: Colors.green,
                            fontWeight: .bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                  onConfirm: () {
                    final filter = ReplyGrpc.replyRegExp.pattern + text;
                    // Matches the settings dialog and every other ban-word
                    // path, which all compile case-insensitively.
                    ReplyGrpc.replyRegExp = RegExp(
                      filter,
                      caseSensitive: false,
                    );
                    ReplyGrpc.enableFilter = true;
                    GStorage.setting.put(
                      SettingBoxKey.banWordForReply,
                      filter,
                    );
                    SmartDialog.showToast('已保存');
                  },
                );
              },
              label: '加入过滤',
            ),
          );
        }
        return AdaptiveTextSelectionToolbar.buttonItems(
          buttonItems: buttonItems,
          anchors: state.contextMenuAnchors,
        );
      },
      child: scroll ? SingleChildScrollView(child: body) : body,
    );
  }

  showGlassDialog(
    context: context,
    builder: (context) => GlassAdaptive(
      material: (context) => Dialog(
        constraints: const BoxConstraints.tightFor(width: 380),
        child: Padding(
          padding: const .symmetric(horizontal: 20, vertical: 16),
          child: content(context, scroll: true),
        ),
      ),
      glass: (context) => GlassAlertDialog(
        contentPadding: EdgeInsets.zero,
        scrollable: true,
        constraints: const BoxConstraints.tightFor(width: 380),
        content: GlassDialogBody(
          title: '评论',
          onConfirm: Get.back,
          confirmText: '关闭',
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: content(context, scroll: false),
          ),
        ),
      ),
    ),
  );
}
