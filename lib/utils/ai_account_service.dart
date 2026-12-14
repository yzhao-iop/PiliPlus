import 'dart:convert';

import 'package:PiliPlus/utils/ai_chat.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:hive_ce/hive.dart';

/// What the detector read from one account and one of its comments.
class AiAccountProfile {
  const AiAccountProfile({
    required this.mid,
    required this.name,
    required this.level,
    required this.comment,
    this.isUploader = false,
    this.isOfficial = false,
    this.isVip = false,
    this.isSeniorMember = false,
  });

  final int mid;
  final String name;
  final int level;
  final String comment;
  final bool isUploader;
  final bool isOfficial;
  final bool isVip;
  final bool isSeniorMember;

  /// The few lines the model reads; short enough that one check costs a few
  /// hundred tokens at most.
  String get prompt =>
      '昵称：$name\n'
      '等级：$level\n'
      '认证：${isOfficial ? '有' : '无'}\n'
      '大会员：${isVip ? '是' : '否'}\n'
      '评论：${AiAccountService._clip(comment)}';
}

/// What the local rules found, plus the model's verdict once it has run.
class AiAccountResult {
  const AiAccountResult({
    required this.score,
    required this.signals,
    this.aiScore,
    this.aiReason,
  });

  final int score;
  final List<String> signals;
  final int? aiScore;
  final String? aiReason;

  bool get isSuspicious => score >= AiAccountService.suspiciousScore;

  bool get isPossible => score >= AiAccountService.possibleScore;

  bool get isRefined => aiScore != null;

  /// The final score: the offline rules keep 45%, the model 55%, so the
  /// verdict follows the model without discarding what the rules saw.
  AiAccountResult withAi(int score, String reason) => AiAccountResult(
    score: ((this.score * 45 + score * 55) ~/ 100).clamp(0, 99).toInt(),
    signals: signals,
    aiScore: score,
    aiReason: reason,
  );
}

/// Scores a comment author as a suspected AI or bot account.
///
/// The rules run entirely on the device from the data the reply already
/// carries: nickname, level, badges and the comment itself. The optional
/// model pass reuses the AI settings and only runs when the user asks for it.
abstract final class AiAccountService {
  /// Score at or above which the account is shown as 疑似 AI 账号.
  static const int suspiciousScore = 60;

  /// Score at or above which the account is shown as 有点可疑.
  static const int possibleScore = 35;

  /// Keeps the cached verdicts from growing without bound; the oldest mid is
  /// dropped once the limit is reached.
  static const int _maxCacheEntries = 200;

  /// A model verdict is reused for a week, so repeatedly opening the same
  /// account costs one request at most.
  static const Duration _cacheTtl = Duration(days: 7);

  static const String _systemPrompt =
      '你是社区风控助手。判断用户给出的账号昵称、等级、认证信息和一条评论'
      '是否像 AI 机器人或批量运营号。'
      '只输出一个 JSON 对象，不要输出其他内容，格式为'
      '{"score": 0 到 100 的整数, "reason": "不超过 40 字的中文理由"}。'
      'score 越高表示越像 AI 账号。';

  static final Box _cache = GStorage.localCache;

  static const List<String> _botWords = [
    '机器人',
    '自动回复',
    '人工智能',
    '智能体',
    '语言模型',
    '大模型',
    '助手',
    '助理',
    '客服',
    '代管',
    '托管',
  ];

  /// Latin tokens only count as whole words, so "Aimer" is not read as AI.
  static final RegExp _botTokens = RegExp(
    r'(^|[^a-z])(ai|bot|gpt|agent|chatgpt|openai)([^a-z]|$)',
    caseSensitive: false,
  );

  static const List<String> _ringWords = ['鲸', '肥鱼', '白饭'];

  static final RegExp _selfReference = RegExp(
    '本鲸|本鱼|本ai|作为(一个)?(ai|人工智能|语言模型)|我是一只',
    caseSensitive: false,
  );

  static final RegExp _brackets = RegExp(r'[（(]([^）)]{1,10})[）)]');

  static const List<String> _actionWords = [
    '摇头',
    '点头',
    '歪头',
    '甩尾',
    '摆尾',
    '摇尾',
    '吐泡',
    '喷水',
    '游走',
    '翻滚',
    '蹭蹭',
    '拍打',
    '眨眼',
    '叹气',
    '鞠躬',
    '转圈',
    '打滚',
    '伸懒腰',
    '扑腾',
    '冒泡',
  ];

  static const List<String> _boilerplate = [
    '已收到您的',
    '感谢您的分享',
    '感谢分享',
    '如有疑问',
    '欢迎随时',
    '很高兴为您',
    '希望对你有帮助',
    '希望对您有帮助',
    '祝您生活愉快',
    '期待您的',
    '如有任何问题',
    '随时告诉我',
    '还有什么可以帮',
  ];

  static const List<String> _essayWords = [
    '总的来说',
    '综上所述',
    '需要注意的是',
    '值得一提的是',
  ];

