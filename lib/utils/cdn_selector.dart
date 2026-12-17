import 'dart:async';
import 'dart:convert' show jsonDecode, jsonEncode;

import 'package:PiliPlus/http/browser_ua.dart';
import 'package:PiliPlus/http/constants.dart';
import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/http/video.dart';
import 'package:PiliPlus/models/common/video/base_quality.dart';
import 'package:PiliPlus/models/common/video/cdn_type.dart';
import 'package:PiliPlus/models/common/video/video_type.dart';
import 'package:PiliPlus/models/video/play/url.dart' show BaseItem;
import 'package:PiliPlus/services/logger.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:PiliPlus/utils/video_utils.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart'
    show ValueNotifier, debugPrint, visibleForTesting;

typedef CdnRankEntry = ({CDNService service, double speed});

/// One network signature's cached probe result.
@visibleForTesting
class CdnNetworkCacheEntry {
  const CdnNetworkCacheEntry({
    required this.best,
    required this.speed,
    required this.measuredAt,
    required this.ranking,
  });

  final CDNService best;
  final double? speed;
  final int measuredAt;
  final List<CdnRankEntry> ranking;

  Map<String, dynamic> toJson() => {
    'best': best.name,
    if (speed != null) 'speed': speed,
    'measuredAt': measuredAt,
    'ranking': [
      for (final entry in ranking)
        {'service': entry.service.name, 'speed': entry.speed},
    ],
  };

  static CdnNetworkCacheEntry? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final services = CDNService.values.asNameMap();
    final best = services[raw['best']];
    if (best == null || best == CDNService.auto || best.host == null) {
      return null;
    }
    final measuredAt = raw['measuredAt'];
    if (measuredAt is! int || measuredAt <= 0) return null;
    final rawSpeed = raw['speed'];
    final speed = rawSpeed is num && rawSpeed.isFinite && rawSpeed >= 0
        ? rawSpeed.toDouble()
        : null;
    final ranking = <CdnRankEntry>[];
    if (raw['ranking'] is List) {
      for (final item in raw['ranking'] as List) {
        if (item is! Map) continue;
        final service = services[item['service']];
        final value = item['speed'];
        if (service == null ||
            service == CDNService.auto ||
            service.host == null ||
            value is! num ||
            !value.isFinite ||
            value < 0) {
          continue;
        }
        ranking.add((service: service, speed: value.toDouble()));
      }
    }
    if (ranking.isEmpty && speed != null) {
      ranking.add((service: best, speed: speed));
    }
    return CdnNetworkCacheEntry(
      best: best,
      speed: speed,
      measuredAt: measuredAt,
      ranking: List.unmodifiable(ranking),
    );
  }
}

@visibleForTesting
String encodeCdnNetworkCache(Map<String, CdnNetworkCacheEntry> cache) {
  return jsonEncode({
    for (final entry in cache.entries) entry.key: entry.value.toJson(),
  });
}

@visibleForTesting
Map<String, CdnNetworkCacheEntry> decodeCdnNetworkCache(Object? raw) {
  if (raw is! String || raw.isEmpty) return {};
  try {
    final decoded = jsonDecode(raw);
    if (decoded is! Map) return {};
    final result = <String, CdnNetworkCacheEntry>{};
    decoded.forEach((key, value) {
      if (key is! String || key.isEmpty) return;
      final entry = CdnNetworkCacheEntry.fromJson(value);
      if (entry != null) result[key] = entry;
    });
    return result;
  } catch (_) {
    return {};
  }
}

/// Returns the next host that has not failed in this session.
///
/// Measured ranking comes first, then the backup URL and the known candidate
/// list as a safety net when a probe has not run yet.
@visibleForTesting
CDNService? nextCdnCandidate({
  required CDNService current,
  required List<CDNService> ranked,
  required Set<CDNService> failed,
  required List<CDNService> fallbackCandidates,
}) {
  final seen = <CDNService>{current};
  final ordered = <CDNService>[];
  for (final service in [
    ...ranked,
    CDNService.backupUrl,
    ...fallbackCandidates,
  ]) {
    if (service == CDNService.auto || service == CDNService.baseUrl) continue;
    if (seen.add(service)) ordered.add(service);
  }
  for (final service in ordered) {
    if (!failed.contains(service)) return service;
  }
  return null;
}

