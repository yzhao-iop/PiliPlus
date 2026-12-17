import 'package:PiliPlus/models/common/sponsor_block/action_type.dart';
import 'package:PiliPlus/models/common/sponsor_block/segment_type.dart';
import 'package:PiliPlus/models_new/sponsor_block/segment_item.dart';
import 'package:PiliPlus/models_new/sponsor_block/user_info.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('AIGC categories are appended without shifting saved indexes', () {
    expect(SegmentType.jumpscare.index, 11);
    expect(SegmentType.aigc_voiceover.index, 12);
    expect(SegmentType.aigc_script.index, 13);
    expect(SegmentType.aigc_video.index, 14);
    expect(SegmentType.aigc_overall.index, 15);
    for (final type in const [
      SegmentType.aigc_voiceover,
      SegmentType.aigc_script,
      SegmentType.aigc_video,
      SegmentType.aigc_overall,
    ]) {
      expect(type.toActionType, [ActionType.full]);
      expect(type.color.toARGB32(), 0xFF7c4dff);
      expect(type.title, startsWith('AIGC内容 · '));
      expect(SegmentType.tryParse(type.name), type);
    }
    expect(SegmentType.tryParse('some_future_category'), isNull);
  });

  test('parses official skipSegments items', () {
    final item = SegmentItemModel.fromJson({
      'cid': 123,
      'category': 'aigc_video',
      'actionType': 'full',
      'UUID': 'abc',
      'videoDuration': 60,
      'votes': 3,
      'segment': [0, 0],
    });
    expect(item.cid, '123');
    expect(item.category, 'aigc_video');
    expect(item.actionType, 'full');
    expect(item.uuid, 'abc');
    expect(item.segment, [0, 0]);
    expect(item.videoDuration, 60000);
    expect(item.votes, 3);
  });

  test('official items default to skip action and seconds to milliseconds', () {
    final item = SegmentItemModel.fromJson({
      'category': 'sponsor',
      'UUID': 'uuid',
      'segment': [12.5, 30],
    });
    expect(item.actionType, ActionType.skip.name);
    expect(item.cid, isNull);
    expect(item.videoDuration, isNull);
    expect(item.segment, [12500, 30000]);
  });

  test('parses community skip segments', () {
    final item = SegmentItemModel.fromCommunityJson({
      'category': 'jumpscare',
      'actionType': 'mute',
      'UUID': 'uuid',
      'startTime': 5,
      'endTime': 7.5,
    });
    expect(item.category, 'jumpscare');
    expect(item.actionType, 'mute');
    expect(item.segment, [5000, 7500]);
    expect(item.uuid, 'uuid');
  });

  test('parses official user info', () {
    final info = UserInfo.fromJson({
      'viewCount': 10,
      'minutesSaved': 4.5,
      'segmentCount': 2,
    });
    expect(info.viewCount, 10);
    expect(info.minutesSaved, 4.5);
    expect(info.segmentCount, 2);

    final empty = UserInfo.fromJson(const {});
    expect(empty.viewCount, 0);
    expect(empty.minutesSaved, 0);
    expect(empty.segmentCount, 0);
  });
}
