import 'dart:convert';

import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:dio/dio.dart';
import 'package:hive_ce/hive.dart';

/// A failure the user can act on: a missing setting, an unreachable endpoint,
/// or an answer that is not the JSON the prompt asked for.
class AiCopyException implements Exception {
  const AiCopyException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// How likely the video copy is AI generated, 0 (human) to 100 (certain).
class AiCopyResult {
  const AiCopyResult({required this.score, required this.reason});

  final int score;
  final String reason;

  bool get isSuspicious => score >= AiCopyService.suspiciousScore;

  Map<String, Object?> toJson() => {'s': score, 'r': reason};

  static AiCopyResult? fromJson(Object? json) {
    if (json is! Map) return null;
    final score = json['s'];
    final reason = json['r'];
    if (score is! int || reason is! String) return null;
    return AiCopyResult(score: score, reason: reason);
  }
}

/// Scores a video's title and description with any OpenAI-compatible chat
/// endpoint the user configured (OpenAI, DeepSeek, Ollama, LM Studio, ...).
///
/// Only ever runs on demand from the video page: nothing is sent in the
/// background, and a result is cached per bvid so reopening a video costs
/// nothing.
abstract final class AiCopyService {
  /// Score at or above which the result is shown as 疑似 AI 文案.
  static const int suspiciousScore = 70;

  /// Keeps the cached scores from growing without bound; the oldest bvid is
  /// dropped once the limit is reached.
  static const int _maxCacheEntries = 200;

  static const String _systemPrompt =
      '你是内容风控助手。判断用户给出的视频标题和简介是否像 AI 批量生成的营销文案。'
      '只输出一个 JSON 对象，不要输出其他内容，格式为'
      '{"score": 0 到 100 的整数, "reason": "不超过 60 字的中文理由"}。'
      'score 越高表示越像 AI 生成。';

  static final Box _cache = GStorage.localCache;

  /// The API key is optional so that a local Ollama or LM Studio needs no
  /// secret at all.
  static bool get isConfigured =>
      Pref.aiBaseUrl.trim().isNotEmpty && Pref.aiModel.trim().isNotEmpty;

  static String get _endpoint {
    var base = Pref.aiBaseUrl.trim();
    while (base.endsWith('/')) {
      base = base.substring(0, base.length - 1);
    }
    if (base.endsWith('/chat/completions')) {
      return base;
    }
    return '$base/chat/completions';
  }

  /// The cached score for [bvid], if this video was checked before.
  static AiCopyResult? cached(String bvid) {
    final raw = _cache.get(LocalCacheKey.aiCopyCache);
    if (raw is! Map) return null;
    final value = raw[bvid];
    if (value is! String) return null;
    try {
      return AiCopyResult.fromJson(jsonDecode(value));
    } catch (_) {
      return null;
    }
  }

  /// Sends the copy to the endpoint and caches what comes back.
  ///
  /// Throws [AiCopyException] with a message meant for a toast.
  static Future<AiCopyResult> analyze({
    required String bvid,
    required String title,
    String? desc,
  }) async {
    final content = await _chat([
      {'role': 'system', 'content': _systemPrompt},
      {
        'role': 'user',
        'content': '标题：$title\n简介：${_clip(desc)}',
      },
    ], maxTokens: 400);
    final result = _parse(content);
    _writeCache(bvid, result);
    return result;
  }

  /// Returns null when the endpoint answered, or the reason it did not.
  static Future<String?> testConnection() async {
    try {
      await _chat([
        {'role': 'user', 'content': '回复 OK'},
      ], maxTokens: 8);
      return null;
    } on AiCopyException catch (e) {
      return e.message;
    }
  }

  /// The description can be long; 800 characters is enough for a verdict and
  /// keeps the request cheap.
  static String _clip(String? desc) {
    if (desc == null) return '';
    final text = desc.trim();
    return text.length > 800 ? '${text.substring(0, 800)}…' : text;
  }