/// Picks the fastest CDN for the current network and remembers the result.
///
/// A small range request (256 KiB) is measured against one fixed sample video
/// for each candidate host. Rankings are cached per network signature (Wi-Fi,
/// cellular, VPN, ...) for [cacheTtl] and refreshed when connectivity changes
/// or when the user switches back to [CDNService.auto].
abstract final class CdnSelector {
  static const Duration cacheTtl = Duration(hours: 12);
  static const Duration probeTimeout = Duration(seconds: 4);
  static const Duration retryCooldown = Duration(minutes: 1);
  static const Duration networkSettleDelay = Duration(milliseconds: 800);
  static const int probeBytes = 256 * 1024;
  static const int minProbeBytes = 32 * 1024;
  static const int _maxNetworkCacheEntries = 8;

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

  /// Concise diagnostics are printed to logcat in release builds too when the
  /// app log preference is enabled, so probe timing and selected CDN can be
  /// inspected without a debug build.
  static void _log(String message) {
    if (Pref.enableLog) debugPrint('[CdnSelector] $message');
  }

  /// Persists one compact probe summary for the in-app log page. Granular
  /// lines stay on logcat; the file keeps network changes reviewable later.
  static void _persist(String message) {
    if (!Pref.enableLog) return;
    unawaited(
      LoggerUtils.appendNetworkLog(
        '[CdnSelector] $message',
        source: 'CdnSelector',
      ),
    );
  }

  /// Increments whenever the selected host or speed changes, so visible
  /// subtitles can refresh without re-entering the page.
  static final ValueNotifier<int> revision = ValueNotifier(0);

  static void _notify() {
    revision.value++;
  }

  static bool _initialized = false;
  static bool _networkReady = false;
  static String _networkSignature = _pendingNetwork;
  static CDNService? _best;
  static double? _bestSpeed;
  static String? _bestNetwork;
  static int _measuredAt = 0;
  static List<CdnRankEntry> _ranked = const [];
  static final Set<CDNService> _sessionFailed = {};
  static final Map<String, CdnNetworkCacheEntry> _networkCache = {};
  static DateTime? _lastAttempt;
  static Future<void>? _refreshFuture;
  static Timer? _networkDebounce;
  // Kept for the lifetime of the process; there is no disposal point.
  // ignore: cancel_subscriptions
  static StreamSubscription<List<ConnectivityResult>>? _connectivitySub;
  static final List<CancelToken> _activeTokens = [];
  static int _generation = 0;

  /// Loads the cached choices synchronously so [resolveAuto] can be used by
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

  /// The concrete host currently selected by automatic mode.
  static CDNService get currentService => _best ?? CDNService.backupUrl;

  /// Measured candidates for the current network, fastest first.
  static List<CDNService> get rankedServices => [
    for (final entry in _ranked) entry.service,
  ];

  /// Network signature used for cache keys, e.g. `wifi` or `mobile+vpn`.
  static String get currentNetworkSignature => _networkSignature;

  /// Detects the network signature without starting a speed probe.
  static Future<String> detectNetworkSignature() async {
    try {
      return _signatureOf(await Connectivity().checkConnectivity());
    } catch (_) {
      return 'unknown';
    }
  }

  /// Returns the concrete CDN for [CDNService.auto] and schedules a refresh
  /// when the cache is stale for the current network. Falls back to
  /// [CDNService.backupUrl] until the first probe succeeds.
  static CDNService resolveAuto() {
    if (!_initialized) init();
    if (_networkReady && _networkSignature != _noNetwork) {
      ensureFresh();
    }
    return currentService;
  }

  /// Called after the user selects a CDN in settings.
  static void onServiceSelected(CDNService service) {
    if (service == CDNService.auto) {
      ensureFresh();
    }
  }

