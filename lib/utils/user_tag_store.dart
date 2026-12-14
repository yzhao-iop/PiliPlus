import 'dart:convert';

import 'package:PiliPlus/models/common/user_tag.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:hive_ce/hive.dart';

/// Local labels on top of the flat blacklist.
///
/// The block itself stays in `Pref.blackMids`, so every existing filter point
/// keeps working untouched; this store only adds the reason and the time.
/// Entries are persisted as `mid -> JSON` strings, which keeps the box free of
/// custom Hive adapters.
abstract final class UserTagStore {
  static final Box _cache = GStorage.localCache;

  static final Map<int, UserTagEntry> _tags = _load();

  static Map<int, UserTagEntry> get tags => _tags;

  static UserTagEntry? of(int mid) => _tags[mid];

  static Map<int, UserTagEntry> _load() {
    final raw = _cache.get(LocalCacheKey.userTags);
    final tags = <int, UserTagEntry>{};
    if (raw is Map) {
      for (final entry in raw.entries) {
        final mid = int.tryParse(entry.key.toString());
        if (mid == null) continue;
        final value = entry.value;
        try {
          final decoded = value is String ? jsonDecode(value) : value;
          final tag = UserTagEntry.fromJson(decoded);
          if (tag != null) {
            tags[mid] = tag;
          }
        } catch (_) {
          // A hand-edited or partially written entry must not break the page.
        }
      }
    }
    return tags;
  }

  static void _save() {
    _cache.put(LocalCacheKey.userTags, {
      for (final entry in _tags.entries)
        '${entry.key}': jsonEncode(entry.value.toJson()),
    });
  }

  /// Labels the user and blocks them locally in one step.
  ///
  /// Re-tagging keeps the original time, so the blacklist page still shows
  /// when the user was first blocked rather than when the label changed.
  static void tag(int mid, UserTag tag, {String? note}) {
    final old = _tags[mid];
    _tags[mid] = UserTagEntry(
      tag: tag,
      time: old?.time ?? DateTime.now(),
      note: note ?? old?.note,
    );
    Pref.setBlackMid(mid);
    _save();
  }

  /// Drops the label but keeps the local block.
  static void untag(int mid) {
    if (_tags.remove(mid) != null) {
      _save();
    }
  }

  /// Drops the label and the local block together.
  static void unblock(int mid) {
    _tags.remove(mid);
    _save();
    Pref.removeBlackMid(mid);
  }
}