  static AiCopyResult _parse(String content) {
    final start = content.indexOf('{');
    final end = content.lastIndexOf('}');
    if (start == -1 || end <= start) {
      throw const AiCopyException('接口返回的内容无法解析');
    }
    Object? json;
    try {
      json = jsonDecode(content.substring(start, end + 1));
    } on FormatException {
      throw const AiCopyException('接口返回的内容无法解析');
    }
    if (json is! Map) {
      throw const AiCopyException('接口返回的内容无法解析');
    }
    final rawScore = json['score'];
    final score = rawScore is num ? rawScore : num.tryParse('$rawScore');
    if (score == null) {
      throw const AiCopyException('接口返回的内容缺少评分');
    }
    final reason = json['reason'];
    return AiCopyResult(
      score: score.round().clamp(0, 100).toInt(),
      reason: reason is String ? reason.trim() : '',
    );
  }

  static Future<String> _chat(
    List<Map<String, String>> messages, {
    required int maxTokens,
  }) async {
    if (!isConfigured) {
      throw const AiCopyException('请先在设置中配置 AI 接口');
    }
    final apiKey = Pref.aiApiKey.trim();
    final dio = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 15),
        sendTimeout: const Duration(seconds: 15),
        receiveTimeout: const Duration(seconds: 60),
      ),
    );
    Response<dynamic> res;
    try {
      res = await dio.post<dynamic>(
        _endpoint,
        data: {
          'model': Pref.aiModel.trim(),
          'messages': messages,
          'temperature': .2,
          'max_tokens': maxTokens,
        },
        options: Options(
          headers: {
            if (apiKey.isNotEmpty) 'Authorization': 'Bearer $apiKey',
            'Content-Type': 'application/json',
          },
        ),
      );
    } on DioException catch (e) {
      throw AiCopyException(_describe(e));
    }
    final data = res.data;
    if (data is! Map) {
      throw const AiCopyException('接口返回格式不正确');
    }
    final choices = data['choices'];
    if (choices is! List || choices.isEmpty) {
      throw AiCopyException(_errorMessage(data) ?? '接口没有返回内容');
    }
    final message = choices.first;
    final content = message is Map
        ? (message['message'] is Map
              ? (message['message'] as Map)['content']
              : null)
        : null;
    if (content is! String || content.trim().isEmpty) {
      throw const AiCopyException('接口没有返回内容');
    }
    return content;
  }

  static String? _errorMessage(Object? data) {
    if (data is! Map) return null;
    final error = data['error'];
    if (error is Map && error['message'] is String) {
      return '接口报错：${error['message']}';
    }
    return null;
  }

  static String _describe(DioException e) => switch (e.type) {
    DioExceptionType.connectionTimeout ||
    DioExceptionType.sendTimeout ||
    DioExceptionType.receiveTimeout => '接口响应超时',
    DioExceptionType.badResponse => _describeBadResponse(e),
    DioExceptionType.connectionError => '无法连接接口，请检查地址和网络',
    DioExceptionType.badCertificate => '接口证书无效',
    DioExceptionType.cancel => '请求已取消',
    _ => '请求失败：${e.message ?? '未知错误'}',
  };

  static String _describeBadResponse(DioException e) {
    final status = e.response?.statusCode;
    final detail = _errorMessage(e.response?.data);
    return detail == null ? '接口报错：HTTP $status' : '$detail（HTTP $status）';
  }

  static void _writeCache(String bvid, AiCopyResult result) {
    final raw = _cache.get(LocalCacheKey.aiCopyCache);
    final map = <String, String>{
      if (raw is Map)
        for (final entry in raw.entries)
          if (entry.key is String && entry.value is String)
            entry.key as String: entry.value as String,
      bvid: jsonEncode(result.toJson()),
    };
    while (map.length > _maxCacheEntries) {
      map.remove(map.keys.first);
    }
    _cache.put(LocalCacheKey.aiCopyCache, map);
  }
}
