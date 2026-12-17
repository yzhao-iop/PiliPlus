import 'dart:async';
import 'dart:typed_data';

import 'package:PiliPlus/src/rust/api.dart' as rust;
import 'package:PiliPlus/src/rust/error.dart';
import 'package:PiliPlus/src/rust/frb_generated.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show debugPrint;

/// Result of opening one response when it may need to be followed as a
/// redirect instead of being returned to Dio.
class _RedirectInfo {
  const _RedirectInfo(this.statusCode, this.location);

  final int statusCode;
  final String location;
}

/// Dio adapter backed by the Rust `pili_net` transport.
///
/// Only the transport moves to Rust: cookies, signing, retries, status
/// validation and response parsing stay in Dio. The Rust side owns connection
/// pooling, TLS, HTTP/2 negotiation and br/gzip decompression.
class RustHttpAdapter implements HttpClientAdapter {
  RustHttpAdapter({
    String? proxyHost,
    String? proxyPort,
    this.fallbackAdapter,
  }) : _generation = ++_nextGeneration,
       _config = _configForProxy(proxyHost, proxyPort);

  /// Total timeout is disabled to mirror Dio, where only connect, send and
  /// receive phase timeouts exist.
  static const int _disabledTotalTimeoutMs = 0x7fffffff;

  /// Matches the Rust default: keeping idle connections around avoids
  /// repeating DNS, TCP and TLS handshakes after short pauses. Network changes
  /// reset the pool through a new adapter generation.
  static const int _poolIdleTimeoutMs = 90000;
  static const Set<String> _hopByHopHeaders = {
    'connection',
    'keep-alive',
    'proxy-connection',
    'transfer-encoding',
    'upgrade',
    'host',
  };
  static const Set<String> _sensitiveRedirectHeaders = {
    'authorization',
    'www-authenticate',
    'cookie',
    'cookie2',
    'proxy-authorization',
    'proxy-authenticate',
  };

  final int _generation;
  final rust.NetConfig _config;
  final HttpClientAdapter? fallbackAdapter;
  bool _closed = false;

  /// Set when the Rust bridge fails to initialize; new adapters then use the
  /// legacy Dio transport until the next process start or adapter reload.
  static bool unavailable = false;

  static int _nextGeneration = 0;
  static Future<void>? _rustInit;
  static Future<void>? _readyFuture;
  static int? _readyGeneration;
  static int? _appliedGeneration;
  static rust.NetConfig? _appliedConfig;

  static rust.NetConfig _configForProxy(String? proxyHost, String? proxyPort) {
    String? proxy;
    if (proxyHost != null && proxyHost.trim().isNotEmpty) {
      final port = int.tryParse(proxyPort?.trim() ?? '');
      if (port != null && port > 0 && port <= 65535) {
        proxy = 'http://${proxyHost.trim()}:$port';
      }
    }
    return rust.NetConfig(
      proxy: proxy,
      poolIdleTimeoutMs: _poolIdleTimeoutMs,
    );
  }

  /// Initializes the bridge and applies the configuration once per adapter
  /// generation. A new generation drops pooled Rust connections through
  /// `set_config`, which also runs after network changes.
  static Future<void> _ensureReady(rust.NetConfig config, int generation) {
    if (_readyGeneration == generation) {
      final ready = _readyFuture;
      if (ready != null) {
        return ready;
      }
    }
    _readyGeneration = generation;
    final future = _initAndConfigure(config, generation);
    _readyFuture = future;
    return future;
  }

