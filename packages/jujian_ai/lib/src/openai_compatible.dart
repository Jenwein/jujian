import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'provider.dart';

/// OpenAI 兼容接口（`/chat/completions`）。DeepSeek、通义、豆包、OpenAI
/// 等服务商都提供这种接口。
class OpenAiCompatibleProvider implements AiProvider {
  OpenAiCompatibleProvider({
    required String baseUrl,
    required this.model,
    required this.apiKey,
    http.Client? client,
    this.timeout = const Duration(seconds: 120),
  }) : endpoint = endpointOf(baseUrl),
       _client = client ?? http.Client(),
       _ownsClient = client == null;

  final Uri endpoint;
  final String model;
  final String apiKey;
  final Duration timeout;
  final http.Client _client;
  final bool _ownsClient;

  /// 服务不支持“只回 JSON”的参数时记下来，之后不再带。
  bool _jsonMode = true;

  void close() {
    if (_ownsClient) _client.close();
  }

  /// 由用户填的地址得到请求地址：填到 `/v1` 这一级或者域名都可以，
  /// 已经写全 `/chat/completions` 的原样使用。
  static Uri endpointOf(String baseUrl) {
    var text = baseUrl.trim();
    while (text.endsWith('/')) {
      text = text.substring(0, text.length - 1);
    }
    if (!text.endsWith('/chat/completions')) text = '$text/chat/completions';
    final uri = Uri.tryParse(text);
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
      throw AiException(AiErrorKind.service, 'invalid address: $baseUrl');
    }
    if (uri.scheme != 'https' && uri.scheme != 'http') {
      throw AiException(AiErrorKind.service, 'invalid address: $baseUrl');
    }
    return uri;
  }

  @override
  Future<String> complete(AiRequest request) async {
    final withJson = request.json && _jsonMode;
    final response = await _post(_body(request, withJson));
    if (response.statusCode == 200) return _content(response);
    final detail = _errorDetail(response);
    // 有的服务商不认“只回 JSON”的参数：去掉它重发一次，格式由提示词约束。
    if (withJson &&
        response.statusCode == 400 &&
        detail.toLowerCase().contains('response_format')) {
      _jsonMode = false;
      final retry = await _post(_body(request, false));
      if (retry.statusCode == 200) return _content(retry);
      throw _error(retry, request);
    }
    throw _error(response, request);
  }

  Map<String, Object?> _body(AiRequest request, bool withJson) => {
    'model': model,
    'temperature': 0.2,
    'messages': [
      {'role': 'system', 'content': request.system},
      {
        'role': 'user',
        'content': request.images.isEmpty
            ? request.user
            : [
                {'type': 'text', 'text': request.user},
                for (final image in request.images)
                  {
                    'type': 'image_url',
                    'image_url': {
                      'url':
                          'data:${image.mediaType};base64,'
                          '${base64Encode(image.bytes)}',
                    },
                  },
              ],
      },
    ],
    if (withJson) 'response_format': {'type': 'json_object'},
  };

  Future<http.Response> _post(Map<String, Object?> body) async {
    try {
      return await _client
          .post(
            endpoint,
            headers: {
              'content-type': 'application/json',
              'authorization': 'Bearer $apiKey',
            },
            body: utf8.encode(jsonEncode(body)),
          )
          .timeout(timeout);
    } on TimeoutException {
      throw const AiException(AiErrorKind.network, 'timeout');
    } on http.ClientException catch (e) {
      throw AiException(AiErrorKind.network, e.message);
    } on Exception catch (e) {
      throw AiException(AiErrorKind.network, e.runtimeType.toString());
    }
  }

  String _content(http.Response response) {
    try {
      final json = jsonDecode(utf8.decode(response.bodyBytes));
      if (json is Map) {
        final choices = json['choices'];
        if (choices is List && choices.isNotEmpty) {
          final first = choices.first;
          final message = first is Map ? first['message'] : null;
          final content = message is Map ? message['content'] : null;
          if (content is String && content.trim().isNotEmpty) return content;
        }
      }
    } on FormatException {
      // 落到下面统一报错。
    }
    throw const AiException(AiErrorKind.badResponse, 'empty reply');
  }

  String _errorDetail(http.Response response) {
    var text = '';
    try {
      final json = jsonDecode(utf8.decode(response.bodyBytes));
      if (json is Map) {
        final error = json['error'];
        if (error is Map && error['message'] is String) {
          text = error['message'] as String;
        } else if (error is String) {
          text = error;
        } else if (json['message'] is String) {
          text = json['message'] as String;
        }
      }
    } on FormatException {
      // 不是 JSON 时只报状态码。
    }
    text = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (text.length > 160) text = '${text.substring(0, 160)}…';
    return text.isEmpty
        ? 'HTTP ${response.statusCode}'
        : 'HTTP ${response.statusCode} $text';
  }

  AiException _error(http.Response response, AiRequest request) {
    final detail = _errorDetail(response);
    final lower = detail.toLowerCase();
    return AiException(switch (response.statusCode) {
      401 || 403 => AiErrorKind.invalidKey,
      402 || 429 => AiErrorKind.quota,
      400 || 404 || 415 || 422
          when request.images.isNotEmpty &&
              (lower.contains('image') ||
                  lower.contains('vision') ||
                  lower.contains('multimodal') ||
                  lower.contains('content') ||
                  lower.contains('deserialize')) =>
        AiErrorKind.noVision,
      _ => AiErrorKind.service,
    }, detail);
  }
}
