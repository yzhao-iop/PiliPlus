import 'dart:convert' show jsonEncode, utf8;

import 'package:PiliPlus/build_config.dart';
import 'package:PiliPlus/common/constants.dart';
import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/sponsor_block_api.dart';
import 'package:PiliPlus/models/common/sponsor_block/post_segment_model.dart';
import 'package:PiliPlus/models/common/sponsor_block/segment_type.dart';
import 'package:PiliPlus/models_new/sponsor_block/segment_item.dart';
import 'package:PiliPlus/models_new/sponsor_block/user_info.dart';
import 'package:PiliPlus/services/local_segment_db.dart';
import 'package:PiliPlus/utils/accounts/account.dart' show NoAccount;
import 'package:PiliPlus/utils/sponsor_block_server.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kDebugMode, debugPrint;

typedef _ServerResponse = ({
  Response res,
  SponsorBlockApiStyle style,
  String server,
});

/// https://github.com/BilibiliSponsorBlock/plugin
abstract final class SponsorBlock {
  static String get blockServer =>
      SponsorBlockServer.normalize(Pref.blockServer);

  static String get _fallbackServer {
    final fallback = SponsorBlockServer.normalize(Pref.blockFallbackServer);
    if (!SponsorBlockServer.isValid(fallback) || fallback == blockServer) {
      return '';
    }
    return fallback;
  }

  static final options = Options(
    followRedirects: true,
    extra: const {'account': NoAccount()},
    // https://github.com/BilibiliSponsorBlock/plugin
    headers: kDebugMode
        ? null
        : {
            'origin': Constants.appName,
            'x-ext-version': BuildConfig.versionName,
          },
    validateStatus: (status) => true,
  );

  static Error getErrMsg(Response res) {
    final data = res.data;
    String? detail;
    if (data is Map) {
      final error = data['error'];
      if (error is String && error.isNotEmpty) {
        detail = _errorText(error);
      }
    } else if (data is String && data.isNotEmpty && data.length < 200) {
      detail = data.trim();
    }

    String statusMessage = switch (res.statusCode) {
      200 => '意料之外的响应',
      400 => '参数错误',
      403 => '被自动审核机制拒绝',
      404 => '未找到数据',
      405 => '重复操作',
      409 => '重复提交',
      422 => '来源或时长不匹配',
      429 => '提交太快（触发速率控制）',
      500 => '服务器无法获取信息',
      503 => '服务器暂时不可用',
      -1 => data is Map && data['message'] != null
          ? data['message'].toString()
          : '网络请求失败',
      _ => res.statusMessage ?? res.statusCode.toString(),
    };

    if (detail != null) {
      statusMessage = '$statusMessage：$detail';
    }
    return Error(statusMessage, code: res.statusCode);
  }

  static String _errorText(String error) => switch (error) {
    'invalid_install_token' => '用户ID格式无效，请重新生成',
    'invalid_video' => '视频参数无效',
    'invalid_submission' => '提交的片段格式错误',
    'invalid_segment' => '片段起止时间无效',
    'duplicate_in_request' => '提交的片段存在重复',
    'invalid_binding' => '搬运视频绑定信息无效',
    'invalid_target' => '片段不存在或已失效',
    'invalid_vote' => '投票无效',
    'duplicate_vote' => '已经投过票了',
    'source_or_duration_mismatch' => '视频来源或时长不匹配',
    'no_matching_segments' => '未找到匹配的片段',
    'community_disabled' => '服务器未启用社区功能',
    'binding_not_found' => '未找到绑定记录',
    'invalid_body' => '请求格式错误',
    'invalid_year' => '年份参数无效',
    'unsupported_operation' => '服务器不支持该操作',
    'daily_capacity' => '今日操作次数已达上限',
    _ => error,
  };

  static String _api(String url) => '$blockServer/api/$url';

  static bool _isRetryableStatus(int? status) =>
      status == null || status == -1 || (status >= 500 && status < 600);

