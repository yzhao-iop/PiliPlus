import 'dart:async' show unawaited, Timer, StreamSubscription;
import 'dart:convert' show jsonDecode;
import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:PiliPlus/common/widgets/dialog/report.dart';
import 'package:PiliPlus/common/widgets/flutter/text_field/controller.dart';
import 'package:PiliPlus/common/widgets/glass_dialog.dart';
import 'package:PiliPlus/http/constants.dart';
import 'package:PiliPlus/http/live.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/video.dart';
import 'package:PiliPlus/models/common/super_chat_type.dart';
import 'package:PiliPlus/models/common/video/base_quality.dart';
import 'package:PiliPlus/models/model_owner.dart';
import 'package:PiliPlus/models_new/live/live_danmaku/danmaku_msg.dart';
import 'package:PiliPlus/models_new/live/live_danmaku/live_emote.dart';
import 'package:PiliPlus/models_new/live/live_dm_info/data.dart';
import 'package:PiliPlus/models_new/live/live_info_by_user/medal.dart';
import 'package:PiliPlus/models_new/live/live_info_by_user/shield_user_list.dart';
import 'package:PiliPlus/models_new/live/live_medal_wall/uinfo_medal.dart';
import 'package:PiliPlus/models_new/live/live_room_info_h5/data.dart';
import 'package:PiliPlus/models_new/live/live_room_play_info/codec.dart';
import 'package:PiliPlus/models_new/live/live_room_play_info/stream.dart';
import 'package:PiliPlus/models_new/live/live_superchat/item.dart';
import 'package:PiliPlus/models_new/live/live_trace/data.dart';
import 'package:PiliPlus/pages/common/publish/publish_route.dart';
import 'package:PiliPlus/pages/danmaku/danmaku_model.dart';
import 'package:PiliPlus/pages/fans_medal/controller.dart';
import 'package:PiliPlus/pages/live_room/send_danmaku/view.dart';
import 'package:PiliPlus/pages/video/widgets/header_control.dart';
import 'package:PiliPlus/plugin/pl_player/controller.dart';
import 'package:PiliPlus/plugin/pl_player/models/data_source.dart';
import 'package:PiliPlus/plugin/pl_player/models/data_status.dart';
import 'package:PiliPlus/plugin/pl_player/utils/danmaku_options.dart';
import 'package:PiliPlus/services/logger.dart' show logger;
import 'package:PiliPlus/services/service_locator.dart';
import 'package:PiliPlus/tcp/live.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/accounts/account.dart';
import 'package:PiliPlus/utils/android/bindings.g.dart';
import 'package:PiliPlus/utils/cdn_selector.dart';
import 'package:PiliPlus/utils/connectivity_utils.dart';
import 'package:PiliPlus/utils/danmaku_utils.dart';
import 'package:PiliPlus/utils/duration_utils.dart';
import 'package:PiliPlus/utils/extension/get_ext.dart';
import 'package:PiliPlus/utils/extension/iterable_ext.dart';
import 'package:PiliPlus/utils/extension/rx_ext.dart';
import 'package:PiliPlus/utils/global_data.dart';
import 'package:PiliPlus/utils/live_line_selector.dart';
import 'package:PiliPlus/utils/live_quality_policy.dart';
import 'package:PiliPlus/utils/num_utils.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:PiliPlus/utils/theme_utils.dart';
import 'package:PiliPlus/utils/utils.dart';
import 'package:PiliPlus/utils/video_utils.dart';
import 'package:canvas_danmaku/canvas_danmaku.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:dio/dio.dart' show CancelToken;
import 'package:collection/collection.dart';
import 'package:easy_debounce/easy_throttle.dart';
import 'package:flutter/foundation.dart' show kDebugMode, kReleaseMode;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

part 'package:PiliPlus/pages/live_room/controller_mixin/block.dart';
part 'package:PiliPlus/pages/live_room/controller_mixin/data.dart';
part 'package:PiliPlus/pages/live_room/controller_mixin/dm.dart';
part 'package:PiliPlus/pages/live_room/controller_mixin/dm_stream.dart';
part 'package:PiliPlus/pages/live_room/controller_mixin/dm_trim.dart';
part 'package:PiliPlus/pages/live_room/controller_mixin/like.dart';
part 'package:PiliPlus/pages/live_room/controller_mixin/medal.dart';
part 'package:PiliPlus/pages/live_room/controller_mixin/sc.dart';
part 'package:PiliPlus/pages/live_room/controller_mixin/size.dart';
part 'package:PiliPlus/pages/live_room/controller_mixin/time.dart';
part 'package:PiliPlus/pages/live_room/controller_mixin/trace.dart';

