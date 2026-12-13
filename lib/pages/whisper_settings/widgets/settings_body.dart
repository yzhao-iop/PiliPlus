import 'package:PiliPlus/common/widgets/dialog/simple_dialog_option.dart';
import 'package:PiliPlus/common/widgets/glass_context_menu.dart';
import 'package:PiliPlus/common/widgets/glass_dialog.dart';
import 'package:PiliPlus/common/widgets/loading_widget/http_error.dart';
import 'package:PiliPlus/grpc/bilibili/app/im/v1.pb.dart'
    show IMSettingType, Setting;
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/pages/whisper_block/view.dart';
import 'package:PiliPlus/pages/whisper_settings/controller.dart';
import 'package:PiliPlus/pages/whisper_settings/dialog.dart';
import 'package:PiliPlus/pages/whisper_settings/widgets/item.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:protobuf/protobuf.dart' show PbMap;

/// Opens a nested IM settings group inside the card that hosts the rows.
///
/// [onUpdate] carries the sub group's changes back to the parent row, so the
/// parent keeps showing the summary the sub group set.
typedef WhisperSubSettingsOpener = void Function(
  IMSettingType imSettingType,
  ValueChanged<Map<int, Setting>> onUpdate,
);

/// The rows of one IM settings page, shared by the page and its dialog.
///
/// [glass] switches the rows to [SettingOverlayRow] metrics so the dialog
/// reads like the other glass overlays; the page keeps the Material list.
class WhisperSettingsBody extends StatelessWidget {
  const WhisperSettingsBody({
    super.key,
    required this.controller,
    this.onUpdate,
    this.onOpenSubSettings,
    this.glass = false,
  });

  final WhisperSettingsController controller;
  final ValueChanged<Map<int, Setting>>? onUpdate;

  /// Swaps the host card to a nested group; null opens it as a dialog.
  final WhisperSubSettingsOpener? onOpenSubSettings;

  final bool glass;

  Future<bool> _onSet(
    int key,
    PbMap<int, Setting> response,
    Setting item,
  ) async {
    final settings = {key: item};
    final res = await controller.onSet(settings);
    if (res) {
      onUpdate?.call(settings);
    }
    return res;
  }

  void _onRedirect(
    BuildContext context,
    ThemeData theme,
    int key,
    PbMap<int, Setting> response,
    Setting item,
  ) {
    if (item.redirect.settingPage.hasParentSettingType()) {
      final parentSettingType = item.redirect.settingPage.parentSettingType;
      void onSubUpdate(Map<int, Setting> value) {
        controller.loadingState
          ..value.data[key]?.redirect.settingPage.subSettings.addAll(value)
          ..refresh();
      }

      if (onOpenSubSettings case final open?) {
        open(parentSettingType, onSubUpdate);
      } else {
        showWhisperSettingsDialog(
          context,
          imSettingType: parentSettingType,
          onUpdate: onSubUpdate,
        );
      }
    } else if (item.redirect.hasWindowSelect()) {
      String? selected;
      final items = item.redirect.windowSelect.item.map((e) {
        if (e.selected) {
          selected ??= e.text;
        }
        return AppContextMenuItem(
          e.text,
          isSelected: e.selected,
          onPressed: () async {
            if (!e.selected) {
              for (final j in item.redirect.windowSelect.item) {
                j.selected = false;
              }
              item.redirect.selectedSummary = e.text;
              e.selected = true;
              controller.loadingState.refresh();
              final settings = {key: item};
              final res = await controller.onSet(settings);
              if (!res) {
                for (final j in item.redirect.windowSelect.item) {
                  j.selected = j.text == selected;
                }
                item.redirect.selectedSummary = selected!;
                controller.loadingState.refresh();
              }
            }
          },
        );
      }).toList();
      showAnchoredMenuOr(
        context: context,
        targetRect: contextMenuRectOf(context),
        items: items,
        fallback: () => showGlassDialog(
          context: context,
          builder: (context) => GlassSimpleDialog(
            clipBehavior: Clip.hardEdge,
            contentPadding: const EdgeInsets.symmetric(vertical: 12),
            children: [
              for (final entry in items)
                DialogOption(
                  onPressed: () {
                    Get.back();
                    entry.onPressed?.call();
                  },
                  child: Text(
                    entry.label,
                    style: TextStyle(
                      fontSize: 14,
                      color: entry.isSelected
                          ? theme.colorScheme.primary
                          : null,
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    } else if (item.redirect.otherPage.hasUrl()) {
      if (item.redirect.title == '黑名单') {
        Get.toNamed('/blackListPage');
      } else if (item.redirect.otherPage.url.startsWith('http')) {
        Get.toNamed(
          '/webview',
          parameters: {'url': item.redirect.otherPage.url},
        );
      } else {
        SmartDialog.showToast(item.redirect.otherPage.url);
      }
    } else if (item.redirect.settingPage.hasUrl()) {
      if (item.redirect.title == '消息屏蔽词') {
        Get.to(const WhisperBlockPage());
      } else if (item.redirect.settingPage.url.startsWith('http')) {
        Get.toNamed(
          '/webview',
          parameters: {'url': item.redirect.settingPage.url},
        );
      } else {
        SmartDialog.showToast(item.redirect.settingPage.url);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Obx(() => _buildBody(theme, controller.loadingState.value));
  }

  Widget _buildBody(
    ThemeData theme,
    LoadingState<PbMap<int, Setting>> loadingState,
  ) {
    switch (loadingState) {
      case Loading():
        return const SizedBox.shrink();
      case Success<PbMap<int, Setting>>(:final response):
        final divider = Divider(
          height: 1,
          color: theme.colorScheme.outline.withValues(alpha: 0.1),
        );
        return Builder(
          builder: (context) {
            final keys = response.keys.toList()..sort();
            final rows = [
              for (final key in keys)
                ImSettingsItem(
                  key: ValueKey(key),
                  item: response[key]!,
                  glass: glass,
                  onSet: () => _onSet(key, response, response[key]!),
                  onRedirect: (rowContext) => _onRedirect(
                    rowContext,
                    theme,
                    key,
                    response,
                    response[key]!,
                  ),
                ),
            ];
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: glass
                  ? rows
                  : [
                      for (var i = 0; i < rows.length; i++) ...[
                        if (i > 0) divider,
                        rows[i],
                      ],
                    ],
            );
          },
        );
      case Error(:final errMsg):
        return HttpError(
          isSliver: false,
          safeArea: false,
          errMsg: errMsg,
          onReload: controller.onReload,
        );
    }
  }
}
