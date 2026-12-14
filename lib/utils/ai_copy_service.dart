import 'dart:convert';

import 'package:PiliPlus/utils/ai_chat.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:hive_ce/hive.dart';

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

  static bool get isConfigured => AiChat.isConfigured;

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
  /// Throws [AiChatException] with a message meant for a toast.
  static Future<AiCopyResult> analyze({
    required String bvid,
    required String title,
    String? desc,
  }) async {
    final content = await AiChat.chat([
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
      await AiChat.chat([
        {'role': 'user', 'content': '回复 OK'},
      ], maxTokens: 8);
      return null;
    } on AiChatException catch (e) {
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
      throw const AiChatException('接口返回的内容无法解析');
    }
    Object? json;
    try {
      json = jsonDecode(content.substring(start, end + 1));
    } on FormatException {
      throw const AiChatException('接口返回的内容无法解析');
    }
    if (json is! Map) {
      throw const AiChatException('接口返回的内容无法解析');
    }
    final rawScore = json['score'];
    final score = rawScore is num ? rawScore : num.tryParse('$rawScore');
    if (score == null) {
      throw const AiChatException('接口返回的内容缺少评分');
    }
    final reason = json['reason'];
    return AiCopyResult(
      score: score.round().clamp(0, 100).toInt(),
      reason: reason is String ? reason.trim() : '',
    );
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
