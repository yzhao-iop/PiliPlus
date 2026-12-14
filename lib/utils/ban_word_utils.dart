import 'package:PiliPlus/common/widgets/glass_overlay.dart';
import 'package:PiliPlus/grpc/reply.dart';
import 'package:PiliPlus/models/dynamics/result.dart';
import 'package:PiliPlus/utils/recommend_filter.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:material_ui/material_ui.dart';

/// Appends a single picked keyword to a ban-word list without opening the
/// full settings editor.
///
/// Each list is stored as one regular expression, so the new keyword is
/// escaped and joined with `|`; picking a word that is already listed leaves
/// the list untouched.
abstract final class BanWordUtils {
  /// Returns the new pattern, or null when [keyword] is blank or already
  /// listed.
  static String? _append(String key, String keyword) {
    final word = keyword.trim();
    if (word.isEmpty) {
      return null;
    }
    final String current = GStorage.setting.get(key, defaultValue: '');
    final escaped = RegExp.escape(word);
    if (current.split('|').any((e) => e == word || e == escaped)) {
      return null;
    }
    final next = current.isEmpty ? escaped : '$current|$escaped';
    GStorage.setting.put(key, next);
    return next;
  }

  static bool appendForDyn(String keyword) {
    final next = _append(SettingBoxKey.banWordForDyn, keyword);
    if (next == null) {
      return false;
    }
    final regex = RegExp(next, caseSensitive: false);
    DynamicsDataModel.banWordForDyn = regex;
    DynamicsDataModel.enableFilter = regex.pattern.isNotEmpty;
    DynamicsDataModel.filterRevision.value++;
    return true;
  }

  static bool appendForRecommend(String keyword) {
    final next = _append(SettingBoxKey.banWordForRecommend, keyword);
    if (next == null) {
      return false;
    }
    final regex = RegExp(next, caseSensitive: false);
    RecommendFilter.rcmdRegExp = regex;
    RecommendFilter.enableFilter = regex.pattern.isNotEmpty;
    return true;
  }

  static bool appendForReply(String keyword) {
    final next = _append(SettingBoxKey.banWordForReply, keyword);
    if (next == null) {
      return false;
    }
    final regex = RegExp(next, caseSensitive: false);
    ReplyGrpc.replyRegExp = regex;
    ReplyGrpc.enableFilter = regex.pattern.isNotEmpty;
    return true;
  }

  /// Asks for one keyword and appends it to the filter named by [scope].
  static Future<void> showShortcut({
    required BuildContext context,
    required String scope,
    required bool Function(String keyword) append,
  }) {
    return showGlassInputDialog(
      context: context,
      title: '屏蔽关键词',
      description: '将追加到$scope，使用|隔开',
      hintText: '输入关键词',
      confirmText: '添加',
      onConfirm: (value) {
        final word = value.trim();
        if (word.isEmpty) {
          SmartDialog.showToast('请输入关键词');
          return false;
        }
        if (!append(word)) {
          SmartDialog.showToast('该关键词已在屏蔽列表中');
          return false;
        }
        SmartDialog.showToast('已添加屏蔽关键词');
        return true;
      },
    );
  }
}