  /// Picks the next ranked host after the current one stalls or fails.
  ///
  /// Only automatic mode participates; a manually chosen CDN stays fixed.
  /// Failed hosts are remembered for this process/network so repeated stalls
  /// do not bounce back to a host that already failed.
  static CDNService? failover({String reason = 'stall'}) {
    if (VideoUtils.cdnService != CDNService.auto) return null;
    if (!_initialized) init();
    final current = _best ?? CDNService.backupUrl;
    _sessionFailed.add(current);
    final next = nextCdnCandidate(
      current: current,
      ranked: rankedServices,
      failed: _sessionFailed,
      fallbackCandidates: candidates,
    );
    if (next == null) {
      _log(
        'failover exhausted current=${current.name} '
        'reason=$reason network=$_networkSignature',
      );
      _persist(
        'failover exhausted current=${current.name} '
        'reason=$reason network=$_networkSignature',
      );
      return null;
    }
    final speed = _speedOf(next);
    _best = next;
    _bestSpeed = speed;
    _notify();
    final detail = speed == null
        ? ''
        : ' speed=${speed.toStringAsFixed(3)}MB/s';
    _log(
      'failover from=${current.name} to=${next.name}$detail '
      'reason=$reason network=$_networkSignature',
    );
    _persist(
      'failover from=${current.name} to=${next.name}$detail '
      'reason=$reason network=$_networkSignature',
    );
    return next;
  }

  static double? _speedOf(CDNService service) {
    for (final entry in _ranked) {
      if (entry.service == service) return entry.speed;
    }
    return null;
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
      _log('connectivity check failed: $error');
      _networkSignature = 'unknown';
    }
    _networkReady = true;
    _applyNetworkCache(_networkSignature);
    _log(
      'network=$_networkSignature cache=${_best?.name ?? "none"}/${_bestNetwork ?? "-"} '
      'speed=${_bestSpeed?.toStringAsFixed(3) ?? "-"} '
      'ranked=${_ranked.length} selected=${VideoUtils.cdnService.name}',
    );

    try {
      _connectivitySub ??= Connectivity().onConnectivityChanged.listen(
        _onConnectivityChanged,
      );
    } catch (error) {
      _log('connectivity watch failed: $error');
    }

