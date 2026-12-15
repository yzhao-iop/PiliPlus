import 'dart:async';

import 'package:PiliPlus/common/widgets/glass_dialog.dart';
import 'package:PiliPlus/common/widgets/glass_overlay.dart';
import 'package:PiliPlus/common/widgets/glass_surface.dart';
import 'package:PiliPlus/http/browser_ua.dart';
import 'package:PiliPlus/http/constants.dart';
import 'package:PiliPlus/http/video.dart';
import 'package:PiliPlus/models/common/video/base_quality.dart';
import 'package:PiliPlus/models/common/video/cdn_type.dart';
import 'package:PiliPlus/models/common/video/video_type.dart';
import 'package:PiliPlus/models/video/play/url.dart';
import 'package:PiliPlus/pages/setting/widgets/glass_setting_popover.dart';
import 'package:PiliPlus/utils/cdn_selector.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:PiliPlus/utils/video_utils.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:material_ui/material_ui.dart';

class SelectDialog<T> extends StatelessWidget {
  final T? value;
  final String title;
  final List<(T, String)> values;
  final Widget? Function(BuildContext context, int index, T value)?
  subtitleBuilder;
  final bool toggleable;

  const SelectDialog({
    super.key,
    this.value,
    required this.values,
    required this.title,
    this.subtitleBuilder,
    this.toggleable = false,
  });