  /// Runs one read against the primary server, retrying the configured
  /// fallback when the primary cannot be reached (`-1`) or answers a server
  /// error (5xx).
  ///
  /// The request builder receives the server address and its API dialect, so
  /// each server is asked in the dialect it speaks.
  ///
  /// Only reads go through here. A write may already have landed on the
  /// primary before the connection dropped, and replaying it against a second
  /// server would apply it twice.
  static Future<_ServerResponse> _readAcrossServers(
    Future<Response> Function(String server, SponsorBlockApiStyle style)
    request,
  ) async {
    final primary = blockServer;
    final primaryStyle = SponsorBlockServer.styleOf(primary);
    final fallback = _fallbackServer;

    Response res;
    try {
      res = await request(primary, primaryStyle);
    } catch (_) {
      if (fallback.isEmpty) rethrow;
      final fallbackStyle = SponsorBlockServer.styleOf(fallback);
      final fallbackRes = await request(fallback, fallbackStyle);
      return (res: fallbackRes, style: fallbackStyle, server: fallback);
    }
    if (fallback.isEmpty || !_isRetryableStatus(res.statusCode)) {
      return (res: res, style: primaryStyle, server: primary);
    }
    final fallbackStyle = SponsorBlockServer.styleOf(fallback);
    try {
      final fallbackRes = await request(fallback, fallbackStyle);
      return (res: fallbackRes, style: fallbackStyle, server: fallback);
    } catch (_) {
      return (res: res, style: primaryStyle, server: primary);
    }
  }

  static Future<Response> _get(
    String url, {
    Map<String, dynamic>? queryParameters,
  }) async {
    final result = await _readAcrossServers(
      (server, style) => Request().get(
        '$server/api/$url',
        queryParameters: queryParameters,
        options: options,
      ),
    );
    return result.res;
  }

  static Future<_ServerResponse> _getSegments(
    String bvid,
    int cid, {
    int? duration,
  }) => _readAcrossServers((server, style) async {
    if (style == SponsorBlockApiStyle.official) {
      return Request().get(
        '$server/api/${SponsorBlockApi.skipSegments}',
        queryParameters: {'videoID': bvid, 'cid': cid.toString()},
        options: options,
      );
    }
    // 社区版接口使用 bv 参数，并支持通过已绑定的搬运视频片段兜底
    var res = await Request().get(
      '$server/api/${SponsorBlockApi.segments}',
      queryParameters: {'bv': bvid, 'cid': cid.toString()},
      options: options,
    );
    if (res.statusCode == 200 &&
        res.data is List &&
        (res.data as List).isEmpty &&
        duration != null &&
        duration > 0) {
      final source = await _getPortSource(
        bvid: bvid,
        cid: cid,
        server: server,
      );
      if (source != null) {
        res = await Request().get(
          '$server/api/${SponsorBlockApi.segments}',
          queryParameters: {
            'bv': bvid,
            'cid': cid.toString(),
            'source': source,
            'duration': duration,
          },
          options: options,
        );
      }
    }
    return res;
  });

  static List<SegmentItemModel> _parseSegments(
    List list,
    SponsorBlockApiStyle style,
  ) {
    final segments = <SegmentItemModel>[];
    for (final raw in list) {
      if (raw is! Map) continue;
      try {
        final map = Map<String, dynamic>.from(raw);
        segments.add(
          style == SponsorBlockApiStyle.official
              ? SegmentItemModel.fromJson(map)
              : SegmentItemModel.fromCommunityJson(map),
        );
      } catch (e) {
        if (kDebugMode) debugPrint('failed to parse sponsorblock segment: $e');
      }
    }
    return segments;
  }

  /// [duration] 为视频时长（秒），用于合并已绑定搬运视频的片段
  static Future<LoadingState<List<SegmentItemModel>>> getSkipSegments({
    required String bvid,
    required int cid,
    int? duration,
  }) async {
    final local = await LocalSegmentDatabase.instance.query(bvid, cid);

    _ServerResponse fetched;
    try {
      fetched = await _getSegments(bvid, cid, duration: duration);
    } catch (_) {
      // 网络异常时用本地快照兜底
      if (local != null && local.isNotEmpty) {
        return Success(local);
      }
      rethrow;
    }

    final res = fetched.res;
    if (res.statusCode == 200 && res.data is List) {
      return Success(
        _mergeLocalSegments(
          _parseSegments(res.data as List, fetched.style),
          local,
        ),
      );
    }
    if (local != null && local.isNotEmpty) {
      return Success(local);
    }
    return getErrMsg(res);
  }

