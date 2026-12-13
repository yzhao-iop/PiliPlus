import 'package:PiliPlus/common/widgets/button/icon_button.dart';
import 'package:PiliPlus/common/widgets/flutter/text_field/text_field.dart';
import 'package:PiliPlus/common/widgets/glass_overlay.dart';
import 'package:PiliPlus/common/widgets/glass_surface.dart';
import 'package:PiliPlus/common/widgets/view_safe_area.dart';
import 'package:PiliPlus/http/live.dart';
import 'package:PiliPlus/pages/common/publish/common_rich_text_pub_page.dart';
import 'package:PiliPlus/pages/fans_medal/controller.dart';
import 'package:PiliPlus/pages/fans_medal/medal_setting_mixin.dart';
import 'package:PiliPlus/pages/live_emote/controller.dart';
import 'package:PiliPlus/pages/live_emote/view.dart';
import 'package:PiliPlus/pages/live_room/controller.dart';
import 'package:PiliPlus/pages/live_room/medal/medal_mixin.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:material_ui/material_ui.dart' hide TextField;

class LiveSendDmPanel extends CommonRichTextPubPage {
  final LiveRoomController liveRoomController;

  const LiveSendDmPanel({
    super.key,
    super.items,
    super.onSave,
    super.autofocus,
    super.panelType,
    required this.liveRoomController,
    this.embedded = false,
    this.onClose,
  });

  /// Whether the panel is hosted inside a popover instead of a route.
  ///
  /// An embedded panel drops the route's safe-area chrome and its own glass
  /// surface, because the popover already supplies both, and closes through
  /// [onClose] instead of popping the page.
  final bool embedded;
  final VoidCallback? onClose;

  @override
  State<LiveSendDmPanel> createState() => _ReplyPageState();
}

class _ReplyPageState extends CommonRichTextPubPageState<LiveSendDmPanel>
    with MedalSettingMixin, LiveMedalMixin {
  @override
  late final LiveRoomController liveController = widget.liveRoomController;
  @override
  FansMedalController get medalController => liveController.medalController;
  @override
  ColorScheme get colorScheme => theme.colorScheme;

  @override
  bool get embeddedPanel => widget.embedded;

  @override
  void dispose() {
    Get.delete<LiveEmotePanelController>(
      tag: liveController.roomId.toString(),
    );
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final content = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        buildInputView(),
        Flexible(child: buildPanelContainer(Colors.transparent)),
      ],
    );
    if (widget.embedded) {
      // The popover's own glass platter is the surface, so the panel only
      // supplies the field, the toolbar and its panel.
      return Material(type: MaterialType.transparency, child: content);
    }
    return ViewSafeArea(
      // A floating card rather than a sheet glued to the bottom edge: the
      // panel keeps a margin on every side and rounds all four corners, so
      // it reads as a popup over the live video instead of part of the page.
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Align(
          alignment: Alignment.bottomCenter,
          child: GlassAdaptive(
            material: (context) => Container(
              constraints: const BoxConstraints(maxWidth: 640),
              decoration: BoxDecoration(
                borderRadius: const BorderRadius.all(Radius.circular(16)),
                color: theme.colorScheme.surface,
              ),
              child: content,
            ),
            // The transparent Material keeps the field and the toolbar above
            // the glass.
            glass: (context) => ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: GlassContainer(
                useOwnLayer: true,
                quality: GlassQuality.standard,
                settings: glassOverlaySettings(context),
                shape: const LiquidRoundedSuperellipse(
                  borderRadius: GlassRadii.platter,
                ),
                clipBehavior: Clip.antiAlias,
                child: Material(
                  type: MaterialType.transparency,
                  child: content,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget? get customPanel => DecoratedBox(
    decoration: BoxDecoration(
      border: Border(
        top: BorderSide(
          color: theme.colorScheme.outline.withValues(alpha: 0.1),
        ),
      ),
    ),
    child: LiveEmotePanel(
      onChoose: onChooseEmote,
      roomId: liveController.roomId,
      onSendEmoticonUnique: (emote) {
        onCustomPublish(
          message: emote.emoticonUnique!,
          dmType: 1,
          emoticonOptions: '[object Object]',
        );
      },
    ),
  );

  Widget buildInputView() {
    return Padding(
      padding: const .only(left: 8, top: 2, right: 8),
      child: Row(
        children: [
          Obx(
            () {
              final isEmoji = panelType.value == .emoji;
              return iconButton(
                tooltip: '表情',
                onPressed: () => updatePanelType(isEmoji ? .keyboard : .emoji),
                iconSize: 22,
                icon: const Icon(Icons.emoji_emotions_outlined),
                iconColor: isEmoji
                    ? theme.colorScheme.primary
                    : theme.colorScheme.onSurfaceVariant,
              );
            },
          ),
          ?medalBtn,
          const SizedBox(width: 12),
          Expanded(
            child: RichTextField(
              key: key,
              textInputAction: .send,
              controller: editController,
              autofocus: false,
              onChanged: onChanged,
              onSubmitted: onSubmitted,
              focusNode: focusNode,
              decoration: const InputDecoration(
                hintText: "输入弹幕内容",
                border: InputBorder.none,
                hintStyle: TextStyle(fontSize: 14),
              ),
              style: theme.textTheme.bodyLarge,
              // inputFormatters: [LengthLimitingTextInputFormatter(20)],
            ),
          ),
          Obx(
            () => enablePublish.value
                ? iconButton(
                    iconSize: 22,
                    iconColor: theme.colorScheme.onSurfaceVariant,
                    onPressed: () {
                      editController.clear();
                      enablePublish.value = false;
                    },
                    icon: const Icon(Icons.clear),
                  )
                : const SizedBox.shrink(),
          ),
          const SizedBox(width: 12),
          Obx(
            () => iconButton(
              tooltip: '发送',
              iconSize: 22,
              iconColor: enablePublish.value
                  ? theme.colorScheme.primary
                  : theme.colorScheme.outline,
              onPressed: enablePublish.value ? onPublishThrottle : null,
              icon: const Icon(Icons.send),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Future<void> onCustomPublish({
    String? message,
    List? pictures,
    int? dmType,
    emoticonOptions,
  }) async {
    int replyMid = 0;
    String replyDmid = '';
    if (message == null) {
      final buffer = StringBuffer();
      for (final e in editController.items) {
        if (e.type == .at) {
          replyMid = int.parse(e.rawText);
          replyDmid = e.id!;
        } else {
          buffer.write(e.rawText);
        }
      }
      message = buffer.toString();
    }
    final res = await LiveHttp.sendLiveMsg(
      roomId: liveController.roomId,
      msg: message,
      dmType: dmType,
      emoticonOptions: emoticonOptions,
      replyMid: replyMid,
      replayDmid: replyDmid,
    );
    if (res.isSuccess) {
      hasPub = true;
      if (widget.embedded) {
        widget.onClose?.call();
      } else {
        Get.back();
      }
      liveController
        ..savedDanmaku?.clear()
        ..savedDanmaku = null;
      SmartDialog.showToast('发送成功');
    } else {
      res.toast();
    }
  }

  @override
  Future<void>? onMention([bool fromClick = false]) => null;
}
