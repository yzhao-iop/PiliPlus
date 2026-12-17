import 'dart:async' show StreamSubscription, Timer, unawaited;
import 'dart:math' as math;

import 'package:PiliPlus/common/widgets/dialog/simple_dialog_option.dart';
import 'package:PiliPlus/common/widgets/glass_context_menu.dart';
import 'package:PiliPlus/common/widgets/glass_dialog.dart';
import 'package:PiliPlus/common/widgets/glass_overlay.dart';
import 'package:PiliPlus/common/widgets/progress_bar/segment_progress_bar.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/sponsor_block.dart';
import 'package:PiliPlus/models/common/sponsor_block/action_type.dart';
import 'package:PiliPlus/models/common/sponsor_block/segment_model.dart';
import 'package:PiliPlus/models/common/sponsor_block/segment_type.dart';
import 'package:PiliPlus/models/common/sponsor_block/skip_type.dart';
import 'package:PiliPlus/models_new/sponsor_block/segment_item.dart';
import 'package:PiliPlus/utils/duration_utils.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:easy_debounce/easy_throttle.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_design_icons_flutter/material_design_icons_flutter.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';

mixin BlockConfigMixin {
  late final pgcSkipType = Pref.pgcSkipType;
  late final enablePgcSkip = pgcSkipType != SkipType.disable;
  late final enableSponsorBlock = Pref.enableSponsorBlock;
  late final enableBlock = enableSponsorBlock || enablePgcSkip;
  late final blockColor = Pref.blockColor;
  late final blockLimit = Pref.blockLimit * 1000;
  late final blockSettings = Pref.blockSettings;
  late final enableMute = Pref.blockMute;
  late final enableList = blockSettings
      .where((item) => item.second != SkipType.disable)
      .map((item) => item.first.name)
      .toSet();

  Color _getColor(SegmentType segment) => blockColor[segment.index];
}

