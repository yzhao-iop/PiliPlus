import 'dart:async';

import 'package:PiliPlus/http/browser_ua.dart';
import 'package:PiliPlus/http/constants.dart';
import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/models_new/live/live_room_play_info/codec.dart';
import 'package:PiliPlus/utils/cdn_selector.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:PiliPlus/utils/video_utils.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show debugPrint;

typedef LiveLineMeasurement = ({int index, double speed, String detail});

/// Returns the next live line index that has not failed recently.
int? nextLiveLineIndex({
  required int current,
  required List<int> ranked,
  required Set<int> failed,
  required int total,
}) {
  final seen = <int>{current};
  final ordered = <int>[];
  for (final index in [...ranked, for (var i = 0; i < total; i++) i]) {
    if (index < 0 || index >= total) continue;
    if (seen.add(index)) ordered.add(index);
  }
  for (final index in ordered) {
    if (!failed.contains(index)) return index;
  }
  return null;
}

/// Measures the available host lines of a live room codec.
///
/// Live play URLs usually contain only a handful of hosts. Each host gets a
/// small range request; the fastest successful host wins and the ranking is
/// cached briefly per room/codec/network. Failures simply fall back to the
/// API-provided host order.
abstract final class LiveLineSelector {
  static const Duration probeTimeout = Duration(seconds: 3);
  static const int probeBytes = 128 * 1024;
  static const int minProbeBytes = 512;
  static const Duration cacheTtl = Duration(minutes: 10);
  static const int _maxCacheEntries = 64;
  static final Map<String, ({int measuredAt, List<LiveLineMeasurement> lines})>
  _cache = {};

  static void _log(String message) {
    if (Pref.enableLog) debugPrint('[LiveLine] $message');
  }

  static void clearCache() => _cache.clear();

  static String _cacheKey(CodecItem item, int roomId, String signature) {
    final hostKey = item.urlInfo.map((e) => '${e.host}${e.extra}').join(',');
    return '$roomId|${item.currentQn.code}|${item.codecName ?? ""}|'
        '$signature|${hostKey.hashCode}';
  }

  /// Returns a cached ranking without starting a probe, if still fresh.
  static List<LiveLineMeasurement>? cached(
    CodecItem item, {
    required int roomId,
    String? networkSignature,
  }) {
    final signature = networkSignature;
    if (signature == null ||
        signature.isEmpty ||
        signature == 'pending' ||
        signature == 'none') {
      return null;
    }
    final cached = _cache[_cacheKey(item, roomId, signature)];
    if (cached != null &&
        DateTime.now().millisecondsSinceEpoch - cached.measuredAt <
            cacheTtl.inMilliseconds) {
      return cached.lines;
    }
    return null;
  }

  /// Returns a fastest-first list of successful line measurements.
  static Future<List<LiveLineMeasurement>> probe(
    CodecItem item, {
    required int roomId,
    String? networkSignature,
    CancelToken? cancelToken,
    bool force = false,
  }) async {
    final urls = item.urlInfo;
    if (urls.length <= 1) return const [];
    var signature = networkSignature;
    if (signature == null ||
        signature.isEmpty ||
        signature == 'pending' ||
        signature == 'none') {
      signature = await CdnSelector.detectNetworkSignature();
    }
    final key = _cacheKey(item, roomId, signature);
    final cached = _cache[key];
    if (!force &&
        cached != null &&
        DateTime.now().millisecondsSinceEpoch - cached.measuredAt <
            cacheTtl.inMilliseconds) {
      return cached.lines;
    }
    if (cancelToken?.isCancelled ?? false) return const [];
    final token = CancelToken();
    if (cancelToken != null) {
      unawaited(cancelToken.whenCancel.then((_) => token.cancel()));
    }
    _log(
      'probe start room=$roomId qn=${item.currentQn.code} '
      'hosts=${urls.length} network=$signature',
    );
    final results = await Future.wait([
      for (var i = 0; i < urls.length; i++)
        _measure(i, item, urls[i].host, token),
    ]);
    if (token.isCancelled) return const [];
    final measured = results.whereType<LiveLineMeasurement>().toList()
      ..sort((a, b) => b.speed.compareTo(a.speed));
    if (measured.isNotEmpty) {
      if (_cache.length >= _maxCacheEntries) {
        final oldest = _cache.entries.reduce(
          (a, b) => a.value.measuredAt <= b.value.measuredAt ? a : b,
        );
        _cache.remove(oldest.key);
      }
      _cache[key] = (
        measuredAt: DateTime.now().millisecondsSinceEpoch,
        lines: measured,
      );
    }
    _log(
      'probe done room=$roomId measured=${measured.length}/${urls.length} '
      '${measured.map((e) => "${urls[e.index].host}:${e.speed.toStringAsFixed(2)}").join(",")}',
    );
    return measured;
  }

  static Future<LiveLineMeasurement?> _measure(
    int index,
    CodecItem item,
    String host,
    CancelToken parentToken,
  ) async {
    if (parentToken.isCancelled) return null;
    final token = CancelToken();
    unawaited(parentToken.whenCancel.then((_) => token.cancel()));
    final url = VideoUtils.getLiveCdnUrl(item, index: index);
    final stopwatch = Stopwatch()..start();
    StreamSubscription<List<int>>? subscription;
    try {
      final response = await Request.http11Dio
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
      final body = response.data;
      if (body == null) return null;
      final completer = Completer<void>();
      var received = 0;
      subscription = body.stream.listen(
        (chunk) {
          received += chunk.length;
          if (received >= probeBytes) {
            token.cancel();
            if (!completer.isCompleted) completer.complete();
          }
        },
        onError: (Object error, StackTrace stack) {
          token.cancel();
          if (!completer.isCompleted) completer.complete();
        },
        onDone: () {
          if (!completer.isCompleted) completer.complete();
        },
        cancelOnError: true,
      );
      try {
        await completer.future.timeout(probeTimeout);
      } on TimeoutException {
        token.cancel();
      }
      stopwatch.stop();
      if (received < minProbeBytes) {
        _log(
          'probe $host failed bytes=$received '
          'elapsed=${stopwatch.elapsedMilliseconds}ms',
        );
        return null;
      }
      final seconds =
          stopwatch.elapsedMicroseconds / Duration.microsecondsPerSecond;
      if (seconds <= 0) return null;
      final speed = (received / (1024 * 1024)) / seconds;
      final detail =
          'speed=${speed.toStringAsFixed(3)}MB/s '
          'bytes=$received elapsed=${stopwatch.elapsedMilliseconds}ms';
      _log('probe $host ok $detail');
      return (index: index, speed: speed, detail: detail);
    } catch (error) {
      _log('probe $host failed error=$error');
      return null;
    } finally {
      if (subscription != null) {
        try {
          await subscription.cancel();
        } catch (_) {}
      }
    }
  }
}
