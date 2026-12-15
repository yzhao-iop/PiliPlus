import 'dart:async';

import 'package:PiliPlus/http/browser_ua.dart';
import 'package:PiliPlus/http/constants.dart';
import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/http/video.dart';
import 'package:PiliPlus/models/common/video/base_quality.dart';
import 'package:PiliPlus/models/common/video/cdn_type.dart';
import 'package:PiliPlus/models/common/video/video_type.dart';
import 'package:PiliPlus/models/video/play/url.dart' show BaseItem;
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:PiliPlus/utils/video_utils.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show debugPrint, kDebugMode;

/// Picks the fastest CDN for the current network and remembers the result.
///
/// A small range request (256 KiB) is measured against one fixed sample video
/// for each candidate host. Results are cached per network signature (Wi-Fi,
/// cellular, VPN, ...) for [cacheTtl] and refreshed when connectivity changes
/// or when the user switches back to [CDNService.auto].
abstract final class CdnSelector {
  static const Duration cacheTtl = Duration(hours: 12);
  static const Duration probeTimeout = Duration(seconds: 4);
  static const Duration retryCooldown = Duration(minutes: 1);
  static const Duration networkSettleDelay = Duration(milliseconds: 800);
  static const int probeBytes = 256 * 1024;
  static const int minProbeBytes = 32 * 1024;

  /// Hosts observed to be fast on at least one network in the Phase 1 CDN
  /// measurements. Unreliable or 403-only hosts are intentionally omitted.
  static const List<CDNService> candidates = [
    CDNService.hw_08c,
    CDNService.hw_08ct,
    CDNService.hw_08h,
    CDNService.alib,
    CDNService.alio1,
    CDNService.ali,
    CDNService.hwo1,
    CDNService.hwb,
    CDNService.cos,
    CDNService.coso1,
  ];

  static const String _pendingNetwork = 'pending';
  static const String _noNetwork = 'none';

  static bool _initialized = false;
  static bool _networkReady = false;
  static String _networkSignature = _pendingNetwork;
  static CDNService? _best;
  static double? _bestSpeed;
  static String? _bestNetwork;
  static int _measuredAt = 0;
  static DateTime? _lastAttempt;
  static Future<void>? _refreshFuture;
  static Timer? _networkDebounce;
  // Kept for the lifetime of the process; there is no disposal point.
  // ignore: cancel_subscriptions
  static StreamSubscription<List<ConnectivityResult>>? _connectivitySub;
  static final List<CancelToken> _activeTokens = [];
  static int _generation = 0;

  /// Loads the cached choice synchronously so [resolveAuto] can be used by
  /// callers that build playback URLs without waiting.
  static void init() {
    if (_initialized) return;
    _initialized = true;
    _loadCache();
    unawaited(_start());
  }

  /// A short description for settings rows, e.g. "自动选择（当前：08c，5.2MB/s）".
  static String get currentLabel {
    final best = _best;
    if (best == null) return CDNService.auto.desc;
    final name = best.desc.split('（').first;
    final speed = _bestSpeed;
    return speed == null
        ? '自动选择（当前：$name）'
        : '自动选择（当前：$name，${speed.toStringAsFixed(1)}MB/s）';
  }

  /// Returns the concrete CDN for [CDNService.auto] and schedules a refresh
  /// when the cache is stale for the current network. Falls back to
  /// [CDNService.backupUrl] until the first probe succeeds.
  static CDNService resolveAuto() {
    if (!_initialized) init();
    if (_networkReady && _networkSignature != _noNetwork) {
      ensureFresh();
    }
    return _best ?? CDNService.backupUrl;
  }

  /// Called after the user selects a CDN in settings.
  static void onServiceSelected(CDNService service) {
    if (service == CDNService.auto) {
      ensureFresh();
    }
  }

  /// Starts a probe if automatic selection is active, the preference allows
  /// speed tests, and the cached choice is missing or stale for this network.
  static void ensureFresh() {
    if (!_initialized) init();
    if (VideoUtils.cdnService != CDNService.auto) return;
    if (!Pref.cdnSpeedTest) return;
    if (!_networkReady || _networkSignature == _noNetwork) return;
    if (_isFresh()) return;
    if (_refreshFuture != null) return;
    final last = _lastAttempt;
    if (last != null && DateTime.now().difference(last) < retryCooldown) {
      return;
    }
    unawaited(refresh());
  }