  /// 合并本地快照与在线结果。
  ///
  /// 同一片段（起止时间与分类相同）优先保留在线版本，因为在线数据带有
  /// UUID 与投票数，可以继续参与投票和失效反馈。
  static List<SegmentItemModel> _mergeLocalSegments(
    List<SegmentItemModel> remote,
    List<SegmentItemModel>? local,
  ) {
    if (local == null || local.isEmpty) {
      return remote;
    }
    final merged = [...remote];
    final keys = <String>{
      for (final item in merged)
        '${item.segment.first}-${item.segment.last}-${item.category}',
    };
    for (final item in local) {
      final key = '${item.segment.first}-${item.segment.last}-${item.category}';
      if (keys.add(key)) {
        merged.add(item);
      }
    }
    return merged;
  }

  static Future<LoadingState<void>> voteOnSponsorTime({
    required String uuid,
    int? type,
    SegmentType? category,
  }) async {
    assert((type == null) != (category == null));
    final style = SponsorBlockServer.styleOf(blockServer);
    final res = style == SponsorBlockApiStyle.official
        ? await Request().post(
            _api(SponsorBlockApi.voteOnSponsorTime),
            queryParameters: {
              'UUID': uuid,
              'userID': Pref.blockUserID,
              'type': ?type,
              'category': ?category?.name,
            },
            options: options,
          )
        : await Request().post(
            _api(SponsorBlockApi.voteOnSponsorTime),
            data: {
              'token': Pref.blockUserID,
              'UUID': uuid,
              'type': ?type,
              'category': ?category?.name,
            },
            options: options,
          );
    return res.statusCode == 200 ? const Success(null) : getErrMsg(res);
  }

  static Future<LoadingState<void>> viewedVideoSponsorTime(String uuid) async {
    final res = await Request().post(
      _api(SponsorBlockApi.viewedVideoSponsorTime),
      data: {'UUID': uuid},
      options: options,
    );
    return res.statusCode == 200 ? const Success(null) : getErrMsg(res);
  }

  static Future<LoadingState<void>> readyStatus() async {
    final res = await _get(SponsorBlockApi.ready);
    if (res.statusCode == 200) {
      // 官方服务器返回纯文本 OK，社区服务器返回 {"ready": true}
      final data = res.data;
      if (data is Map && data['ready'] == false) {
        return getErrMsg(res);
      }
      return const Success(null);
    }
    return getErrMsg(res);
  }

  static const _userInfoValues = ['viewCount', 'minutesSaved', 'segmentCount'];

  static Future<LoadingState<UserInfo>> userInfo() async {
    try {
      final result = await _readAcrossServers((server, style) {
        if (style == SponsorBlockApiStyle.official) {
          return Request().get(
            '$server/api/${SponsorBlockApi.userInfo}',
            queryParameters: {
              'userID': Pref.blockUserID,
              'values': jsonEncode(_userInfoValues),
            },
            options: options,
          );
        }
        return Request().post(
          '$server/api/${SponsorBlockApi.contributionStats}',
          data: {'token': Pref.blockUserID, 'year': DateTime.now().year},
          options: options,
        );
      });
      final res = result.res;
      if (res.statusCode == 200) {
        if (res.data case final Map data) {
          try {
            final json = Map<String, dynamic>.from(data);
            return Success(
              result.style == SponsorBlockApiStyle.official
                  ? UserInfo.fromJson(json)
                  : UserInfo.fromCommunityStats(json),
            );
          } catch (e) {
            if (kDebugMode) {
              debugPrint('failed to parse sponsorblock user info: $e');
            }
          }
        }
      }
      return getErrMsg(res);
    } catch (e) {
      return Error(e.toString(), code: -1);
    }
  }

  static String _segmentKey(String category, num start, num end) =>
      '$category-${(start * 1000).round()}-${(end * 1000).round()}';

  static List<SegmentItemModel> _parsePostedSegments(
    List list,
    List<PostSegmentModel> submitted,
    int cid,
    double videoDuration,
  ) {
    final byKey = <String, PostSegmentModel>{
      for (final item in submitted)
        _segmentKey(
          item.category.name,
          item.segment.first,
          item.segment.second,
        ): item,
    };
    final out = <SegmentItemModel>[];
    for (final raw in list) {
      if (raw is! Map) continue;
      try {
        final map = Map<String, dynamic>.from(raw);
        final item = SegmentItemModel.fromJson(map)
          ..cid ??= cid.toString()
          ..videoDuration ??= videoDuration * 1000;
        if (map['actionType'] == null) {
          final submittedItem = byKey[_segmentKey(
            item.category,
            item.segment.first / 1000,
            item.segment.last / 1000,
          )];
          if (submittedItem != null) {
            item.actionType = submittedItem.actionType.name;
          }
        }
        out.add(item);
      } catch (e) {
        if (kDebugMode) debugPrint('failed to parse sponsorblock segment: $e');
      }
    }
    return out;
  }