    if (VideoUtils.cdnService == CDNService.auto) {
      ensureFresh();
    }
  }

  static void _onConnectivityChanged(List<ConnectivityResult> results) {
    final signature = _signatureOf(results);
    if (signature == _networkSignature) return;
    _log('connectivity $_networkSignature -> $signature');
    _networkSignature = signature;
    _lastAttempt = null;
    _sessionFailed.clear();
    _cancelActiveProbe();
    _networkDebounce?.cancel();
    if (signature == _noNetwork) return;
    _applyNetworkCache(signature);
    _networkDebounce = Timer(networkSettleDelay, () {
      if (_networkSignature == signature) ensureFresh();
    });
  }

  static void _applyNetworkCache(String signature) {
    final entry = _networkCache[signature];
    if (entry != null) {
      _best = entry.best;
      _bestSpeed = entry.speed;
      _measuredAt = entry.measuredAt;
      _bestNetwork = signature;
      _ranked = List.of(entry.ranking);
      _sessionFailed.clear();
      _notify();
      _log(
        'cache restored network=$signature best=${entry.best.name} '
        'speed=${entry.speed?.toStringAsFixed(3) ?? "-"} '
        'ranked=${entry.ranking.length}',
      );
      return;
    }
    if (_bestNetwork != null && _bestNetwork != signature) {
      _log(
        'cache miss network=$signature clearing previous=${_bestNetwork!}',
      );
      _best = null;
      _bestSpeed = null;
      _bestNetwork = null;
      _measuredAt = 0;
      _ranked = const [];
      _sessionFailed.clear();
      _notify();
    }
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
    _log(
      'probe start network=$signature auto=${VideoUtils.cdnService == CDNService.auto} '
      'speedTest=${Pref.cdnSpeedTest} candidates=${candidates.length}',
    );
    try {
      final videoItem = await _fetchSample();
      if (videoItem == null ||
          generation != _generation ||
          _networkSignature != signature) {
        _log('probe aborted network=$signature sample=${videoItem != null}');
        _persist(
          'probe aborted network=$signature sample=${videoItem != null}',
        );
        return;
      }

      final measured = <(CDNService, double)>[];
      final candidateLines = <String>[];
      for (final candidate in candidates) {
        if (generation != _generation || _networkSignature != signature) {
          return;
        }
        final (speed, detail) = await _measure(
          candidate,
          videoItem,
          generation,
        );
        candidateLines.add('${candidate.name} $detail');
        if (speed != null) measured.add((candidate, speed));
      }
      if (generation != _generation || _networkSignature != signature) {
        _log('probe discarded network=$signature');
        return;
      }
      if (measured.isEmpty) {
        _log('probe done network=$signature: no candidate succeeded');
        _persist(
          'probe done network=$signature: no candidate succeeded\n'
          '${candidateLines.map((line) => "  $line").join("\n")}',
        );
        return;
      }

      measured.sort((a, b) => b.$2.compareTo(a.$2));
      final (best, speed) = measured.first;
      final measuredAt = DateTime.now().millisecondsSinceEpoch;
      final ranking = <CdnRankEntry>[
        for (final item in measured) (service: item.$1, speed: item.$2),
      ];
      _best = best;
      _bestSpeed = speed;
      _bestNetwork = signature;
      _measuredAt = measuredAt;
      _ranked = ranking;
      _sessionFailed.clear();
      _notify();
      await _saveCache(best, speed, measuredAt, signature, ranking);
      final topRanking = ranking
          .take(3)
          .map(
            (entry) =>
                '${entry.service.name}:${entry.speed.toStringAsFixed(2)}',
          )
          .join(',');
      _log(
        'probe done network=$signature best=${best.name} '
        'speed=${speed.toStringAsFixed(3)}MB/s measured=${measured.length}/${candidates.length} '
        'top=$topRanking',
      );
      _persist(
        'probe done network=$signature best=${best.name} '
        'speed=${speed.toStringAsFixed(3)}MB/s measured=${measured.length}/${candidates.length}\n'
        '${candidateLines.map((line) => "  $line").join("\n")}',
      );
    } catch (error) {
      _log('probe failed network=$signature: $error');
      _persist('probe failed network=$signature: $error');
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
      _log('sample fetch failed: $error');
      return null;
    }
  }

  static Future<(double?, String)> _measure(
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
    var timedOut = false;
    StreamSubscription<List<int>>? subscription;
    (double?, String) result(double? speed, String detail) {
      _log('probe ${service.name} $detail');
      return (speed, detail);
    }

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
        return result(
          null,
          'timeout waiting headers '
          '(${probeTimeout.inMilliseconds}ms)',
        );
      }
      if (generation != _generation) {
        return result(null, 'canceled');
      }
      final body = response.data;
      if (body == null) {
        return result(null, 'empty response body');
      }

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
            finish();
            token.cancel();
          }
        },
        onError: (Object error, StackTrace stack) {
          fail(error, stack);
        },
        onDone: finish,
        cancelOnError: true,
      );

      final remaining = probeTimeout - stopwatch.elapsed;
      if (remaining > Duration.zero) {
        try {
          await completer.future.timeout(remaining);
        } on TimeoutException {
          timedOut = true;
          token.cancel();
        } catch (error) {
          token.cancel();
          return result(null, 'stream error=$error');
        }
      } else {
        timedOut = true;
        token.cancel();
      }
      stopwatch.stop();
      if (generation != _generation) {
        return result(null, 'canceled');
      }
      if (received < minProbeBytes) {
        return result(
          null,
          'short bytes=$received '
          'elapsed=${stopwatch.elapsedMilliseconds}ms',
        );
      }
      final seconds =
          stopwatch.elapsedMicroseconds / Duration.microsecondsPerSecond;
      if (seconds <= 0) return result(null, 'zero elapsed');
      final speed = (received / (1024 * 1024)) / seconds;
      return result(
        speed,
        'ok speed=${speed.toStringAsFixed(3)}MB/s '
        'bytes=$received elapsed=${stopwatch.elapsedMilliseconds}ms'
        '${timedOut ? " partial" : ""}',
      );
    } on DioException catch (error) {
      token.cancel();
      if (error.type == DioExceptionType.cancel) {
        return result(null, 'canceled');
      }
      final status = error.response?.statusCode;
      return result(
        null,
        'failed type=${error.type}'
        '${status != null ? " status=$status" : ""} msg=${error.message}',
      );
    } catch (error) {
      token.cancel();
      return result(null, 'failed error=$error');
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
      final cached = decodeCdnNetworkCache(
        GStorage.setting.get(SettingBoxKey.cdnAutoCache),
      );
      _networkCache
        ..clear()
        ..addAll(cached);
    } catch (error) {
      _log('network cache load failed: $error');
    }
    try {
      final name = GStorage.setting.get(SettingBoxKey.cdnAutoService);
      if (name is! String) {
        _log('cache miss networks=${_networkCache.length}');
        return;
      }
      final service = CDNService.values.asNameMap()[name];
      if (service == null ||
          service == CDNService.auto ||
          service.host == null) {
        _log('cache ignored name=$name');
        return;
      }
      _best = service;
      final speed = GStorage.setting.get(SettingBoxKey.cdnAutoSpeed);
      _bestSpeed = speed is num ? speed.toDouble() : null;
      final measuredAt = GStorage.setting.get(SettingBoxKey.cdnAutoMeasuredAt);
      _measuredAt = measuredAt is int ? measuredAt : 0;
      final network = GStorage.setting.get(SettingBoxKey.cdnAutoNetwork);
      _bestNetwork = network is String ? network : null;
      final entry = _bestNetwork == null ? null : _networkCache[_bestNetwork];
      if (entry != null) {
        _ranked = List.of(entry.ranking);
      } else if (_bestSpeed != null) {
        _ranked = [(service: service, speed: _bestSpeed!)];
      }
      final ageSeconds = _measuredAt > 0
          ? (DateTime.now().millisecondsSinceEpoch - _measuredAt) ~/ 1000
          : -1;
      _log(
        'cache loaded best=${service.name} '
        'speed=${_bestSpeed?.toStringAsFixed(3) ?? "-"} '
        'network=${_bestNetwork ?? "-"} age=${ageSeconds}s '
        'networks=${_networkCache.length}',
      );
      _notify();
    } catch (error) {
      _log('cache load failed: $error');
    }
  }

  static Future<void> _saveCache(
    CDNService best,
    double speed,
    int measuredAt,
    String network,
    List<CdnRankEntry> ranking,
  ) async {
    try {
      _networkCache[network] = CdnNetworkCacheEntry(
        best: best,
        speed: speed,
        measuredAt: measuredAt,
        ranking: List.unmodifiable(ranking),
      );
      if (_networkCache.length > _maxNetworkCacheEntries) {
        final entries = _networkCache.entries.toList()
          ..sort((a, b) => b.value.measuredAt.compareTo(a.value.measuredAt));
        _networkCache
          ..clear()
          ..addEntries(entries.take(_maxNetworkCacheEntries));
      }
      final setting = GStorage.setting;
      await setting.put(
        SettingBoxKey.cdnAutoCache,
        encodeCdnNetworkCache(_networkCache),
      );
      await setting.put(SettingBoxKey.cdnAutoService, best.name);
      await setting.put(SettingBoxKey.cdnAutoSpeed, speed);
      await setting.put(SettingBoxKey.cdnAutoMeasuredAt, measuredAt);
      await setting.put(SettingBoxKey.cdnAutoNetwork, network);
    } catch (error) {
      _log('cache save failed: $error');
    }
  }
}