mixin BlockMixin on GetxController {
  int? _lastBlockPos;
  BlockConfigMixin get blockConfig;
  StreamSubscription<Duration>? _blockListener;
  StreamSubscription<Duration>? get blockListener => _blockListener;
  late final List<SegmentModel> _segmentList = <SegmentModel>[];
  late final RxList<Segment> segmentProgressList = <Segment>[].obs;

  Timer? _skipTimer;
  late final listKey = GlobalKey<AnimatedListState>();
  late final List<Object> listData = [];
  bool _isBlockMuted = false;
  double? _volumeBeforeBlockMute;

  RxString? get videoLabel => null;
  Player? get player;
  bool get autoPlay;
  int? get timeLength;
  bool get preInitPlayer;
  int get currPosInMilliseconds;
  bool get isFullScreen => false;

  bool get isUgc;
  bool get isFileSource => false;
  late final isBlock = isUgc || !blockConfig.enablePgcSkip;

  Future<void> querySponsorBlock({
    required String bvid,
    required int cid,
    int? duration,
  }) async {
    resetBlock();

    final result = await SponsorBlock.getSkipSegments(
      bvid: bvid,
      cid: cid,
      duration: duration,
    );
    switch (result) {
      case Success<List<SegmentItemModel>>(:final response):
        handleSBData(response);
      case Error(:final code) when code != 404:
        if (kDebugMode) {
          result.toast();
        }
      default:
    }
  }

  Future<void> initSkip() async {
    if (isClosed) return;
    if (_segmentList.isNotEmpty) {
      _blockListener?.cancel();
      await player?.stream.buffer.first;
      if (isClosed) return;
      // 播放器加载完成后才拿得到准确时长，此时再更新进度条
      _updateSegmentProgress();
      _blockListener = player?.stream.position.listen(_onPosChanged);
    }
  }

  void _onPosChanged(Duration position) {
    final msPos = position.inMilliseconds;
    _updateBlockMute(msPos);
    final currentPos = position.inSeconds;
    if (currentPos != _lastBlockPos) {
      _lastBlockPos = currentPos;
      for (SegmentModel item in _segmentList) {
        if (item.actionType != ActionType.skip) {
          continue;
        }
        if (msPos >= item.segment.$1 && msPos < item.segment.$2) {
          switch (item.skipType) {
            case SkipType.alwaysSkip:
              onSkip(item);
              break;
            case SkipType.skipOnce:
              if (!item.hasSkipped) {
                item.hasSkipped = true;
                onSkip(item);
              }
              break;
            case SkipType.skipManually:
              if (!item.hasSkipped) {
                item.hasSkipped = true;
                onAddItem(item);
              }
              break;
            default:
              break;
          }
          break;
        } else {
          switch (item.skipType) {
            case .skipManually:
              item.hasSkipped = false;
            default:
          }
        }
      }
    }
  }

  /// 根据当前位置更新静音类片段的状态，并在需要时静音/恢复播放器音量。
  void _updateBlockMute(int msPos) {
    if (!blockConfig.enableMute) {
      if (_isBlockMuted) {
        for (final item in _segmentList) {
          item.isMuted = false;
        }
        unawaited(_syncBlockMute());
      }
      return;
    }
    for (final item in _segmentList) {
      if (item.actionType != ActionType.mute) {
        continue;
      }
      final inside = msPos >= item.segment.$1 && msPos < item.segment.$2;
      if (!inside) {
        if (item.isMuted) {
          item.isMuted = false;
        }
        if (item.skipType == SkipType.skipManually && item.hasSkipped) {
          item.hasSkipped = false;
        }
        continue;
      }
      switch (item.skipType) {
        case SkipType.alwaysSkip:
          if (!item.isMuted) {
            item.isMuted = true;
            _muteToast(item);
          }
          break;
        case SkipType.skipOnce:
          if (!item.hasSkipped) {
            item
              ..hasSkipped = true
              ..isMuted = true;
            _muteToast(item);
          }
          break;
        case SkipType.skipManually:
          if (!item.hasSkipped) {
            item.hasSkipped = true;
            onAddItem(item);
          }
          break;
        case SkipType.showOnly:
        case SkipType.disable:
          break;
      }
    }
    final shouldMute = _segmentList.any(
      (item) => item.actionType == ActionType.mute && item.isMuted,
    );
    if (shouldMute != _isBlockMuted) {
      unawaited(_syncBlockMute());
    }
  }

  Future<void> _syncBlockMute() async {
    final shouldMute =
        blockConfig.enableMute &&
        _segmentList.any(
          (item) => item.actionType == ActionType.mute && item.isMuted,
        );
    if (shouldMute == _isBlockMuted) {
      return;
    }
    final p = player;
    if (p == null) {
      if (!shouldMute) {
        _isBlockMuted = false;
        _volumeBeforeBlockMute = null;
      }
      return;
    }
    if (shouldMute) {
      _volumeBeforeBlockMute ??= p.state.volume;
      _isBlockMuted = true;
      try {
        await p.setVolume(0);
      } catch (_) {}
    } else {
      _isBlockMuted = false;
      final volume = _volumeBeforeBlockMute;
      _volumeBeforeBlockMute = null;
      if (volume != null) {
        try {
          await p.setVolume(volume);
        } catch (_) {}
      }
    }
  }

  void _clearBlockMuteFlags() {
    for (final item in _segmentList) {
      item.isMuted = false;
    }
    if (_isBlockMuted) {
      unawaited(_syncBlockMute());
    }
  }

  void handleSBData(List<SegmentItemModel> list, {num? duration}) {
    if (isClosed) return;

    if (list.isNotEmpty) {
      try {
        final totalDuration = _resolveDuration(
          duration ?? list.first.videoDuration,
        );
        // segmentList
        final segments = <SegmentModel>[];
        for (final item in list) {
          if (!blockConfig.enableList.contains(item.category) ||
              item.segment.length < 2 ||
              item.segment[1] < item.segment[0] ||
              SegmentType.tryParse(item.category) == null) {
            continue;
          }
          if (item.actionType case final action?) {
            if (!ActionType.values.any((e) => e.name == action)) {
              continue;
            }
          }
          try {
            final segmentModel = SegmentModel.fromItemModel(
              item,
              isBlock ? blockConfig : null,
            );
            if (segmentModel.actionType == ActionType.full ||
                segmentModel.segment == const (0, 0)) {
              if (videoLabel case final label?) {
                label.value +=
                    '${label.value.isNotEmpty ? '/' : ''}${segmentModel.segmentType.title}';
              }
            }
            segments.add(segmentModel);
          } catch (e) {
            if (kDebugMode) {
              debugPrint('failed to parse sponsorblock segment: $e');
            }
          }
        }
        _segmentList.addAll(segments);

        // _segmentProgressList
        _updateSegmentProgress(totalDuration);

        if (_blockListener == null && (autoPlay || preInitPlayer)) {
          initSkip();
        }
      } catch (e) {
        if (kDebugMode) debugPrint('failed to parse sponsorblock: $e');
      }
    }
  }

  /// 社区版接口不返回 videoDuration，回退到播放器时长
  num? _resolveDuration(num? videoDuration) {
    if (videoDuration != null && videoDuration > 0) {
      return videoDuration;
    }
    try {
      final length = timeLength;
      if (length != null && length > 0) {
        return length;
      }
    } catch (_) {}
    final length = player?.state.duration.inMilliseconds;
    return length != null && length > 0 ? length : null;
  }

  void _updateSegmentProgress([num? duration]) {
    final totalDuration = _resolveDuration(duration);
    if (totalDuration == null || totalDuration <= 0) return;
    segmentProgressList.assignAll(
      _segmentList
          .where(
            (e) =>
                (e.actionType == ActionType.skip ||
                    e.actionType == ActionType.mute) &&
                !e.segment.isEq,
          )
          .map((e) {
            double start = (e.segment.$1 / totalDuration).clamp(0.0, 1.0);
            double end = (e.segment.$2 / totalDuration).clamp(0.0, 1.0);
            return Segment(
              start: start,
              end: end,
              color: blockConfig._getColor(e.segmentType),
            );
          }),
    );
  }

  void onAddItem(Object item) {
    if (listData.contains(item)) return;
    listData.insert(0, item);
    listKey.currentState?.insertItem(0);
    _skipTimer ??= Timer.periodic(const Duration(seconds: 4), (_) {
      if (listData.isNotEmpty) {
        onRemoveItem(listData.length - 1, listData.last);
      }
    });
  }

  void onRemoveItem(int index, Object item) {
    EasyThrottle.throttle(
      'onRemoveItem',
      const Duration(milliseconds: 500),
      () {
        try {
          listData.removeAt(index);
          if (listData.isEmpty) {
            _stopSkipTimer();
          }
          listKey.currentState?.removeItem(
            index,
            (context, animation) => buildItem(item, animation),
          );
        } catch (_) {}
      },
    );
  }

  Widget buildItem(Object item, Animation<double> animation) =>
      throw UnimplementedError();

  void _stopSkipTimer() {
    if (_skipTimer != null) {
      _skipTimer!.cancel();
      _skipTimer = null;
    }
  }

  Future<void>? seekTo(Duration duration);

  void _skipToast(SegmentModel item) {
    if (autoPlay && Pref.blockToast) {
      _showBlockToast('已跳过${item.segmentType.shortTitle}片段');
    }
    if (isBlock && Pref.blockTrack && item.uuid.isNotEmpty) {
      SponsorBlock.viewedVideoSponsorTime(item.uuid);
    }
  }

  void _muteToast(SegmentModel item) {
    if (autoPlay && Pref.blockToast) {
      _showBlockToast('已静音${item.segmentType.shortTitle}片段');
    }
    if (isBlock && Pref.blockTrack && item.uuid.isNotEmpty) {
      SponsorBlock.viewedVideoSponsorTime(item.uuid);
    }
  }

  Future<void> onSkip(SegmentModel item, {bool isSkip = true}) async {
    if (item.actionType == ActionType.mute && isSkip) {
      if (!blockConfig.enableMute) {
        return;
      }
      item
        ..hasSkipped = true
        ..isMuted = true;
      _muteToast(item);
      await _syncBlockMute();
      return;
    }
    try {
      await seekTo(Duration(milliseconds: item.segment.$2));
      if (isSkip) {
        _skipToast(item);
      } else {
        _showBlockToast('已跳至${item.segmentType.shortTitle}');
      }
    } catch (e) {
      if (kDebugMode) debugPrint('failed to skip: $e');
      if (isSkip) {
        _showBlockToast('${item.segmentType.shortTitle}片段跳过失败');
      } else {
        _showBlockToast('跳转失败');
      }
    }
  }

  void _showBlockToast(String msg) {
    SmartDialog.showToast(
      msg,
      alignment: isFullScreen ? const Alignment(0, 0.7) : null,
    );
  }

  /// The vote menu, anchored at the row that opened it.
  ///
  /// The segment list is a content dialog, so its row is gone by the time this
  /// opens; [anchor] is the row's box captured before that dialog closed, and
  /// the platter grows out of it like every other menu.
  void _showVoteDialog(SegmentModel segment, Rect anchor) {
    if (segment.uuid.isEmpty) {
      _showBlockToast('该片段不支持投票');
      return;
    }
    final items = [
      AppContextMenuItem('赞成票', onPressed: () => _doVote(segment.uuid, 1)),
      AppContextMenuItem('反对票', onPressed: () => _doVote(segment.uuid, 0)),
      AppContextMenuItem(
        '更改类别',
        onPressed: () => _showCategoryDialog(segment, anchor),
      ),
    ];
    showAnchoredMenuOr(
      context: Get.context!,
      targetRect: anchor,
      items: items,
      fallback: () => showGlassDialog(
        context: Get.context!,
        builder: (context) => GlassSimpleDialog(
          clipBehavior: .hardEdge,
          contentPadding: const .symmetric(vertical: 10),
          children: [
            for (final item in items)
              DialogOption(
                child: Text(item.label, style: const TextStyle(fontSize: 14)),
                onPressed: () {
                  Get.back();
                  item.onPressed?.call();
                },
              ),
          ],
        ),
      ),
    );
  }

  void _doVote(String uuid, int type) => SponsorBlock.voteOnSponsorTime(
    uuid: uuid,
    type: type,
  ).then((i) => SmartDialog.showToast(i.isSuccess ? '投票成功' : '投票失败: $i'));

  void _showCategoryDialog(SegmentModel segment, Rect anchor) {
    // 服务端只接受与片段操作类型匹配的类别
    final types = SegmentType.values
        .where(
          (item) =>
              item != segment.segmentType &&
              item.toActionType.contains(segment.actionType),
        )
        .toList();
    void vote(SegmentType item) => SponsorBlock.voteOnSponsorTime(
      uuid: segment.uuid,
      category: item,
    ).then(
      (i) => SmartDialog.showToast('类别更改${i.isSuccess ? '成功' : '失败: $i'}'),
    );
    showAnchoredMenuOr(
      context: Get.context!,
      targetRect: anchor,
      items: [
        for (final item in types)
          AppContextMenuItem(
            item.title,
            leading: Container(
              height: 10,
              width: 10,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: blockConfig._getColor(item),
              ),
            ),
            onPressed: () => vote(item),
          ),
      ],
      fallback: () => showGlassDialog(
        context: Get.context!,
        builder: (context) => GlassAdaptive(
          material: (context) => GlassSimpleDialog(
            clipBehavior: .hardEdge,
            contentPadding: const .symmetric(vertical: 10),
            children: types
                .map(
                  (item) => ListTile(
                    dense: true,
                    onTap: () {
                      Get.back();
                      vote(item);
                    },
                    title: Text.rich(
                      TextSpan(
                        children: [
                          WidgetSpan(
                            alignment: PlaceholderAlignment.middle,
                            child: Container(
                              height: 10,
                              width: 10,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: blockConfig._getColor(item),
                              ),
                            ),
                            style: const TextStyle(fontSize: 14, height: 1),
                          ),
                          TextSpan(
                            text: ' ${item.title}',
                            style: const TextStyle(fontSize: 14, height: 1),
                          ),
                        ],
                      ),
                    ),
                  ),
                )
                .toList(),
          ),
          glass: (context) => GlassSimpleDialog(
            clipBehavior: .hardEdge,
            contentPadding: const .symmetric(vertical: 8),
            children: types
                .map(
                  (item) => SettingOverlayRow(
                    title: item.title,
                    icon: Container(
                      height: 10,
                      width: 10,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: blockConfig._getColor(item),
                      ),
                    ),
                    onTap: () {
                      Get.back();
                      vote(item);
                    },
                  ),
                )
                .toList(),
          ),
        ),
      ),
    );
  }

  void showSBDetail() {
    showGlassDialog(
      context: Get.context!,
      builder: (context) => GlassAdaptive(
        material: (context) => GlassSimpleDialog(
          clipBehavior: .hardEdge,
          contentPadding: const .symmetric(vertical: 10),
          children: _segmentList
              .map(
                (item) => Builder(
                  builder: (rowContext) => ListTile(
                    onTap: () {
                      final anchor = contextMenuRectOf(rowContext);
                      Get.back();
                      if (isBlock) {
                        _showVoteDialog(item, anchor);
                      }
                    },
                    dense: true,
                    title: Text.rich(
                      TextSpan(
                        children: [
                          WidgetSpan(
                            alignment: PlaceholderAlignment.middle,
                            child: Container(
                              height: 10,
                              width: 10,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: blockConfig._getColor(item.segmentType),
                              ),
                            ),
                            style: const TextStyle(fontSize: 14, height: 1),
                          ),
                          TextSpan(
                            text: ' ${item.segmentType.title}',
                            style: const TextStyle(fontSize: 14, height: 1),
                          ),
                        ],
                      ),
                    ),
                    contentPadding: const EdgeInsets.only(left: 16, right: 8),
                    subtitle: Text(
                      '${DurationUtils.formatDuration(item.segment.$1 / 1000)} 至 ${DurationUtils.formatDuration(item.segment.$2 / 1000)}',
                      style: const TextStyle(fontSize: 13),
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          item.skipType.label,
                          style: const TextStyle(fontSize: 13),
                        ),
                        if (item.segment.$2 != 0)
                          SizedBox(
                            width: 36,
                            height: 36,
                            child: IconButton(
                              tooltip:
                                  item.actionType == ActionType.mute &&
                                      item.skipType != SkipType.showOnly &&
                                      blockConfig.enableMute
                                  ? '静音此片段'
                                  : item.skipType == SkipType.showOnly
                                  ? '跳至此片段'
                                  : '跳过此片段',
                              onPressed: () {
                                Get.back();
                                onSkip(
                                  item,
                                  isSkip: item.skipType != SkipType.showOnly,
                                );
                              },
                              style: IconButton.styleFrom(
                                padding: EdgeInsets.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              icon: Icon(
                                item.actionType == ActionType.mute &&
                                        item.skipType != SkipType.showOnly &&
                                        blockConfig.enableMute
                                    ? Icons.volume_off
                                    : item.skipType == SkipType.showOnly
                                    ? Icons.my_location
                                    : MdiIcons.debugStepOver,
                                size: 18,
                                color: ColorScheme.of(
                                  context,
                                ).onSurface.withValues(alpha: 0.7),
                              ),
                            ),
                          )
                        else
                          const SizedBox(width: 10),
                      ],
                    ),
                  ),
                ),
              )
              .toList(),
        ),
        glass: (context) => GlassSimpleDialog(
          clipBehavior: .hardEdge,
          contentPadding: const .symmetric(vertical: 8),
          children: _segmentList
              .map(
                (item) => Builder(
                  builder: (rowContext) => SettingOverlayRow(
                    title: item.segmentType.title,
                    icon: Container(
                      height: 10,
                      width: 10,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: blockConfig._getColor(item.segmentType),
                      ),
                    ),
                    subtitle:
                        '${DurationUtils.formatDuration(item.segment.$1 / 1000)} 至 ${DurationUtils.formatDuration(item.segment.$2 / 1000)}',
                    onTap: () {
                      final anchor = contextMenuRectOf(rowContext);
                      Get.back();
                      if (isBlock) {
                        _showVoteDialog(item, anchor);
                      }
                    },
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          item.skipType.label,
                          style: const TextStyle(fontSize: 13),
                        ),
                        if (item.segment.$2 != 0)
                          SizedBox(
                            width: 36,
                            height: 36,
                            child: IconButton(
                              tooltip:
                                  item.actionType == ActionType.mute &&
                                      item.skipType != SkipType.showOnly &&
                                      blockConfig.enableMute
                                  ? '静音此片段'
                                  : item.skipType == SkipType.showOnly
                                  ? '跳至此片段'
                                  : '跳过此片段',
                              onPressed: () {
                                Get.back();
                                onSkip(
                                  item,
                                  isSkip: item.skipType != SkipType.showOnly,
                                );
                              },
                              style: IconButton.styleFrom(
                                padding: EdgeInsets.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              icon: Icon(
                                item.actionType == ActionType.mute &&
                                        item.skipType != SkipType.showOnly &&
                                        blockConfig.enableMute
                                    ? Icons.volume_off
                                    : item.skipType == SkipType.showOnly
                                    ? Icons.my_location
                                    : MdiIcons.debugStepOver,
                                size: 18,
                                color: ColorScheme.of(
                                  context,
                                ).onSurface.withValues(alpha: 0.7),
                              ),
                            ),
                          )
                        else
                          const SizedBox(width: 10),
                      ],
                    ),
                  ),
                ),
              )
              .toList(),
        ),
      ),
    );
  }

  void cancelBlockListener() {
    if (_blockListener != null) {
      _blockListener!.cancel();
      _blockListener = null;
    }
    _clearBlockMuteFlags();
  }

  void resetBlock() {
    cancelBlockListener();
    _lastBlockPos = null;
    videoLabel?.value = '';
    _segmentList.clear();
    segmentProgressList.clear();
  }

  Duration? getFirstSegment([int pos = 0]) {
    for (var i in _segmentList..sort()) {
      if (i.actionType != ActionType.skip) {
        continue;
      }
      final (start, end) = i.segment;
      if (start == end) {
        continue;
      } else if (start - pos < 100) {
        if (switch (i.skipType) {
          .alwaysSkip => true,
          .skipOnce => !i.hasSkipped,
          _ => false,
        }) {
          _skipToast(i);
          i.hasSkipped = true;
          pos = math.max(pos, i.segment.$2);
        }
      } else {
        break;
      }
    }
    if (pos != 0) {
      return Duration(milliseconds: pos);
    }
    return null;
  }

  @override
  void onClose() {
    _stopSkipTimer();
    if (blockConfig.enableBlock) {
      resetBlock();
    }
    super.onClose();
  }
}