  @override
  Widget build(BuildContext context) {
    final titleMedium = TextTheme.of(context).titleMedium!;
    return GlassAdaptive(
      // The Material path is the dialog this class has always been.
      material: (context) => GlassAlertDialog(
        clipBehavior: Clip.hardEdge,
        title: Text(title),
        constraints: subtitleBuilder != null
            ? const BoxConstraints.tightFor(width: 320)
            : null,
        contentPadding: const EdgeInsets.symmetric(vertical: 12),
        content: Material(
          type: .transparency,
          child: SingleChildScrollView(
            child: RadioGroup<T>(
              onChanged: (v) => Navigator.of(context).pop(v ?? value),
              groupValue: value,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: List.generate(
                  values.length,
                  (index) {
                    final item = values[index];
                    return RadioListTile<T>(
                      toggleable: toggleable,
                      dense: true,
                      value: item.$1,
                      title: Text(item.$2, style: titleMedium),
                      subtitle: subtitleBuilder?.call(context, index, item.$1),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
      // The glass path uses the same 44dp rows and 14sp titles as the
      // settings menus, so a dialog opened from a settings row matches the
      // popover it replaces.
      glass: (context) => GlassAlertDialog(
        constraints: const BoxConstraints.tightFor(
          width: GlassOverlayMetrics.popoverWidth,
        ),
        contentPadding: EdgeInsets.zero,
        content: GlassDialogBody(
          title: title,
          onCancel: () => Navigator.of(context).pop(),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 380),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final (index, item) in values.indexed)
                    SettingOverlayRow(
                      title: item.$2,
                      subtitleWidget: subtitleBuilder?.call(
                        context,
                        index,
                        item.$1,
                      ),
                      selected: item.$1 == value,
                      onTap: () => Navigator.of(context).pop(item.$1),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Measures every CDN against one sample stream.
///
/// Kept outside the widget that shows the results so the dialog and the menu
/// row's popover share one implementation, and so closing either one cancels
/// the downloads instead of leaving them running against the video stream.
class CdnSpeedTest {
  CdnSpeedTest({this.sample}) : enabled = Pref.cdnSpeedTest {
    if (!enabled) return;
    _dio =
        Dio(
            BaseOptions(
              connectTimeout: const Duration(seconds: 5),
              receiveTimeout: const Duration(seconds: 5),
            ),
          )
          ..options.headers = {
            'user-agent': BrowserUa.pc,
            'referer': HttpString.baseUrl,
          };
    final length = CDNService.values.length;
    results = List.generate(length, (_) => ValueNotifier<String?>(null));
    _tokens = List.generate(length, (_) => CancelToken());
    results[CDNService.auto.index].value = CdnSelector.currentLabel;
    CdnSelector.revision.addListener(_syncAutoResult);
    _start();
  }

  void _syncAutoResult() {
    if (_disposed) return;
    results[CDNService.auto.index].value = CdnSelector.currentLabel;
  }

  /// The stream every CDN is measured against; fetched when null.
  final BaseItem? sample;

  /// Whether the user turned the speed test on; when false [results] is empty.
  final bool enabled;

  late final List<ValueNotifier<String?>> results;
  late final List<CancelToken?> _tokens;
  late final Dio _dio;
  bool _disposed = false;

  Future<BaseItem> _getSampleUrl() async {
    final result = await VideoHttp.videoUrl(
      cid: 196018899,
      bvid: 'BV1fK4y1t7hj',
      qn: VideoQuality.high1080.code,
      tryLook: false,
      videoType: VideoType.ugc,
    );
    final item = result.dataOrNull?.dash?.video?.first;
    if (item == null) throw Exception('无法获取视频流');
    return item;
  }

  Future<void> _start() async {
    try {
      final videoItem = sample ?? await _getSampleUrl();
      await _testAllCdnServices(videoItem);
    } catch (e) {
      if (kDebugMode) debugPrint('CDN speed test failed: $e');
    }
  }

  Future<void> _testAllCdnServices(BaseItem videoItem) async {
    for (final item in CDNService.values) {
      if (_disposed) break;
      if (item == CDNService.auto) continue;
      await _testSingleCdn(item, videoItem);
    }
  }

  Future<void> _testSingleCdn(CDNService item, BaseItem videoItem) async {
    try {
      final cdnUrl = VideoUtils.getCdnUrl(
        videoItem.playUrls,
        defaultCDNService: item,
      );
      await _measureDownloadSpeed(cdnUrl, item.index);
    } catch (e) {
      _handleSpeedTestError(e, item.index);
    }
  }

  Future<void> _measureDownloadSpeed(String url, int index) async {
    // Enough to rank the CDNs without pulling tens of megabytes away from the
    // video that is still buffering behind this list.
    const maxSize = 2 * 1024 * 1024;
    const timeout = 5000000;
    int downloaded = 0;

    final cancelToken = _tokens[index];
    final start = DateTime.now().microsecondsSinceEpoch;

    void onClose() {
      cancelToken?.cancel();
      _tokens[index] = null;
    }

    await _dio.get(
      url,
      cancelToken: cancelToken,
      onReceiveProgress: (count, total) {
        if (_disposed) {
          return;
        }

        final duration = DateTime.now().microsecondsSinceEpoch - start;

        downloaded = count;

        if (duration > timeout) {
          onClose();
          if (downloaded > 0) {
            _updateSpeedResult(index, downloaded, duration);
            downloaded = 0;
          } else {
            throw TimeoutException('测速超时');
          }
        } else if (downloaded >= maxSize) {
          onClose();
          _updateSpeedResult(index, downloaded, duration);
          downloaded = 0;
        }
      },
    );
  }

  void _updateSpeedResult(int index, int downloaded, int duration) {
    final speed = (downloaded / duration).toStringAsPrecision(3);
    results[index].value = '${speed}MB/s';
  }

  void _handleSpeedTestError(dynamic error, int index) {
    _tokens
      ..[index]?.cancel()
      ..[index] = null;
    final item = results[index];
    if (item.value != null) return;

    if (kDebugMode) debugPrint('CDN speed test error: $error');
    if (_disposed) return;
    String message;
    if (error is DioException) {
      final statusCode = error.response?.statusCode;
      if (statusCode != null && 400 <= statusCode && statusCode < 500) {
        message = '此视频可能无法替换为该CDN';
      } else {
        message = error.toString();
      }
    } else {
      message = error.toString();
    }
    if (message.isEmpty) {
      message = '测速失败';
    }
    item.value = message;
  }

  void dispose() {
    if (!enabled) return;
    _disposed = true;
    CdnSelector.revision.removeListener(_syncAutoResult);
    for (final e in _tokens) {
      e?.cancel();
    }
    for (final notifier in results) {
      notifier.dispose();
    }
    _dio.close(force: true);
  }
}

class CdnSelectDialog extends StatefulWidget {
  final BaseItem? sample;

  const CdnSelectDialog({
    super.key,
    this.sample,
  });

  @override
  State<CdnSelectDialog> createState() => _CdnSelectDialogState();
}

class _CdnSelectDialogState extends State<CdnSelectDialog> {
  late final CdnSpeedTest _test = CdnSpeedTest(sample: widget.sample);

  @override
  void dispose() {
    _test.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SelectDialog<CDNService>(
      title: 'CDN 设置',
      values: CDNService.values.map((i) => (i, i.desc)).toList(),
      value: VideoUtils.cdnService,
      subtitleBuilder: _test.enabled
          ? (context, index, type) {
              final item = _test.results[index];
              return ValueListenableBuilder(
                valueListenable: item,
                builder: (context, value, _) {
                  return Text(
                    value ?? '---',
                    style: const TextStyle(fontSize: 13),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  );
                },
              );
            }
          : null,
    );
  }
}

/// The CDN list as a popover, expanded out of the row that opens it.
///
/// It shares [CdnSpeedTest] and the 44dp rows of [SelectDialog], so the list
/// reads the same whether it arrives as a dialog or out of its own row.
class CdnSelectPopover extends StatefulWidget {
  const CdnSelectPopover({
    super.key,
    this.sample,
    required this.close,
    required this.onSelected,
    this.onTestStart,
    this.onTestEnd,
  });

  /// The stream every CDN is measured against; fetched when null.
  final BaseItem? sample;

  final VoidCallback close;
  final ValueChanged<CDNService> onSelected;

  /// Runs before the test starts, e.g. to pause a playing video so the test
  /// measures the CDN instead of competing with playback.
  final VoidCallback? onTestStart;

  /// Runs once the popover is gone and the test has been cancelled.
  final VoidCallback? onTestEnd;

  @override
  State<CdnSelectPopover> createState() => _CdnSelectPopoverState();
}

class _CdnSelectPopoverState extends State<CdnSelectPopover> {
  late final CdnSpeedTest _test = CdnSpeedTest(sample: widget.sample);

  @override
  void initState() {
    super.initState();
    widget.onTestStart?.call();
  }

  @override
  void dispose() {
    _test.dispose();
    widget.onTestEnd?.call();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GlassSingleSelectPopover<CDNService>(
      title: 'CDN 设置',
      value: VideoUtils.cdnService,
      values: [for (final item in CDNService.values) (item, item.desc)],
      close: widget.close,
      onSelected: widget.onSelected,
      subtitleBuilder: _test.enabled
          ? (context, item) => ValueListenableBuilder<String?>(
              valueListenable: _test.results[item.index],
              builder: (context, value, _) => Text(
                value ?? '---',
                style: const TextStyle(fontSize: 13),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            )
          : null,
    );
  }
}
