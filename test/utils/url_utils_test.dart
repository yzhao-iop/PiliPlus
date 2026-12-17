import 'dart:typed_data';

import 'package:PiliPlus/utils/url_utils.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

class _RecordingAdapter implements HttpClientAdapter {
  _RecordingAdapter(this.location);

  final String? location;
  final requested = <String>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requested.add(options.uri.toString());
    final headers = <String, List<String>>{
      Headers.contentTypeHeader: [Headers.textPlainContentType],
      if (location != null) 'location': [location!],
    };
    return ResponseBody.fromString(
      '',
      location == null ? 404 : 302,
      headers: headers,
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  test(
    'parseRedirectUrl probes short links verbatim without adding a slash',
    () async {
      final adapter = _RecordingAdapter(
        'https://www.bilibili.com/video/BV1xx411c7mD',
      );
      final dio = Dio()..httpClientAdapter = adapter;

      final result = await UrlUtils.parseRedirectUrlWith(
        dio,
        'https://b23.tv/abc123',
      );

      expect(adapter.requested, ['https://b23.tv/abc123']);
      expect(result, 'https://www.bilibili.com/video/BV1xx411c7mD');
    },
  );

  test('parseRedirectUrl resolves relative location headers', () async {
    final adapter = _RecordingAdapter('/video/BV1xx411c7mD');
    final dio = Dio()..httpClientAdapter = adapter;

    final result = await UrlUtils.parseRedirectUrlWith(
      dio,
      'https://b23.tv/abc123',
    );

    expect(result, 'https://b23.tv/video/BV1xx411c7mD');
  });
}
