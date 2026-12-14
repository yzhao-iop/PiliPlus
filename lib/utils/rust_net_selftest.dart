import 'dart:async';
import 'dart:convert';

import 'package:PiliPlus/src/rust/api.dart';
import 'package:PiliPlus/src/rust/error.dart';
import 'package:PiliPlus/src/rust/frb_generated.dart';
import 'package:flutter/foundation.dart';

/// Phase 0 transport self-test.
///
/// Enabled only with `--dart-define=RUST_NET_SELFTEST=true`; the normal app
/// never touches the Rust bridge yet. Results are printed with a stable
/// `[RUSTNET_SELFTEST]` marker so they can be read back from logcat:
///
///     adb logcat -d | grep RUSTNET_SELFTEST
const bool rustNetSelfTestEnabled = bool.fromEnvironment('RUST_NET_SELFTEST');

const String _userAgent =
    'Mozilla/5.0 (Linux; Android 15) AppleWebKit/537.36 '
    '(KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36';

void _log(String message) => debugPrint('[RUSTNET_SELFTEST] $message');

String _describe(Object error) {
  if (error is NetError) {
    return '${error.kind}: ${error.message}';
  }
  return error.toString();
}

Future<String> _timed(String label, Future<String> Function() body) async {
  final watch = Stopwatch()..start();
  try {
    final detail = await body();
    return 'ok ${watch.elapsedMilliseconds}ms $detail';
  } catch (error) {
    _log('$label FAIL ${_describe(error)}');
    rethrow;
  }
}

Future<void> runRustNetSelfTest() async {
  if (!rustNetSelfTestEnabled) {
    return;
  }

  _log('start');
  final results = <String, String>{};

  try {
    await RustLib.init();
    _log('bridge=${version()}');
  } catch (error) {
    _log('init FAIL ${_describe(error)}');
    _log('RESULT init=fail');
    return;
  }

  try {
    results['get'] = await _timed('get', () async {
      final response = await httpRequest(
        request: HttpRequest(
          method: 'GET',
          url: 'https://api.bilibili.com/x/web-interface/nav',
          headers: [
            HttpHeader(name: 'user-agent', value: _userAgent),
            HttpHeader(name: 'referer', value: 'https://www.bilibili.com/'),
          ],
          timeoutMs: 15000,
          followRedirects: true,
        ),
      );
      final preview = utf8.decode(response.body, allowMalformed: true);
      _log(
        'get status=${response.status} bytes=${response.body.length} '
        'url=${response.url} body=${_preview(preview)}',
      );
      return 'status=${response.status}';
    });
  } catch (_) {
    results['get'] = 'fail';
  }

  try {
    results['post'] = await _timed('post', () async {
      final response = await httpRequest(
        request: HttpRequest(
          method: 'POST',
          url: 'https://api.bilibili.com/x/internal/gaia-gateway/ExClimbWuzhi',
          headers: [
            HttpHeader(name: 'user-agent', value: _userAgent),
            HttpHeader(name: 'referer', value: 'https://www.bilibili.com/'),
            HttpHeader(name: 'origin', value: 'https://www.bilibili.com'),
            HttpHeader(name: 'content-type', value: 'application/json'),
          ],
          body: utf8.encode('{"payload":"{}"}'),
          timeoutMs: 15000,
          followRedirects: true,
        ),
      );
      final preview = utf8.decode(response.body, allowMalformed: true);
      _log(
        'post status=${response.status} bytes=${response.body.length} '
        'body=${_preview(preview)}',
      );
      return 'status=${response.status}';
    });
  } catch (_) {
    results['post'] = 'fail';
  }

  try {
    results['stream'] = await _timed('stream', () async {
      final watch = Stopwatch()..start();
      var chunks = 0;
      var bytes = 0;
      var status = 0;
      var firstChunkMs = -1;
      await for (final event in httpStream(
        request: HttpRequest(
          method: 'GET',
          url: 'https://www.bilibili.com/',
          headers: [
            HttpHeader(name: 'user-agent', value: _userAgent),
            HttpHeader(name: 'accept', value: 'text/html'),
          ],
          timeoutMs: 30000,
          followRedirects: true,
        ),
      )) {
        switch (event.kind) {
          case StreamEventKind.start:
            status = event.status;
            _log('stream start status=$status url=${event.url}');
          case StreamEventKind.chunk:
            chunks++;
            bytes += event.data.length;
            if (firstChunkMs < 0) {
              firstChunkMs = watch.elapsedMilliseconds;
            }
          case StreamEventKind.done:
            break;
        }
      }
      _log(
        'stream done status=$status chunks=$chunks bytes=$bytes '
        'firstChunk=${firstChunkMs}ms total=${watch.elapsedMilliseconds}ms',
      );
      return 'status=$status chunks=$chunks bytes=$bytes';
    });
  } catch (_) {
    results['stream'] = 'fail';
  }

  try {
    results['dns'] = await _timed('dns', () async {
      final addresses = await resolveHost(host: 'api.bilibili.com');
      _log('dns addresses=${addresses.take(4).join(',')}');
      return 'count=${addresses.length}';
    });
  } catch (_) {
    results['dns'] = 'fail';
  }

  final summary = results.entries
      .map((entry) => '${entry.key}=${entry.value == 'fail' ? 'fail' : 'ok'}')
      .join(' ');
  _log('RESULT $summary');
}

String _preview(String body) {
  final compact = body.replaceAll(RegExp(r'\s+'), ' ');
  return compact.length <= 120 ? compact : '${compact.substring(0, 120)}...';
}