  static Future<void> _initAndConfigure(
    rust.NetConfig config,
    int generation,
  ) async {
    final init = _rustInit ??= RustLib.init();
    await init;
    if (_appliedGeneration == generation && _appliedConfig == config) {
      return;
    }
    await rust.setConfig(config: config);
    _appliedGeneration = generation;
    _appliedConfig = config;
  }

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    if (_closed) {
      throw StateError(
        "Can't establish connection after the adapter was closed.",
      );
    }
    try {
      await _ensureReady(_config, _generation);
    } catch (error, stackTrace) {
      final fallback = fallbackAdapter;
      if (fallback != null) {
        unavailable = true;
        debugPrint(
          '[RustNet] bridge init failed, falling back to legacy Dio: $error',
        );
        return fallback.fetch(options, requestStream, cancelFuture);
      }
      throw _mapError(error, options, stackTrace);
    }
    if (requestStream == null) {
      return _fetchWithoutBody(options, cancelFuture);
    }
    return _fetchStreaming(options, requestStream, cancelFuture);
  }

  /// Requests without a body follow redirects in Dart so the redirect chain
  /// and final URI can be reported back to Dio.
  Future<ResponseBody> _fetchWithoutBody(
    RequestOptions options,
    Future<void>? cancelFuture,
  ) async {
    var currentUri = options.uri;
    var method = options.method;
    var headers = _buildHeaders(options, hasBody: false);
    final redirects = <RedirectRecord>[];

    while (true) {
      final id = rust.nextRequestId();
      final detectRedirect =
          options.followRedirects && redirects.length < options.maxRedirects;
      final result = await _openResponse(
        options: options,
        events: rust.httpStream(
          request: _buildRustRequest(
            options: options,
            uri: currentUri,
            method: method,
            headers: headers,
            requestId: id,
            followRedirects: false,
          ),
        ),
        requestId: id,
        cancelFuture: cancelFuture,
        detectRedirect: detectRedirect,
        redirects: redirects,
      );
      if (result is! _RedirectInfo) {
        return result as ResponseBody;
      }

      final Uri location;
      try {
        location = Uri.parse(result.location);
      } on FormatException catch (error, stackTrace) {
        throw DioException.connectionError(
          requestOptions: options,
          reason: 'Invalid redirect location: ${result.location}',
          error: error,
          stackTrace: stackTrace,
        );
      }
      final redirectUri = location.hasScheme
          ? location
          : currentUri.resolveUri(location);
      final previousMethod = method;
      redirects.add(
        RedirectRecord(result.statusCode, previousMethod, redirectUri),
      );
      final upperMethod = method.toUpperCase();
      if (result.statusCode == 303 ||
          ((result.statusCode == 301 || result.statusCode == 302) &&
              upperMethod == 'POST')) {
        method = upperMethod == 'HEAD' ? 'HEAD' : 'GET';
        if (method == 'GET') {
          headers = headers.where((header) {
            final name = header.name.toLowerCase();
            return name != 'content-type' && name != 'content-length';
          }).toList();
        }
      }
      if (!_isSameOrigin(currentUri, redirectUri)) {
        headers = headers
            .where(
              (header) => !_sensitiveRedirectHeaders.contains(
                header.name.toLowerCase(),
              ),
            )
            .toList();
      }
      currentUri = redirectUri;
    }
  }

  /// Requests with a body stream the body through the upload channel and let
  /// Rust follow redirects (replaying a streaming body is not possible here).
  Future<ResponseBody> _fetchStreaming(
    RequestOptions options,
    Stream<Uint8List> requestStream,
    Future<void>? cancelFuture,
  ) async {
    final id = rust.nextRequestId();
    try {
      await rust.uploadBegin(requestId: id);
    } catch (error, stackTrace) {
      throw _mapError(error, options, stackTrace);
    }
    final rustRequest = _buildRustRequest(
      options: options,
      uri: options.uri,
      method: options.method,
      headers: _buildHeaders(options, hasBody: true),
      requestId: id,
      followRedirects: options.followRedirects && options.maxRedirects > 0,
    );
    final events = rust.httpUpload(request: rustRequest);
    final responseFuture = _openResponse(
      options: options,
      events: events,
      requestId: id,
      cancelFuture: cancelFuture,
    );
    unawaited(_pumpUpload(id, requestStream));
    return (await responseFuture) as ResponseBody;
  }

  static Future<void> _pumpUpload(
    int requestId,
    Stream<Uint8List> requestStream,
  ) async {
    try {
      await for (final chunk in requestStream) {
        if (chunk.isNotEmpty) {
          await rust.uploadChunk(requestId: requestId, data: chunk);
        }
      }
      await rust.uploadEnd(requestId: requestId);
    } on NetError {
      // The Rust side already failed, timed out or was cancelled; its stream
      // error is reported through the response event stream.
    } catch (error) {
      try {
        await rust.uploadFail(requestId: requestId, message: error.toString());
      } on NetError {
        // The upload channel is already closed.
      }
    }
  }

  /// Listens to one response event stream until headers arrive.
  ///
  /// Returns either a [ResponseBody] whose stream drains the remaining chunks,
  /// or a [_RedirectInfo] when [detectRedirect] is set and the response is an
  /// unfollowed redirect.
  Future<Object> _openResponse({
    required RequestOptions options,
    required Stream<rust.StreamEvent> events,
    required int requestId,
    required Future<void>? cancelFuture,
    bool detectRedirect = false,
    List<RedirectRecord>? redirects,
  }) {
    final completer = Completer<Object>();
    StreamSubscription<rust.StreamEvent>? subscription;
    var finished = false;
    var cancelled = false;

    void cancelRust() {
      if (!finished && !cancelled) {
        cancelled = true;
        rust.cancelRequest(requestId: requestId);
      }
    }

    final bodyController = StreamController<Uint8List>(
      onPause: () => subscription?.pause(),
      onResume: () => subscription?.resume(),
      onCancel: () {
        if (!finished) {
          cancelRust();
        }
        unawaited(subscription?.cancel());
      },
    );

    void closeBody() {
      finished = true;
      if (!bodyController.isClosed) {
        bodyController.close();
      }
    }

    void finishError(DioException error, StackTrace stackTrace) {
      if (!completer.isCompleted) {
        completer.completeError(error, stackTrace);
      } else if (!bodyController.isClosed) {
        bodyController.addError(error, stackTrace);
      }
      closeBody();
      unawaited(subscription?.cancel());
    }

    cancelFuture?.whenComplete(cancelRust);

    subscription = events.listen(
      (event) {
        switch (event.kind) {
          case rust.StreamEventKind.start:
            if (detectRedirect && _isRedirectStatus(event.status)) {
              final location = _headerValue(event.headers, 'location')?.trim();
              if (location != null && location.isNotEmpty) {
                cancelRust();
                unawaited(subscription?.cancel());
                closeBody();
                if (!completer.isCompleted) {
                  completer.complete(_RedirectInfo(event.status, location));
                }
                return;
              }
            }
            if (!completer.isCompleted) {
              completer.complete(
                ResponseBody(
                  bodyController.stream,
                  event.status,
                  headers: _headersFrom(event.headers),
                  redirects: redirects,
                  isRedirect: redirects != null && redirects.isNotEmpty,
                  onClose: () {
                    cancelRust();
                    unawaited(subscription?.cancel());
                    closeBody();
                  },
                ),
              );
            }
          case rust.StreamEventKind.chunk:
            if (!bodyController.isClosed && event.data.isNotEmpty) {
              bodyController.add(event.data);
            }
          case rust.StreamEventKind.done:
            closeBody();
        }
      },
      onError: (Object error, StackTrace stackTrace) {
        finishError(_mapError(error, options, stackTrace), stackTrace);
      },
      onDone: () {
        if (!completer.isCompleted) {
          finishError(
            DioException.connectionError(
              requestOptions: options,
              reason: 'response stream ended before headers were received',
            ),
            StackTrace.current,
          );
        } else {
          closeBody();
        }
      },
      cancelOnError: true,
    );
    return completer.future;
  }

  static List<rust.HttpHeader> _buildHeaders(
    RequestOptions options, {
    required bool hasBody,
  }) {
    final headers = <rust.HttpHeader>[];
    options.headers.forEach((name, value) {
      if (value == null) {
        return;
      }
      final lower = name.toLowerCase();
      if (_hopByHopHeaders.contains(lower)) {
        return;
      }
      if (!hasBody && lower == 'content-length') {
        return;
      }
      if (value is Iterable) {
        for (final item in value) {
          if (item != null) {
            headers.add(rust.HttpHeader(name: name, value: item.toString()));
          }
        }
      } else {
        headers.add(rust.HttpHeader(name: name, value: value.toString()));
      }
    });
    return headers;
  }

  static rust.HttpRequest _buildRustRequest({
    required RequestOptions options,
    required Uri uri,
    required String method,
    required List<rust.HttpHeader> headers,
    required int requestId,
    required bool followRedirects,
  }) {
    return rust.HttpRequest(
      method: method,
      url: uri.toString(),
      headers: headers,
      body: null,
      timeoutMs: _disabledTotalTimeoutMs,
      followRedirects: followRedirects,
      requestId: requestId,
      connectTimeoutMs: _timeoutMs(options.connectTimeout),
      receiveTimeoutMs: _timeoutMs(options.receiveTimeout),
      sendTimeoutMs: _timeoutMs(options.sendTimeout),
    );
  }

  static int? _timeoutMs(Duration? timeout) {
    if (timeout == null || timeout <= Duration.zero) {
      return null;
    }
    final ms = timeout.inMilliseconds;
    return ms > 0 ? ms : null;
  }

  static Map<String, List<String>> _headersFrom(
    List<rust.HttpHeader> headers,
  ) {
    final result = <String, List<String>>{};
    for (final header in headers) {
      result
          .putIfAbsent(header.name.toLowerCase(), () => <String>[])
          .add(header.value);
    }
    return result;
  }

  static String? _headerValue(List<rust.HttpHeader> headers, String name) {
    for (final header in headers) {
      if (header.name.toLowerCase() == name) {
        return header.value;
      }
    }
    return null;
  }

  static bool _isRedirectStatus(int status) =>
      status == 301 ||
      status == 302 ||
      status == 303 ||
      status == 307 ||
      status == 308;

  static bool _isSameOrigin(Uri a, Uri b) =>
      a.isScheme(b.scheme) && a.host == b.host && a.port == b.port;

  static bool _looksLikeCertificateError(String message) {
    final lower = message.toLowerCase();
    return lower.contains('certificate') ||
        lower.contains('unknownissuer') ||
        lower.contains('unknown issuer') ||
        lower.contains('bad signature') ||
        lower.contains('unknown ca');
  }

  static DioException _mapError(
    Object error,
    RequestOptions options,
    StackTrace stackTrace,
  ) {
    if (error is DioException) {
      return error;
    }
    if (error is! NetError) {
      return DioException(
        requestOptions: options,
        error: error,
        stackTrace: stackTrace,
      );
    }
    final message = error.message;
    switch (error.kind) {
      case 'connectionTimeout':
        return DioException.connectionTimeout(
          timeout: options.connectTimeout ?? Duration.zero,
          requestOptions: options,
          error: error,
        );
      case 'receiveTimeout':
        return DioException.receiveTimeout(
          timeout: options.receiveTimeout ?? Duration.zero,
          requestOptions: options,
          error: error,
        );
      case 'sendTimeout':
        return DioException(
          requestOptions: options,
          type: DioExceptionType.sendTimeout,
          error: error,
          stackTrace: stackTrace,
          message: message,
        );
      case 'connectionError':
        if (_looksLikeCertificateError(message)) {
          return DioException.badCertificate(
            requestOptions: options,
            error: error,
          );
        }
        return DioException.connectionError(
          requestOptions: options,
          reason: message,
          error: error,
          stackTrace: stackTrace,
        );
      case 'dns':
        return DioException.connectionError(
          requestOptions: options,
          reason: message,
          error: error,
          stackTrace: stackTrace,
        );
      case 'cancel':
        return DioException.requestCancelled(
          requestOptions: options,
          reason: error,
          stackTrace: stackTrace,
        );
      default:
        return DioException(
          requestOptions: options,
          error: error,
          stackTrace: stackTrace,
          message: message,
        );
    }
  }

  @override
  void close({bool force = false}) {
    // The Rust pool is process-wide. The next adapter generation resets it
    // through set_config on its first request, which also covers network
    // changes without racing with the replacement adapter's configuration.
    _closed = true;
    fallbackAdapter?.close(force: force);
  }
}