  /// Forces a probe now for the current network, joining any in-flight probe.
  static Future<void> refresh() {
    final current = _refreshFuture;
    if (current != null) return current;
    if (!Pref.cdnSpeedTest ||
        !_networkReady ||
        _networkSignature == _noNetwork) {
      return Future.value();
    }
    final future = _probeUntilCurrent();
    _refreshFuture = future;
    unawaited(
      future.whenComplete(() {
        if (identical(_refreshFuture, future)) {
          _refreshFuture = null;
        }
      }),
    );
    return future;
  }

  static bool _isFresh() {
    if (_best == null || _bestNetwork != _networkSignature) return false;
    final age = DateTime.now().millisecondsSinceEpoch - _measuredAt;
    return age >= 0 && age < cacheTtl.inMilliseconds;
  }

  static Future<void> _start() async {
    try {
      _networkSignature = _signatureOf(
        await Connectivity().checkConnectivity(),
      );
    } catch (error) {
      if (kDebugMode) debugPrint('CDN auto connectivity check failed: $error');
      _networkSignature = 'unknown';
    }
    _networkReady = true;

    try {
      _connectivitySub ??= Connectivity().onConnectivityChanged.listen(
        _onConnectivityChanged,
      );
    } catch (error) {
      if (kDebugMode) debugPrint('CDN auto connectivity watch failed: $error');
    }

    if (VideoUtils.cdnService == CDNService.auto) {
      ensureFresh();
    }
  }

  static void _onConnectivityChanged(List<ConnectivityResult> results) {
    final signature = _signatureOf(results);
    if (signature == _networkSignature) return;
    _networkSignature = signature;
    _lastAttempt = null;
    _cancelActiveProbe();
    _networkDebounce?.cancel();
    if (signature == _noNetwork) return;
    _networkDebounce = Timer(networkSettleDelay, () {
      if (_networkSignature == signature) ensureFresh();
    });
  }

  static String _signatureOf(List<ConnectivityResult> results) {
    final names =
        results
            .where((result) => result != ConnectivityResult.none)
            .map((result) => result.name)
            .toList()
          ..sort();
    return names.isEmpty ? _noNetwork : names.join('+');
  }

  static void _cancelActiveProbe() {
    _generation++;
    for (final token in List.of(_activeTokens)) {
      if (!token.isCancelled) token.cancel();
    }
    _activeTokens.clear();
  }

  static Future<void> _probeUntilCurrent() async {
    while (true) {
      final signature = _networkSignature;
      if (!_networkReady || signature == _noNetwork) return;
      await _runProbe(signature);
      if (_networkSignature == signature) return;
    }
  }

  static Future<void> _runProbe(String signature) async {
    _lastAttempt = DateTime.now();
    final generation = ++_generation;
    try {
      final videoItem = await _fetchSample();
      if (videoItem == null ||
          generation != _generation ||
          _networkSignature != signature) {
        return;
      }

      final measured = <(CDNService, double)>[];
      for (final candidate in candidates) {
        if (generation != _generation || _networkSignature != signature) {
          return;
        }
        final speed = await _measure(candidate, videoItem, generation);
        if (speed != null) measured.add((candidate, speed));
      }
      if (generation != _generation || _networkSignature != signature) return;
      if (measured.isEmpty) return;

      measured.sort((a, b) => b.$2.compareTo(a.$2));
      final (best, speed) = measured.first;
      final measuredAt = DateTime.now().millisecondsSinceEpoch;
      _best = best;
      _bestSpeed = speed;
      _bestNetwork = signature;
      _measuredAt = measuredAt;
      await _saveCache(best, speed, measuredAt, signature);
      if (kDebugMode) {
        debugPrint(
          'CDN auto selected ${best.name} (${speed.toStringAsFixed(2)}MB/s) '
          'on $signature',
        );
      }
    } catch (error) {
      if (kDebugMode) debugPrint('CDN auto probe failed: $error');
    }
  }

  static Future<BaseItem?> _fetchSample() async {
    try {
      final result = await VideoHttp.videoUrl(
        cid: 196018899,
        bvid: 'BV1fK4y1t7hj',
        qn: VideoQuality.high1080.code,
        tryLook: false,
        videoType: VideoType.ugc,
      );
      return result.dataOrNull?.dash?.video?.first;
    } catch (error) {
      if (kDebugMode) debugPrint('CDN auto sample failed: $error');
      return null;
    }
  }

