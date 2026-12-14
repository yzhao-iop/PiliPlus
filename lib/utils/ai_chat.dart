import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:dio/dio.dart';

/// A failure the user can act on: a missing setting, an unreachable endpoint,
/// or an answer that is not the JSON the prompt asked for.
class AiChatException implements Exception {
  const AiChatException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// The OpenAI-compatible chat call shared by the AI features, so the
/// endpoint, timeouts and error wording stay identical everywhere.
abstract final class AiChat {
  /// The API key is optional so that a local Ollama or LM Studio needs no
  /// secret at all.
  static bool get isConfigured =>
      Pref.aiBaseUrl.trim().isNotEmpty && Pref.aiModel.trim().isNotEmpty;

  static String get endpoint {
    var base = Pref.aiBaseUrl.trim();
    while (base.endsWith('/')) {
      base = base.substring(0, base.length - 1);
    }
    if (base.endsWith('/chat/completions')) {
      return base;
    }
    return '$base/chat/completions';
  }

  /// Sends [messages] and returns the assistant's text.
  ///
  /// Throws [AiChatException] with a message meant for a toast.
  static Future<String> chat(
    List<Map<String, String>> messages, {
    required int maxTokens,
  }) async {
    if (!isConfigured) {
      throw const AiChatException('请先在设置中配置 AI 接口');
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
        endpoint,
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
      throw AiChatException(describe(e));
    }
    final data = res.data;
    if (data is! Map) {
      throw const AiChatException('接口返回格式不正确');
    }
    final choices = data['choices'];
    if (choices is! List || choices.isEmpty) {
      throw AiChatException(errorMessage(data) ?? '接口没有返回内容');
    }
    final message = choices.first;
    final content = message is Map
        ? (message['message'] is Map
              ? (message['message'] as Map)['content']
              : null)
        : null;
    if (content is! String || content.trim().isEmpty) {
      throw const AiChatException('接口没有返回内容');
    }
    return content;
  }

  static String? errorMessage(Object? data) {
    if (data is! Map) return null;
    final error = data['error'];
    if (error is Map && error['message'] is String) {
      return '接口报错：${error['message']}';
    }
    return null;
  }

  static String describe(DioException e) => switch (e.type) {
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
    final detail = errorMessage(e.response?.data);
    return detail == null ? '接口报错：HTTP $status' : '$detail（HTTP $status）';
  }
}
