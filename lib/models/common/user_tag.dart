import 'dart:ui';

import 'package:PiliPlus/models/common/enum_with_label.dart';

/// A local label attached to a blocked user.
///
/// The block itself has always lived in the flat `blackMids` set; a tag is
/// metadata on top of it. Marking a user still blocks them everywhere, while
/// the label lets the blacklist page group and explain why the block exists.
enum UserTag implements EnumWithLabel {
  ad('广告号', Color(0xFFE53935)),
  scam('引流诈骗', Color(0xFFFB8C00)),
  aiComment('AI 评论', Color(0xFF8E24AA)),
  aiCopy('疑似 AI 文案', Color(0xFF3949AB)),
  other('其他', Color(0xFF757575));

  const UserTag(this.label, this.color);

  @override
  final String label;

  final Color color;

  static UserTag? tryParse(String? name) {
    if (name == null) return null;
    for (final tag in values) {
      if (tag.name == name) return tag;
    }
    return null;
  }
}

/// One stored label: which tag, when it was applied, and an optional note.
class UserTagEntry {
  const UserTagEntry({required this.tag, required this.time, this.note});

  final UserTag tag;
  final DateTime time;
  final String? note;

  Map<String, Object?> toJson() {
    final json = <String, Object?>{
      't': tag.name,
      'ts': time.millisecondsSinceEpoch,
    };
    if (note != null && note!.isNotEmpty) {
      json['n'] = note;
    }
    return json;
  }

  static UserTagEntry? fromJson(Object? json) {
    if (json is! Map) return null;
    final tag = UserTag.tryParse(json['t'] as String?);
    if (tag == null) return null;
    final ts = json['ts'];
    return UserTagEntry(
      tag: tag,
      time: DateTime.fromMillisecondsSinceEpoch(ts is int ? ts : 0),
      note: json['n'] as String?,
    );
  }
}
