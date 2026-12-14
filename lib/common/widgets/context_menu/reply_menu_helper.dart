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

/// Scores the comment's author with the local rules, offers an optional model
/// pass, and blocks + labels the account in one tap.
void showAiAccountDialog({
  required BuildContext context,
  required ReplyInfo item,
  required bool isUploader,
  VoidCallback? onRemove,
}) {
  final mid = item.mid.toInt();
  final member = item.member;
  showGlassDialog<void>(
    context: context,
    builder: (context) => _AiAccountDialog(
      profile: AiAccountProfile(
        mid: mid,
        name: member.name,
        level: member.level.toInt(),
        comment: item.content.message,
        isUploader: isUploader,
        isOfficial: member.officialVerifyType > 0,
        isVip: member.vipStatus == 1,
        isSeniorMember: member.isSeniorMember > 0,
      ),
      onBlock: () {
        Get.back();
        UserTagStore.tag(mid, UserTag.aiComment);
        onRemove?.call();
        SmartDialog.showToast('已屏蔽并标记为「${UserTag.aiComment.label}」');
      },
    ),
  );
}

/// The dialog behind [showAiAccountDialog]: the rule score shows at once and
/// the model pass runs only when the user taps 精判.
class _AiAccountDialog extends StatefulWidget {
  const _AiAccountDialog({required this.profile, required this.onBlock});

  final AiAccountProfile profile;
  final VoidCallback onBlock;

  @override
  State<_AiAccountDialog> createState() => _AiAccountDialogState();
}

class _AiAccountDialogState extends State<_AiAccountDialog> {
  late AiAccountResult _result = AiAccountService.analyze(widget.profile);
  var _loading = false;

  Future<void> _refine() async {
    setState(() => _loading = true);
    try {
      final next = await AiAccountService.refine(_result, widget.profile);
      if (!mounted) return;
      setState(() => _result = next);
    } on AiChatException catch (e) {
      if (mounted) {
        SmartDialog.showToast(e.message);
      }
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  Widget _body(BuildContext context, EdgeInsets padding) {
    final colorScheme = ColorScheme.of(context);
    final color = _result.isSuspicious
        ? colorScheme.error
        : _result.isPossible
        ? colorScheme.tertiary
        : colorScheme.primary;
    final verdict = _result.isSuspicious
        ? '疑似 AI 账号'
        : _result.isPossible
        ? '有点可疑'
        : '不像 AI 账号';
    final aiReason = _result.aiReason;
    final detailStyle = TextStyle(
      fontSize: 13,
      height: 1.5,
      color: colorScheme.onSurfaceVariant,
    );
    return Padding(
      padding: padding,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                '${_result.score}',
                style: TextStyle(
                  fontSize: 30,
                  fontWeight: FontWeight.w600,
                  color: color,
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(left: 2),
                child: Text(
                  '分',
                  style: TextStyle(fontSize: 13, color: color),
                ),
              ),
              const Spacer(),
              Text(
                verdict,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: color,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (_loading)
            Row(
              children: [
                const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                const SizedBox(width: 8),
                Text('正在请求 AI 精判…', style: detailStyle),
              ],
            )
          else ...[
            if (aiReason != null && aiReason.isNotEmpty) ...[
              Text('模型评分 ${_result.aiScore} 分：$aiReason', style: detailStyle),
              const SizedBox(height: 6),
            ],
            for (final signal in _result.signals)
              Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Text('· $signal', style: detailStyle),
              ),
            if (_result.signals.isEmpty)
              Text('未命中可疑特征', style: detailStyle),
            const SizedBox(height: 6),
            Text(
              '规则在本机运行，不消耗 token；AI 精判只在点击时请求一次。',
              style: TextStyle(fontSize: 12, color: colorScheme.outline),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final canRefine = AiChat.isConfigured && !_result.isRefined;
    return GlassAdaptive(
      material: (context) => AlertDialog(
        title: const Text('检测 AI 账号'),
        content: _body(context, EdgeInsets.zero),
        actions: [
          if (canRefine)
            TextButton(
              onPressed: _loading ? null : _refine,
              child: Text(
                'AI 精判',
                style: TextStyle(color: ColorScheme.of(context).outline),
              ),
            ),
          TextButton(
            onPressed: Get.back,
            child: Text(
              '关闭',
              style: TextStyle(color: ColorScheme.of(context).outline),
            ),
          ),
          TextButton(onPressed: widget.onBlock, child: const Text('屏蔽并标记')),
        ],
      ),
      glass: (context) => GlassAlertDialog(
        constraints: const BoxConstraints.tightFor(
          width: GlassOverlayMetrics.popoverWidth,
        ),
        contentPadding: EdgeInsets.zero,
        content: GlassDialogBody(
          title: '检测 AI 账号',
          leadingAction: canRefine
              ? TextButton(
                  onPressed: _loading ? null : _refine,
                  child: Text(
                    'AI 精判',
                    style: TextStyle(color: ColorScheme.of(context).outline),
                  ),
                )
              : null,
          cancelText: '关闭',
          onCancel: Get.back,
          confirmText: '屏蔽并标记',
          onConfirm: widget.onBlock,
          child: _body(context, const EdgeInsets.fromLTRB(16, 0, 16, 4)),
        ),
      ),
    );
  }
}