  static Future<double?> _measure(
    CDNService service,
    BaseItem videoItem,
    int generation,
  ) async {
    final url = VideoUtils.getCdnUrl(
      videoItem.playUrls,
      defaultCDNService: service,
    );
    final token = CancelToken();
    _activeTokens.add(token);
    final stopwatch = Stopwatch()..start();
    StreamSubscription<List<int>>? subscription;
    try {
      final Response<ResponseBody> response;
      try {
        response = await Request.http11Dio
            .get<ResponseBody>(
              url,
              cancelToken: token,
              options: Options(
                responseType: ResponseType.stream,
                receiveTimeout: probeTimeout,
                sendTimeout: probeTimeout,
                headers: {
                  'user-agent': BrowserUa.pc,
                  'referer': HttpString.baseUrl,
                  'range': 'bytes=0-${probeBytes - 1}',
                },
                validateStatus: (status) => status == 200 || status == 206,
              ),
            )
            .timeout(probeTimeout);
      } on TimeoutException {
        token.cancel();
        return null;
      }
      if (generation != _generation) return null;
      final body = response.data;
      if (body == null) return null;

      final completer = Completer<void>();
      var received = 0;
      void finish() {
        if (!completer.isCompleted) completer.complete();
      }

      void fail(Object error, StackTrace stack) {
        if (!completer.isCompleted) completer.completeError(error, stack);
      }

      subscription = body.stream.listen(
        (chunk) {
          received += chunk.length;
          if (received >= probeBytes) {
            token.cancel();
            finish();
          }
        },
        onError: fail,
        onDone: finish,
        cancelOnError: true,
      );

      final remaining = probeTimeout - stopwatch.elapsed;
      if (remaining > Duration.zero) {
        try {
          await completer.future.timeout(remaining);
        } on TimeoutException {
          token.cancel();
        } catch (_) {
          token.cancel();
          return null;
        }
      } else {
        token.cancel();
      }
      stopwatch.stop();
      if (generation != _generation) return null;
      if (received < minProbeBytes) return null;
      final seconds =
          stopwatch.elapsedMicroseconds / Duration.microsecondsPerSecond;
      if (seconds <= 0) return null;
      return (received / (1024 * 1024)) / seconds;
    } on DioException catch (error) {
      token.cancel();
      if (error.type != DioExceptionType.cancel && kDebugMode) {
        debugPrint(
          'CDN auto probe ${service.name} failed: ${error.type} '
          '${error.message}',
        );
      }
      return null;
    } catch (error) {
      token.cancel();
      if (kDebugMode) {
        debugPrint('CDN auto probe ${service.name} failed: $error');
      }
      return null;
    } finally {
      if (subscription != null) {
        try {
          await subscription.cancel();
        } catch (_) {}
      }
      _activeTokens.remove(token);
    }
  }

  static void _loadCache() {
    try {
      final name = GStorage.setting.get(SettingBoxKey.cdnAutoService);
      if (name is! String) return;
      final service = CDNService.values.asNameMap()[name];
      if (service == null ||
          service == CDNService.auto ||
          service.host == null) {
        return;
      }
      _best = service;
      final speed = GStorage.setting.get(SettingBoxKey.cdnAutoSpeed);
      _bestSpeed = speed is num ? speed.toDouble() : null;
      final measuredAt = GStorage.setting.get(SettingBoxKey.cdnAutoMeasuredAt);
      _measuredAt = measuredAt is int ? measuredAt : 0;
      final network = GStorage.setting.get(SettingBoxKey.cdnAutoNetwork);
      _bestNetwork = network is String ? network : null;
    } catch (error) {
      if (kDebugMode) debugPrint('CDN auto cache load failed: $error');
    }
  }

  static Future<void> _saveCache(
    CDNService best,
    double speed,
    int measuredAt,
    String network,
  ) async {
    try {
      final setting = GStorage.setting;
      await setting.put(SettingBoxKey.cdnAutoService, best.name);
      await setting.put(SettingBoxKey.cdnAutoSpeed, speed);
      await setting.put(SettingBoxKey.cdnAutoMeasuredAt, measuredAt);
      await setting.put(SettingBoxKey.cdnAutoNetwork, network);
    } catch (error) {
      if (kDebugMode) debugPrint('CDN auto cache save failed: $error');
    }
  }
}
