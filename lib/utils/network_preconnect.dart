import 'dart:async';

import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show debugPrint;

/// Warms the connection used by video API calls before the video page opens.
///
/// A bounded `HEAD` request to the API origin runs without following its
/// redirect, so DNS, TCP, TLS and any reusable HTTP/2 connection are ready
/// while the page transition animates. Failures are ignored; repeated taps
/// share a short cooldown and an in-flight request.
abstract final class NetworkPreconnect {
  static const String apiOrigin = 'https://api.bilibili.com/';
  static const Duration cooldown = Duration(seconds: 20);
  static const Duration timeout = Duration(seconds: 3);

  static DateTime? _lastWarm;
  static Future<void>? _inflight;

  static void warmForVideo() {
    if (_inflight != null) return;
    final now = DateTime.now();
    final last = _lastWarm;
    if (last != null && now.difference(last) < cooldown) return;
    _lastWarm = now;
    final future = _warm();
    _inflight = future;
    unawaited(
      future.whenComplete(() {
        if (identical(_inflight, future)) {
          _inflight = null;
        }
      }),
    );
  }

  static Future<void> _warm() async {
    final stopwatch = Stopwatch()..start();
    try {
      final response = await Request.dio.head<void>(
        apiOrigin,
        options: Options(
          responseType: ResponseType.plain,
          followRedirects: false,
          connectTimeout: timeout,
          receiveTimeout: timeout,
          sendTimeout: timeout,
          // Skip RetryInterceptor retries for this best-effort warm-up.
          extra: const {'_rt': 1 << 20},
          validateStatus: (_) => true,
        ),
      );
      if (Pref.enableLog) {
        debugPrint(
          '[NetworkPreconnect] api.bilibili.com status=${response.statusCode} '
          'elapsed=${stopwatch.elapsedMilliseconds}ms',
        );
      }
    } catch (error) {
      if (Pref.enableLog) {
        debugPrint(
          '[NetworkPreconnect] api.bilibili.com failed '
          'elapsed=${stopwatch.elapsedMilliseconds}ms error=$error',
        );
      }
    }
  }
}