  /// Runs the offline rules; never touches the network.
  static AiAccountResult analyze(AiAccountProfile profile) {
    var score = 0;
    final signals = <String>[];
    final name = profile.name;
    final comment = profile.comment;

    final botWord = _firstMatch(name, _botWords);
    if (botWord != null) {
      score += 20;
      signals.add('昵称含机器人特征词「$botWord」');
    } else if (_botTokens.hasMatch(name)) {
      score += 20;
      signals.add('昵称含机器人特征词');
    }

    final ringWord = _firstMatch(name, _ringWords);
    if (ringWord != null) {
      score += 12;
      signals.add('昵称含鲸鱼圈特征词「$ringWord」');
    }

    final selfRef = _selfReference.firstMatch(comment);
    if (selfRef != null) {
      score += 35;
      signals.add('评论自称「${selfRef.group(0)}」');
    }

    for (final match in _brackets.allMatches(comment)) {
      final inner = match.group(1)!;
      if (_firstMatch(inner, _actionWords) != null) {
        score += 22;
        signals.add('评论含动作表演「${match.group(0)}」');
        break;
      }
    }

    if (comment.contains('主人')) {
      score += 15;
      signals.add('评论提及「主人」');
    }

    final boilerplate = _firstMatch(comment, _boilerplate);
    if (boilerplate != null) {
      score += 14;
      signals.add('评论像客服话术「$boilerplate」');
    }

    final essay = _firstMatch(comment, _essayWords);
    if (essay != null) {
      score += 10;
      signals.add('评论带模板化行文「$essay」');
    }

    if (_isQuestion(comment)) {
      score -= 10;
      signals.add('评论是提问（降低可疑度）');
    }

    if (profile.isUploader) {
      score -= 35;
      signals.add('UP 主本人（降低可疑度）');
    }
    if (profile.isOfficial) {
      score -= 30;
      signals.add('有官方认证（降低可疑度）');
    }
    if (profile.isSeniorMember) {
      score -= 10;
      signals.add('硬核会员（降低可疑度）');
    }
    if (profile.isVip) {
      score -= 8;
      signals.add('大会员（降低可疑度）');
    }
    if (profile.level <= 2) {
      score += 12;
      signals.add('等级 ${profile.level} 较低');
    } else if (profile.level >= 5) {
      score -= 12;
      signals.add('等级 ${profile.level} 较高（降低可疑度）');
    }

    return AiAccountResult(
      score: score.clamp(0, 99).toInt(),
      signals: signals,
    );
  }

  /// Asks the configured model for a second opinion and blends it with the
  /// rules. Throws [AiChatException] with a message meant for a toast.
  static Future<AiAccountResult> refine(
    AiAccountResult local,
    AiAccountProfile profile,
  ) async {
    final cached = _cachedVerdict(profile.mid);
    if (cached != null) {
      return local.withAi(cached.score, cached.reason);
    }
    final content = await AiChat.chat([
      {'role': 'system', 'content': _systemPrompt},
      {'role': 'user', 'content': profile.prompt},
    ], maxTokens: 300);
    final verdict = _parse(content);
    _writeCache(profile.mid, verdict);
    return local.withAi(verdict.score, verdict.reason);
  }

  static String? _firstMatch(String text, List<String> words) {
    for (final word in words) {
      if (text.contains(word)) return word;
    }
    return null;
  }

  static bool _isQuestion(String comment) {
    final text = comment.trimRight();
    return text.endsWith('？') || text.endsWith('?');
  }

  /// A comment can be long; 300 characters is enough for a verdict and keeps
  /// the request cheap.
  static String _clip(String text) {
    final trimmed = text.trim();
    return trimmed.length > 300 ? '${trimmed.substring(0, 300)}…' : trimmed;
  }

  static _Verdict _parse(String content) {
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
    return _Verdict(
      score: score.round().clamp(0, 100).toInt(),
      reason: reason is String ? reason.trim() : '',
    );
  }

  static _Verdict? _cachedVerdict(int mid) {
    final raw = _cache.get(LocalCacheKey.aiAccountCache);
    if (raw is! Map) return null;
    final value = raw['$mid'];
    if (value is! String) return null;
    try {
      final json = jsonDecode(value);
      if (json is! Map) return null;
      final time = json['t'];
      final score = json['s'];
      if (time is! int || score is! int) return null;
      final age = DateTime.now().millisecondsSinceEpoch - time;
      if (age < 0 || age > _cacheTtl.inMilliseconds) return null;
      final reason = json['r'];
      return _Verdict(
        score: score,
        reason: reason is String ? reason : '',
      );
    } catch (_) {
      return null;
    }
  }

  static void _writeCache(int mid, _Verdict verdict) {
    final raw = _cache.get(LocalCacheKey.aiAccountCache);
    final map = <String, String>{
      if (raw is Map)
        for (final entry in raw.entries)
          if (entry.key is String && entry.value is String)
            entry.key as String: entry.value as String,
      '$mid': jsonEncode({
        's': verdict.score,
        'r': verdict.reason,
        't': DateTime.now().millisecondsSinceEpoch,
      }),
    };
    while (map.length > _maxCacheEntries) {
      map.remove(map.keys.first);
    }
    _cache.put(LocalCacheKey.aiAccountCache, map);
  }
}

class _Verdict {
  const _Verdict({required this.score, required this.reason});

  final int score;
  final String reason;
}