  static Future<LoadingState<List<SegmentItemModel>>> postSkipSegments({
    required String bvid,
    required int cid,
    required double videoDuration,
    required List<PostSegmentModel> segments,
  }) async {
    if (segments.isEmpty || segments.length > 5) {
      return const Error('每次最多提交5个片段');
    }
    final style = SponsorBlockServer.styleOf(blockServer);
    final res = await Request().post(
      _api(SponsorBlockApi.skipSegments),
      data: {
        if (style == SponsorBlockApiStyle.official) ...{
          'userID': Pref.blockUserID,
          'userAgent': kDebugMode
              ? Constants.userAgent
              : '${Constants.appName}/${BuildConfig.versionName}',
        } else
          'token': Pref.blockUserID,
        'videoID': bvid,
        'cid': cid.toString(),
        'videoDuration': videoDuration,
        'segments': segments
            .map(
              (item) => {
                'segment': [item.segment.first, item.segment.second],
                'category': item.category.name,
                'actionType': item.actionType.name,
              },
            )
            .toList(),
      },
      options: options,
    );

    if (res.statusCode == 200) {
      if (res.data case final List list) {
        return Success(
          _parsePostedSegments(list, segments, cid, videoDuration),
        );
      }
    }
    return getErrMsg(res);
  }

  /// 服务端按 BVID 的 SHA-256 前 4 位建立索引
  /// {
  ///   "bvID": string,     // B站视频BVID
  ///   "cid": string,      // 视频CID
  ///   "ytbID": string,    // YouTube视频ID
  ///   "UUID": string,     // 绑定记录的UUID（不是视频中片段的UUID，是绑定记录本身的UUID）
  ///   "votes": int,       // 绑定记录的投票数
  ///   "locked": int,      // 绑定记录是否锁定
  /// }
  /// TODO: show port video info dialog
  static Future<LoadingState<String>> getPortVideo({
    required String bvid,
    required int cid,
  }) async {
    final ytbId = await _getPortSource(bvid: bvid, cid: cid);
    if (ytbId != null) {
      return Success(ytbId);
    }
    return const Error('未绑定搬运视频', code: 404);
  }

  static Future<String?> _getPortSource({
    required String bvid,
    required int cid,
    String? server,
  }) async {
    try {
      final prefix = sha256
          .convert(utf8.encode(bvid))
          .toString()
          .substring(0, 4);
      final res = server == null
          ? await _get('${SponsorBlockApi.portVideo}/$prefix')
          : await Request().get(
              '$server/api/${SponsorBlockApi.portVideo}/$prefix',
              options: options,
            );
      if (res.statusCode == 200) {
        if (res.data case final List list) {
          for (final item in list) {
            if (item is Map &&
                item['bvID'] == bvid &&
                item['cid'].toString() == cid.toString()) {
              if (item['ytbID'] case final String ytbId) {
                return ytbId;
              }
            }
          }
        }
      }
    } catch (_) {}
    return null;
  }

  static Future<LoadingState<String>> postPortVideo({
    required String bvid,
    required int cid,
    required String ytbId,
    required int videoDuration,
  }) async {
    final style = SponsorBlockServer.styleOf(blockServer);
    final res = await Request().post(
      _api(SponsorBlockApi.portVideo),
      data: {
        if (style == SponsorBlockApiStyle.official) ...{
          'userID': Pref.blockUserID,
        } else ...{
          'token': Pref.blockUserID,
          // 社区版服务端要求简介中解析出的来源与原片 ID 一致
          'pageSource': ytbId,
        },
        'bvID': bvid,
        'cid': cid.toString(),
        'ytbID': ytbId,
        'biliDuration': videoDuration,
      },
      options: options,
    );

    if (res.statusCode == 200) {
      if (res.data case final Map<String, dynamic> data) {
        if (data['UUID'] case final String uuid) {
          return Success(uuid);
        }
      }
    }
    return getErrMsg(res);
  }
}
