import 'package:PiliPlus/models/common/sponsor_block/action_type.dart';
import 'package:PiliPlus/models/common/sponsor_block/segment_type.dart';
import 'package:PiliPlus/utils/extension/iterable_ext.dart';
import 'package:flutter/foundation.dart' show kDebugMode;

class SegmentItemModel {
  String? cid;
  String category;
  String? actionType;
  List<int> segment;
  String uuid;
  num? videoDuration;
  int? votes;

  SegmentItemModel({
    this.cid,
    required this.category,
    this.actionType,
    required this.segment,
    required this.uuid,
    this.videoDuration,
    this.votes,
  });

  /// 官方接口：时间为秒，返回 videoDuration（秒）与 votes
  factory SegmentItemModel.fromJson(Map<String, dynamic> json) =>
      SegmentItemModel(
        cid: json["cid"]?.toString(),
        category: json["category"],
        actionType: json["actionType"] ?? ActionType.skip.name,
        segment: (json["segment"] as List)
            .map((e) => ((e as num) * 1000).round())
            .toList(),
        uuid: json["UUID"] ?? '',
        videoDuration: json["videoDuration"] == null
            ? null
            : (json["videoDuration"] as num) * 1000,
        votes: json["votes"],
      );

  /// 社区版接口：时间为秒，且不返回 videoDuration
  factory SegmentItemModel.fromCommunityJson(Map<String, dynamic> json) =>
      SegmentItemModel(
        cid: json["cid"]?.toString(),
        category: json["category"],
        actionType: json["actionType"] ?? ActionType.skip.name,
        segment: [
          ((json["startTime"] as num) * 1000).round(),
          ((json["endTime"] as num) * 1000).round(),
        ],
        uuid: json["UUID"] ?? '',
      );

  /// PGC 片头/片尾信息。
  ///
  /// v2 playurl 接口返回字符串 `clipType`（`CLIP_TYPE_OP` / `CLIP_TYPE_ED`），
  /// ogv playview 接口返回数字 `clip_type`（1 = 片头, 2 = 片尾）。
  factory SegmentItemModel.fromPgcJson(
    Map<String, dynamic> json,
    num? videoDuration,
  ) {
    final clipType = json['clipType'] ?? json['clip_type'];
    final String category;
    if (clipType == 'CLIP_TYPE_OP' || clipType == 1) {
      category = SegmentType.intro.name;
    } else if (clipType == 'CLIP_TYPE_ED' || clipType == 2) {
      category = SegmentType.outro.name;
    } else {
      category = SegmentType.sponsor.name;
    }
    return SegmentItemModel(
      category: category,
      segment: [
        ((json['start'] as num) * 1000).round(),
        ((json['end'] as num) * 1000).round(),
      ],
      uuid: '',
      videoDuration: videoDuration,
    );
  }

  Map<String, dynamic> toJson() => {
    'cid': ?cid,
    'category': category,
    'actionType': ?actionType,
    'segment': segment,
    'UUID': uuid,
    'videoDuration': ?videoDuration,
    'votes': ?votes,
  };

  factory SegmentItemModel.fromNormalizedJson(Map<String, dynamic> json) =>
      SegmentItemModel(
        cid: json["cid"],
        category: json["category"],
        actionType: json["actionType"],
        segment: (json["segment"] as List).fromCast<int>(),
        uuid: json["UUID"],
        videoDuration: json["videoDuration"],
        votes: json["votes"],
      );

  static List<SegmentItemModel>? fromCache(dynamic segments) {
    if (segments == null) return null;
    try {
      return (segments as List?)
          ?.map((e) => SegmentItemModel.fromNormalizedJson(e))
          .toList();
    } catch (_) {
      if (kDebugMode) rethrow;
    }
    return null;
  }
}