const int _kMaxChatCount = 500;
const int _kTrimCount = _kMaxChatCount + 50;
const int _kSafeTrimIndex = 200;

class LiveRoomController extends GetxController
    with
        _LiveDataMixin,
        _LiveSCMixin,
        _LiveTimeMixin,
        _LiveTraceMixin,
        _LiveMedalMixin,
        _LiveBlockMixin,
        _LiveDMMixin,
        _LiveDMTrimMixin,
        _LiveDMStreamMixin,
        _LiveSizeMixin,
        _LiveLikeMixin {
  LiveRoomController(this.heroTag);
  final String heroTag;

  @override
  int roomId = Get.arguments;

  // Playback recovery, line selection and adaptive quality state.
  bool _pageActive = true;
  bool _switchingSource = false;
  bool _isQueryingLiveUrl = false;
  int _liveGeneration = 0;
  CancelToken? _lineProbeToken;
  StreamSubscription<List<ConnectivityResult>>? _connectivitySub;
  Timer? _networkDebounce;
  Timer? _retryTimer;
  Timer? _qualityMonitor;
  int _retryAttempts = 0;
  int _recoveryAttempts = 0;
  bool _reconnectNoticeShown = false;
  final Set<int> _failedLiveLines = {};
  final RxList<LiveLineMeasurement> liveLineRanking =
      <LiveLineMeasurement>[].obs;
  final RxBool lineProbing = false.obs;
  final RxInt liveUrlIndexRx = 0.obs;
  LiveQuality? _qualityCeiling;
  final List<DateTime> _recentStalls = [];
  DateTime? _stableSince;
  DateTime? _lastQualityProgressAt;
  int _lastQualityPosition = -1;
  DateTime? _upgradeBlockedUntil;

  @override
  bool get isPageActive => _pageActive;
  bool get _autoLineEnabled => VideoUtils.liveCdnUrl == null;
  bool get autoLineEnabled => _autoLineEnabled;
  bool get _autoQualityEnabled => Pref.liveAutoQuality;

  double? liveLineSpeed(int index) {
    for (final entry in liveLineRanking) {
      if (entry.index == index) return entry.speed;
    }
    return null;
  }

  void setPageActive(bool active) {
    if (_pageActive == active) return;
    _pageActive = active;
    if (!active) {
      _networkDebounce?.cancel();
      _retryTimer?.cancel();
      _retryTimer = null;
      _lineProbeToken?.cancel();
      _lineProbeToken = null;
    } else {
      _stableSince = null;
      _lastQualityPosition = -1;
      _lastQualityProgressAt = null;
    }
  }

  CodecItem? get _currentCodec {
    try {
      return stream
          .getOrFirst(streamIndex)
          .format
          .getOrFirst(formatIndex)
          .codec
          .getOrFirst(codecIndex);
    } catch (_) {
      return null;
    }
  }

  List<LiveQuality> _availableQualities() {
    final list = <LiveQuality>[...acceptQnList];
    final current = currentQn.value;
    if (current != null && !list.contains(current)) list.add(current);
    list.sort((a, b) => b.code.compareTo(a.code));
    return list;
  }

  LiveQuality? _normalizeQuality(LiveQuality? desired) =>
      LiveQualityPolicy.normalize(desired, acceptQnList);

  LiveQuality? _lowerQuality(LiveQuality current) =>
      LiveQualityPolicy.lower(current, acceptQnList);

  LiveQuality? _higherQuality(LiveQuality current, LiveQuality ceiling) =>
      LiveQualityPolicy.higher(current, ceiling, acceptQnList);

  Future<bool> _handlePlaybackFailure(String reason) async {
    if (!_pageActive || _switchingSource) return true;
    if (!isLoaded.value) return false;
    final now = DateTime.now();
    _recentStalls.removeWhere(
      (time) => now.difference(time) > const Duration(seconds: 90),
    );
    _recentStalls.add(now);
    _recoveryAttempts++;
    _stableSince = null;
    _lastQualityPosition = -1;
    _lastQualityProgressAt = null;
    _cancelRetryTimer();
    if (kDebugMode || Pref.enableLog) {
      debugPrint(
        '[LiveRoom] failover reason=$reason attempt=$_recoveryAttempts '
        'line=$liveUrlIndex qn=${currentQn.value?.code}',
      );
    }
    if (_tryNextLine(reason)) return true;
    if (_autoQualityEnabled && _recentStalls.length >= 2) {
      final current = currentQn.value;
      final lower = current == null ? null : _lowerQuality(current);
      if (lower != null) {
        _recentStalls.clear();
        await _autoChangeQuality(lower, upgrade: false);
        return true;
      }
    }
    final ok = await _loadLiveUrl(autoFullScreenFlag: false, reconnect: true);
    if (ok) return true;
    _showReconnectNotice();
    _scheduleLiveRetry();
    return true;
  }

  bool _tryNextLine(String reason) {
    if (!_autoLineEnabled) return false;
    final item = _currentCodec;
    if (item == null || item.urlInfo.length <= 1) return false;
    _failedLiveLines.add(liveUrlIndex);
    final next = nextLiveLineIndex(
      current: liveUrlIndex,
      ranked: [for (final entry in liveLineRanking) entry.index],
      failed: _failedLiveLines,
      total: item.urlInfo.length,
    );
    if (next == null) return false;
    unawaited(_switchLiveLine(next, automatic: true, reason: reason));
    return true;
  }

  Future<void> _switchLiveLine(
    int index, {
    required bool automatic,
    required String reason,
  }) async {
    if (_switchingSource) return;
    final item = _currentCodec;
    if (item == null || index < 0 || index >= item.urlInfo.length) return;
    _switchingSource = true;
    _lineProbeToken?.cancel();
    _lineProbeToken = null;
    _liveGeneration++;
    _stableSince = null;
    _lastQualityPosition = -1;
    _lastQualityProgressAt = null;
    try {
      if (automatic) {
        final label = reason == 'speed-test'
            ? '最快线路'
            : item.urlInfo[index].host;
        SmartDialog.showToast(
          reason == 'speed-test' ? '已切换至最快线路' : '线路卡顿，已切换至 $label',
          displayTime: const Duration(seconds: 1),
        );
      }
      await initLiveUrl(
        streamIndex: streamIndex,
        formatIndex: formatIndex,
        codecIndex: codecIndex,
        liveUrlIndex: index,
      );
    } finally {
      _switchingSource = false;
    }
  }

  Future<void> _autoChangeQuality(
    LiveQuality target, {
    required bool upgrade,
  }) async {
    if (_switchingSource) return;
    _switchingSource = true;
    _cancelRetryTimer();
    _failedLiveLines.clear();
    liveLineRanking.clear();
    _lineProbeToken?.cancel();
    _lineProbeToken = null;
    _liveGeneration++;
    _stableSince = null;
    _lastQualityPosition = -1;
    _lastQualityProgressAt = null;
    final previous = currentQn.value;
    currentQn.value = target;
    final now = DateTime.now();
    try {
      final ok = await _loadLiveUrl(
        autoFullScreenFlag: false,
        reconnect: true,
      );
      if (ok) {
        _recentStalls.clear();
        if (upgrade) {
          _upgradeBlockedUntil = null;
        } else {
          _upgradeBlockedUntil = now.add(const Duration(minutes: 5));
        }
        SmartDialog.showToast(
          upgrade ? '网络稳定，已切换至 ${target.desc}' : '网络不稳定，已切换至 ${target.desc}',
          displayTime: const Duration(seconds: 1),
        );
      } else {
        if (previous != null) currentQn.value = previous;
        if (upgrade) {
          _upgradeBlockedUntil = now.add(const Duration(minutes: 10));
        } else {
          _showReconnectNotice();
          _scheduleLiveRetry();
        }
      }
    } finally {
      _switchingSource = false;
    }
  }

  void _cancelRetryTimer() {
    _retryTimer?.cancel();
    _retryTimer = null;
  }

  void _cancelRecovery() {
    _cancelRetryTimer();
    _retryAttempts = 0;
    _recoveryAttempts = 0;
    _reconnectNoticeShown = false;
  }

  void _showReconnectNotice() {
    if (_reconnectNoticeShown) return;
    _reconnectNoticeShown = true;
    SmartDialog.showToast(
      '直播连接中断，正在自动重试',
      displayTime: const Duration(seconds: 2),
    );
  }

  void _scheduleLiveRetry() {
    if (!_pageActive) return;
    _cancelRetryTimer();
    _retryAttempts++;
    final seconds = math.min(15, 1 << math.min(_retryAttempts - 1, 4));
    _retryTimer = Timer(Duration(seconds: seconds), () async {
      if (!_pageActive || !isLoaded.value || _switchingSource) return;
      _switchingSource = true;
      try {
        final ok = await _loadLiveUrl(
          autoFullScreenFlag: false,
          reconnect: true,
        );
        if (!ok) _scheduleLiveRetry();
      } finally {
        _switchingSource = false;
      }
    });
  }

  void _startConnectivityWatch() {
    if (_connectivitySub != null) return;
    try {
      _connectivitySub = Connectivity().onConnectivityChanged.listen(
        _onConnectivityChanged,
      );
    } catch (error) {
      if (kDebugMode) debugPrint('live connectivity watch failed: $error');
    }
  }

  void _onConnectivityChanged(List<ConnectivityResult> results) {
    if (!_pageActive || !isLoaded.value) return;
    _networkDebounce?.cancel();
    _networkDebounce = Timer(const Duration(milliseconds: 700), () {
      if (!_pageActive || !isLoaded.value) return;
      _cancelRecovery();
      _failedLiveLines.clear();
      liveLineRanking.clear();
      _recentStalls.clear();
      _stableSince = null;
      _lastQualityPosition = -1;
      _lastQualityProgressAt = null;
      _lineProbeToken?.cancel();
      _lineProbeToken = null;
      _liveGeneration++;
      unawaited(_reloadAfterNetworkChange());
    });
  }

  Future<void> _reloadAfterNetworkChange() async {
    if (_switchingSource) return;
    final isWiFi = await ConnectivityUtils.isWiFi;
    final desired = LiveQuality.fromCode(
      isWiFi ? Pref.liveQuality : Pref.liveQualityCellular,
    );
    if (_autoQualityEnabled) {
      final normalized = _normalizeQuality(desired) ?? desired;
      _qualityCeiling = normalized;
      final current = currentQn.value;
      if (current != null &&
          normalized.code != current.code &&
          _availableQualities().contains(normalized)) {
        await _autoChangeQuality(
          normalized,
          upgrade: normalized.code > current.code,
        );
        return;
      }
    }
    final ok = await _loadLiveUrl(autoFullScreenFlag: false, reconnect: true);
    if (!ok) {
      _showReconnectNotice();
      _scheduleLiveRetry();
    }
  }

  void _startQualityMonitor() {
    _qualityMonitor ??= Timer.periodic(
      const Duration(seconds: 5),
      (_) => _checkAutoQuality(),
    );
  }

  void _checkAutoQuality() {
    if (!_autoQualityEnabled ||
        !_pageActive ||
        !isLoaded.value ||
        _switchingSource) {
      return;
    }
    final player = plPlayerController;
    if (player.isUserPaused ||
        !player.playerStatus.isPlaying ||
        player.isBuffering.value ||
        player.dataStatus.value != DataStatus.loaded) {
      _stableSince = null;
      _lastQualityProgressAt = null;
      _lastQualityPosition = -1;
      return;
    }
    final now = DateTime.now();
    final pos = player.position.value;
    if (pos != _lastQualityPosition) {
      _lastQualityPosition = pos;
      _lastQualityProgressAt = now;
    }
    final lastProgress = _lastQualityProgressAt;
    if (lastProgress == null ||
        now.difference(lastProgress) > const Duration(seconds: 12)) {
      _stableSince = null;
      return;
    }
    _stableSince ??= now;
    final blockedUntil = _upgradeBlockedUntil;
    if (blockedUntil != null && now.isBefore(blockedUntil)) return;
    if (now.difference(_stableSince!) < const Duration(minutes: 3)) return;
    final current = currentQn.value;
    final ceiling = _normalizeQuality(_qualityCeiling ?? current);
    if (current == null || ceiling == null) return;
    final higher = _higherQuality(current, ceiling);
    if (higher == null) return;
    unawaited(_autoChangeQuality(higher, upgrade: true));
  }

  Future<void> _probeLiveLines(CodecItem item, int generation) async {
    final token = CancelToken();
    _lineProbeToken?.cancel();
    _lineProbeToken = token;
    try {
      final results = await LiveLineSelector.probe(
        item,
        roomId: roomId,
        networkSignature: CdnSelector.currentNetworkSignature,
        cancelToken: token,
      );
      if (token.isCancelled || generation != _liveGeneration || !_pageActive) {
        return;
      }
      liveLineRanking.assignAll(results);
      if (results.isEmpty || !_autoLineEnabled) return;
      final best = results.first.index;
      if (best != liveUrlIndex && best < item.urlInfo.length) {
        await _switchLiveLine(best, automatic: true, reason: 'speed-test');
      }
    } finally {
      if (identical(_lineProbeToken, token)) _lineProbeToken = null;
    }
  }

  /// Re-measures the current room's CDN hosts and switches to the fastest.
  Future<void> reprobeLiveLines() async {
    if (!_autoLineEnabled) {
      SmartDialog.showToast('已手动指定直播 CDN，请先在设置中恢复自动选择');
      return;
    }
    final item = _currentCodec;
    if (item == null || item.urlInfo.length <= 1) {
      SmartDialog.showToast('当前直播间没有可切换的线路');
      return;
    }
    if (lineProbing.value) return;
    final token = CancelToken();
    _lineProbeToken?.cancel();
    _lineProbeToken = token;
    final generation = ++_liveGeneration;
    lineProbing.value = true;
    try {
      final results = await LiveLineSelector.probe(
        item,
        roomId: roomId,
        networkSignature: CdnSelector.currentNetworkSignature,
        cancelToken: token,
        force: true,
      );
      if (token.isCancelled || generation != _liveGeneration || !_pageActive) {
        return;
      }
      liveLineRanking.assignAll(results);
      if (results.isEmpty) {
        SmartDialog.showToast('线路测速失败，继续使用当前线路');
        return;
      }
      final best = results.first.index;
      if (best != liveUrlIndex && best < item.urlInfo.length) {
        await _switchLiveLine(best, automatic: true, reason: 'speed-test');
      } else {
        SmartDialog.showToast('当前已是测速最快线路', displayTime: const Duration(seconds: 1));
      }
    } finally {
      if (identical(_lineProbeToken, token)) _lineProbeToken = null;
      lineProbing.value = false;
    }
  }

  Future<void>? selectLiveUrl({
    required int streamIndex,
    required int formatIndex,
    required int codecIndex,
    required int liveUrlIndex,
  }) {
    _lineProbeToken?.cancel();
    _lineProbeToken = null;
    _liveGeneration++;
    _failedLiveLines.clear();
    _recentStalls.clear();
    _stableSince = null;
    _lastQualityPosition = -1;
    _lastQualityProgressAt = null;
    return initLiveUrl(
      streamIndex: streamIndex,
      formatIndex: formatIndex,
      codecIndex: codecIndex,
      liveUrlIndex: liveUrlIndex,
    );
  }

  @override
  final plPlayerController = PlPlayerController.getInstance(isLive: true);

  void startService({bool startDM = true}) {
    _startLiveTimeTimer();
    _startLiveTraceTimer();
    if (startDM) startLiveMsgStream();
  }

  void stopService({bool stopDM = true}) {
    _stopLiveTimeTimer();
    _stopLiveTraceTimer();
    if (stopDM) stopLiveMsgStream();
  }

  @override
  void onInit() {
    super.onInit();
    plPlayerController.setPlaybackFailover(this, _handlePlaybackFailure);
    _startConnectivityWatch();
    _startQualityMonitor();
    Future.wait(
      [queryLiveUrl(autoFullScreenFlag: true), queryLiveInfoH5()],
    ).whenComplete(_initLiveTraceIfNeeded);
    if (heartbeat.isLogin && !Pref.historyPause) {
      VideoHttp.roomEntryAction(roomId: roomId);
    }
  }

  Future<void>? playerInit({
    bool autoplay = true,
    bool autoFullScreenFlag = false,
  }) {
    if (videoUrl == null) {
      return null;
    }
    return plPlayerController.setDataSource(
      NetworkSource(videoSource: videoUrl!, audioSource: null),
      isLive: true,
      autoplay: autoplay,
      isVertical: isPortrait.value,
      autoFullScreenFlag: autoFullScreenFlag,
    );
  }

  Future<void> queryLiveUrl({bool autoFullScreenFlag = false}) async {
    _cancelRecovery();
    _failedLiveLines.clear();
    _recentStalls.clear();
    liveLineRanking.clear();
    _lineProbeToken?.cancel();
    _lineProbeToken = null;
    _liveGeneration++;
    _qualityCeiling = _normalizeQuality(_qualityCeiling ?? currentQn.value);
    await _loadLiveUrl(
      autoFullScreenFlag: autoFullScreenFlag,
      reconnect: false,
    );
  }

  Future<bool> _loadLiveUrl({
    required bool autoFullScreenFlag,
    required bool reconnect,
  }) async {
    if (_isQueryingLiveUrl) return false;
    _isQueryingLiveUrl = true;
    try {
      currentQn.value ??= .fromCode(
        await ConnectivityUtils.isWiFi
            ? Pref.liveQuality
            : Pref.liveQualityCellular,
      );
      _qualityCeiling ??= currentQn.value;
      final res = await LiveHttp.liveRoomInfo(
        roomId: roomId,
        qn: currentQn.value!.code,
        onlyAudio: plPlayerController.onlyPlayAudio.value,
      );
      if (res case Success(:final response)) {
        if (response.liveStatus != 1) {
          if (!reconnect) _showDialog('当前直播间未开播');
          return false;
        }
        final playurl = response.playurlInfo?.playurl;
        if (playurl == null) {
          if (!reconnect) _showDialog('无法获取播放地址');
          return false;
        }

        // uid
        ruid = response.uid;

        // roomId
        if (response.roomId case final roomId?) {
          this.roomId = roomId;
        }

        // live time
        liveTime.value = response.liveTime;
        _startLiveTimeTimer();

        isPortrait.value = response.isPortrait ?? false;
        stream = playurl.stream;
        _initStreamIndex();
        final item = _currentCodec;
        if (item == null) {
          if (!reconnect) _showDialog('无法获取播放线路');
          return false;
        }
        var targetLine = item.urlInfo.isEmpty
            ? 0
            : liveUrlIndex.clamp(0, item.urlInfo.length - 1);
        List<LiveLineMeasurement>? cachedRanking;
        if (_autoLineEnabled && Pref.cdnSpeedTest && item.urlInfo.length > 1) {
          cachedRanking = LiveLineSelector.cached(
            item,
            roomId: roomId,
            networkSignature: CdnSelector.currentNetworkSignature,
          );
          if (cachedRanking != null && cachedRanking.isNotEmpty) {
            liveLineRanking.assignAll(cachedRanking);
            targetLine = cachedRanking.first.index;
          } else {
            liveLineRanking.clear();
          }
        } else {
          liveLineRanking.clear();
        }
        _lineProbeToken?.cancel();
        _lineProbeToken = null;
        final generation = ++_liveGeneration;
        await Future.wait([
          ?initLiveUrl(
            streamIndex: streamIndex,
            formatIndex: formatIndex,
            codecIndex: codecIndex,
            liveUrlIndex: targetLine,
          ),
          if (!isLoaded.value && isMainLogin) _fetchBlockRules(),
        ]);
        isLoaded.value = true;
        _cancelRetryTimer();
        _retryAttempts = 0;
        _recoveryAttempts = 0;
        _reconnectNoticeShown = false;
        _stableSince = null;
        _lastQualityPosition = -1;
        _lastQualityProgressAt = null;
        _pruneBlockedMessages();
        if (_autoLineEnabled &&
            Pref.cdnSpeedTest &&
            item.urlInfo.length > 1 &&
            cachedRanking == null) {
          unawaited(_probeLiveLines(item, generation));
        }
        return true;
      } else {
        if (!reconnect) _showDialog(res.toString());
        return false;
      }
    } catch (error) {
      if (!reconnect) _showDialog(error.toString());
      return false;
    } finally {
      _isQueryingLiveUrl = false;
    }
  }

  late List<Stream> stream;
  int streamIndex = 0;
  int formatIndex = 0;
  int codecIndex = 0;
  int liveUrlIndex = 0;

  void _initStreamIndex() {
    final pref = Pref.liveStream;
    if (pref != null) {
      try {
        final String protocolName = pref[0];
        final String formatName = pref[1];
        final String codecName = pref[2];
        for (var (i, s) in stream.indexed) {
          if (s.protocolName == protocolName) {
            streamIndex = i;
            for (var (j, f) in s.format.indexed) {
              if (f.formatName == formatName) {
                formatIndex = j;
                for (var (k, c) in f.codec.indexed) {
                  if (c.codecName == codecName) {
                    codecIndex = k;
                    return;
                  }
                }
              }
            }
          }
        }
      } catch (_) {}
    }
  }

  Future<void>? initLiveUrl({
    int streamIndex = 0,
    int formatIndex = 0,
    int codecIndex = 0,
    int liveUrlIndex = 0,
  }) {
    this.streamIndex = streamIndex;
    this.formatIndex = formatIndex;
    this.codecIndex = codecIndex;
    this.liveUrlIndex = liveUrlIndex;

    final CodecItem item = stream
        .getOrFirst(streamIndex)
        .format
        .getOrFirst(formatIndex)
        .codec
        .getOrFirst(codecIndex);
    acceptQnList = item.acceptQn;
    _qualityCeiling = _normalizeQuality(_qualityCeiling ?? item.currentQn);
    // 以服务端返回的码率为准
    currentQn.value = item.currentQn;
    liveUrlIndexRx.value = liveUrlIndex;
    videoUrl = VideoUtils.getLiveCdnUrl(item, index: liveUrlIndex);
    return playerInit()?.whenComplete(_startSizeSub);
  }

  Future<void> queryLiveInfoH5() async {
    final res = await LiveHttp.liveRoomInfoH5(roomId: roomId);
    if (res case Success(:final response)) {
      roomInfoH5.value = response;
      title.value = response.roomInfo?.title ?? '';
      watchedShow.value = response.watchedShow?.textLarge;
      videoPlayerServiceHandler?.onVideoDetailChange(response, roomId, heroTag);
    } else {
      res.toast();
    }
  }

  void _showDialog(String title) {
    showGlassDialog(
      context: Get.context!,
      builder: (_) => GlassAlertDialog(
        title: Text(title),
        actions: [
          TextButton(
            onPressed: Get.back,
            child: Text(
              '关闭',
              style: TextStyle(color: ThemeUtils.theme.colorScheme.outline),
            ),
          ),
          TextButton(
            onPressed: () {
              if (plPlayerController.isDesktopPip) {
                plPlayerController.exitDesktopPip();
              }
              Get
                ..back()
                ..back();
            },
            child: const Text('退出'),
          ),
        ],
      ),
    );
  }

  Future<bool> addBlockKeyword(String raw) async {
    final keyword = raw.trim();
    if (keyword.isEmpty) {
      SmartDialog.showToast('请输入屏蔽关键词');
      return false;
    }
    if (blockKeywords.contains(keyword)) {
      SmartDialog.showToast('该关键词已在屏蔽列表中');
      return false;
    }
    final res = await LiveHttp.addShieldKeyword(keyword: keyword);
    if (res.isSuccess) {
      addBlockKeywordLocal(keyword);
      _pruneBlockedMessages();
      SmartDialog.showToast('已添加屏蔽关键词');
      return true;
    }
    res.toast();
    return false;
  }

  Future<bool> removeBlockKeyword(String keyword) async {
    final res = await LiveHttp.delShieldKeyword(keyword: keyword);
    if (res.isSuccess) {
      removeBlockKeywordLocal(keyword);
      return true;
    }
    res.toast();
    return false;
  }

  Future<bool> blockUser({
    required int uid,
    required String uname,
    bool notify = true,
  }) async {
    if (uid <= 0) return false;
    if (isUserShielded(uid)) {
      if (notify) SmartDialog.showToast('该用户已在直播间屏蔽列表中');
      return true;
    }
    final res = await LiveHttp.liveShieldUser(
      uid: uid,
      roomid: roomId,
      type: 1,
    );
    if (res case Success(:final response)) {
      final name = response.uname.isNotEmpty
          ? response.uname
          : (uname.isNotEmpty ? uname : uid.toString());
      addShieldUser(ShieldUserList(uid: uid, uname: name));
      _pruneBlockedMessages();
      if (notify) SmartDialog.showToast('已屏蔽该用户弹幕');
      return true;
    }
    res.toast();
    return false;
  }

  Future<bool> unshieldUser(ShieldUserList user) async {
    final res = await LiveHttp.liveShieldUser(
      uid: user.uid,
      roomid: roomId,
      type: 0,
    );
    if (res.isSuccess) {
      removeShieldUserByUid(user.uid);
      return true;
    }
    res.toast();
    return false;
  }

  void addLocalBlacklist(int uid, {bool notify = true}) {
    if (uid <= 0) return;
    final already = GlobalData().blackMids.contains(uid);
    Pref.setBlackMid(uid);
    _pruneBlockedMessages();
    if (notify && !already) SmartDialog.showToast('已加入本地黑名单');
  }

  Future<void> addServerBlacklist(int uid, {String? uname}) async {
    if (uid <= 0) return;
    final res = await VideoHttp.relationMod(mid: uid, act: 5, reSrc: 11);
    if (res.isSuccess) {
      Pref.setBlackMid(uid);
      _pruneBlockedMessages();
      SmartDialog.showToast('已加入黑名单');
    } else {
      res.toast();
    }
  }

  void pruneBlockedMessages() => _pruneBlockedMessages();

  void _pruneBlockedMessages() {
    if (messages.isEmpty) return;
    final before = messages.length;
    messages.removeWhere((item) {
      if (item is DanmakuMsg) {
        return isBlocked(item.text, item.extra.mid);
      }
      return false;
    });
    if (messages.length == before) return;
    _trimDmIndex = 0;
    chatSimpleIndex = 0;
    messages.refresh();
    scrollToBottom();
  }

  @override
  void onClose() {
    plPlayerController.setPlaybackFailover(this, null);
    _connectivitySub?.cancel();
    _connectivitySub = null;
    _networkDebounce?.cancel();
    _networkDebounce = null;
    _qualityMonitor?.cancel();
    _qualityMonitor = null;
    _lineProbeToken?.cancel();
    _lineProbeToken = null;
    _cancelRetryTimer();
    stopService();
    super.onClose();
  }

  // 修改画质
  Future<void>? changeQn(LiveQuality qn) {
    if (currentQn.value == qn) {
      return null;
    }
    _cancelRecovery();
    _recentStalls.clear();
    _failedLiveLines.clear();
    liveLineRanking.clear();
    _lineProbeToken?.cancel();
    _lineProbeToken = null;
    _liveGeneration++;
    _stableSince = null;
    _lastQualityPosition = -1;
    _lastQualityProgressAt = null;
    _upgradeBlockedUntil = null;
    final previous = currentQn.value;
    _qualityCeiling = _normalizeQuality(qn) ?? qn;
    currentQn.value = qn;
    return () async {
      final ok = await _loadLiveUrl(
        autoFullScreenFlag: false,
        reconnect: false,
      );
      if (!ok && previous != null) {
        currentQn.value = previous;
      }
    }();
  }

  void toastNotLogin() {
    SmartDialog.showToast('账号未登录');
  }

  /// Whether the send card may open, gated the same way as [onSendDanmaku].
  bool get canSendDanmaku => !kReleaseMode || isMainLogin;

  /// Persists the draft danmaku, whether the panel was a route or a card.
  void _saveDanmaku(List<RichTextItem> msg) {
    if (msg.isEmpty) {
      savedDanmaku?.clear();
      savedDanmaku = null;
    } else {
      savedDanmaku = msg.toList();
    }
  }

  /// The 发弹幕 card, for a trigger that expands it out of itself.
  ///
  /// Same panel and same config as [onSendDanmaku], only hosted by a popover:
  /// [close] dismisses it once the danmaku is sent.
  Widget buildDanmakuPanel({
    required VoidCallback close,
    bool fromEmote = false,
  }) {
    return Theme(
      data: ThemeUtils.darkTheme,
      child: LiveSendDmPanel(
        liveRoomController: this,
        items: savedDanmaku,
        autofocus: !fromEmote,
        panelType: fromEmote ? .emoji : .none,
        embedded: true,
        onClose: close,
        onSave: _saveDanmaku,
      ),
    );
  }

  void onSendDanmaku([bool fromEmote = false]) {
    if (kReleaseMode && !isMainLogin) {
      toastNotLogin();
      return;
    }
    getUserMedal();
    Get.key.currentState!.push(
      PublishRoute(
        barrierColor: Colors.transparent,
        pageBuilder: (context, animation, secondaryAnimation) {
          return Theme(
            data: ThemeUtils.darkTheme,
            child: LiveSendDmPanel(
              liveRoomController: this,
              items: savedDanmaku,
              autofocus: !fromEmote,
              panelType: fromEmote ? .emoji : .none,
              onSave: _saveDanmaku,
            ),
          );
        },
        transitionDuration: fromEmote
            ? const Duration(milliseconds: 400)
            : PlatformUtils.isDesktop
            ? const Duration(milliseconds: 350)
            : const Duration(milliseconds: 400),
      ),
    );
  }

  void onAtUser(DanmakuMsg item) {
    savedDanmaku = [
      RichTextItem.fromStart(
        '@${item.name} ',
        rawText: item.extra.mid.toString(),
        type: .at,
        id: item.extra.id.toString(),
      ),
    ];
    onSendDanmaku();
  }

  void reportSC(SuperChatItem item) {
    if (!isMainLogin) {
      toastNotLogin();
      return;
    }
    autoWrapReportDialog(
      Get.context!,
      ReportOptions.liveDanmakuReport,
      withContent: ReportOptions.liveDanmakuReportCheck,
      contentRequired: ReportOptions.liveDanmakuReportCheck,
      (reasonType, reasonDesc, banUid) {
        return LiveHttp.superChatReport(
          id: item.id,
          roomId: roomId,
          uid: item.uid,
          msg: item.message,
          reason: ReportOptions.liveDanmakuReport['']![reasonType]!,
          ts: item.ts,
          token: item.token,
        );
      },
    );
  }

  void toggleDanmaku() {
    final newVal = !plPlayerController.enableShowLiveDanmaku.rawValue;
    plPlayerController.enableShowLiveDanmaku.value = newVal;
    if (!plPlayerController.tempPlayerConf) {
      GStorage.setting.put(
        SettingBoxKey.enableShowLiveDanmaku,
        newVal,
      );
    }
  }
}
