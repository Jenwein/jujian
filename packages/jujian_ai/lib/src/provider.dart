import 'dart:convert';
import 'dart:typed_data';

import 'package:jujian_core/jujian_core.dart';

/// 随请求发给模型的一张图片。
class AiImage {
  const AiImage(this.bytes, this.mediaType);
  final Uint8List bytes;

  /// 例如 `image/png`。
  final String mediaType;
}

/// 一次请求：系统提示词、用户内容，以及要不要模型只回 JSON。
class AiRequest {
  const AiRequest({
    required this.system,
    required this.user,
    this.images = const [],
    this.json = false,
  });

  final String system;
  final String user;
  final List<AiImage> images;

  /// 为真时要求模型只回一个 JSON 对象。
  final bool json;
}

enum AiErrorKind {
  /// 密钥无效或没有权限。
  invalidKey,

  /// 余额不足，或者访问频率超过限额。
  quota,

  /// 连不上服务。
  network,

  /// 模型不接受图片。
  noVision,

  /// 模型的回复不是要求的格式。
  badResponse,

  /// 服务返回了别的错误。
  service,
}

class AiException implements Exception {
  const AiException(this.kind, this.detail);
  final AiErrorKind kind;

  /// 服务给出的原始说明，用于排查。
  final String detail;

  /// 给用户看的说明。
  String get message => switch (kind) {
    AiErrorKind.invalidKey => tr(
      'AI 密钥不可用（$detail）',
      'The AI key cannot be used ($detail)',
    ),
    AiErrorKind.quota => tr(
      'AI 服务的余额或用量不够（$detail）',
      'The AI service is out of credit or over its limit ($detail)',
    ),
    AiErrorKind.network => tr(
      '连不上 AI 服务（$detail）',
      'Could not reach the AI service ($detail)',
    ),
    AiErrorKind.noVision => tr(
      '现在配置的模型不能看图片（$detail）',
      'The configured model cannot read images ($detail)',
    ),
    AiErrorKind.badResponse => tr(
      'AI 的回复不是要求的格式（$detail）',
      'The AI reply was not in the required format ($detail)',
    ),
    AiErrorKind.service => tr(
      'AI 服务返回了错误（$detail）',
      'The AI service returned an error ($detail)',
    ),
  };

  @override
  String toString() => message;
}

/// 一个服务商：发送消息，取回模型的回复文字。出错时抛出 [AiException]。
abstract interface class AiProvider {
  Future<String> complete(AiRequest request);
}

/// 从模型的回复里取出 JSON 对象：允许前后有说明文字或代码块标记。
Map<String, Object?> parseJsonObject(String reply) {
  final start = reply.indexOf('{');
  final end = reply.lastIndexOf('}');
  if (start >= 0 && end > start) {
    try {
      final value = jsonDecode(reply.substring(start, end + 1));
      if (value is Map<String, Object?>) return value;
    } on FormatException {
      // 落到下面统一报错。
    }
  }
  throw AiException(AiErrorKind.badResponse, _head(reply));
}

String _head(String text) {
  final t = text.trim().replaceAll(RegExp(r'\s+'), ' ');
  return t.length <= 80 ? t : '${t.substring(0, 80)}…';
}
