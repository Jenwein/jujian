/// 转接程序的核心：把一行行 JSON-RPC 消息转发给居见应用的 MCP 服务。
/// 它只做转发，不访问数据库。
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// 居见应用里 MCP 服务的默认地址。
const defaultEndpoint = 'http://127.0.0.1:47800/mcp';

/// 存放访问令牌的环境变量。
const tokenVariable = 'JUJIAN_MCP_TOKEN';

/// 存放服务地址的环境变量，端口改过时使用。
const endpointVariable = 'JUJIAN_MCP_URL';

class Bridge {
  Bridge({required this.endpoint, required this.token, HttpClient? client})
    : _client = client ?? HttpClient() {
    _client.connectionTimeout = const Duration(seconds: 5);
  }

  final Uri endpoint;
  final String token;
  final HttpClient _client;
  String? _sessionId;
  String? _protocolVersion;

  void close() => _client.close(force: true);

  Map<String, Object?> _error(Object? id, int code, String message) => {
    'jsonrpc': '2.0',
    'id': id,
    'error': {'code': code, 'message': message},
  };

  /// 转发一行消息，返回要写回给客户端的各行。
  Future<List<String>> forward(String line) async {
    final text = line.trim();
    if (text.isEmpty) return const [];
    final Object? message;
    try {
      message = jsonDecode(text);
    } on FormatException {
      return [jsonEncode(_error(null, -32700, '收到的内容不是合法的 JSON'))];
    }
    final id = message is Map ? message['id'] : null;
    final expectsReply =
        message is Map &&
        message.containsKey('id') &&
        message.containsKey('method');

    final HttpClientResponse response;
    try {
      final request = await _client.postUrl(endpoint);
      request.headers
        ..contentType = ContentType.json
        ..set(HttpHeaders.acceptHeader, 'application/json, text/event-stream')
        ..set(HttpHeaders.authorizationHeader, 'Bearer $token');
      if (_sessionId != null) {
        request.headers.set('mcp-session-id', _sessionId!);
      }
      if (_protocolVersion != null) {
        request.headers.set('MCP-Protocol-Version', _protocolVersion!);
      }
      request.add(utf8.encode(text));
      response = await request.close();
    } on SocketException {
      return _unreachable(expectsReply, id);
    } on HttpException {
      return _unreachable(expectsReply, id);
    } on TimeoutException {
      return _unreachable(expectsReply, id);
    }

    final body = await utf8.decodeStream(response);
    if (response.statusCode == HttpStatus.unauthorized ||
        response.statusCode == HttpStatus.forbidden) {
      return expectsReply
          ? [jsonEncode(_error(id, -32001, '访问令牌不对，请在居见的设置里核对 $tokenVariable'))]
          : const [];
    }
    _sessionId ??= response.headers.value('mcp-session-id');

    final out = <String>[];
    void take(String json) {
      final t = json.trim();
      if (t.isEmpty) return;
      try {
        final decoded = jsonDecode(t);
        if (decoded is Map && decoded['result'] is Map) {
          final version = (decoded['result'] as Map)['protocolVersion'];
          if (version is String) _protocolVersion = version;
        }
        out.add(jsonEncode(decoded));
      } on FormatException {
        // 不是 JSON 的内容不转发。
      }
    }

    final type = response.headers.contentType?.mimeType;
    if (type == 'text/event-stream') {
      final data = StringBuffer();
      for (final l in const LineSplitter().convert(body)) {
        if (l.startsWith('data:')) {
          data.write(l.substring(5).trimLeft());
        } else if (l.isEmpty) {
          take(data.toString());
          data.clear();
        }
      }
      take(data.toString());
    } else {
      take(body);
    }
    if (out.isEmpty && expectsReply) {
      out.add(
        jsonEncode(_error(id, -32000, '居见返回了错误（HTTP ${response.statusCode}）')),
      );
    }
    return out;
  }

  List<String> _unreachable(bool expectsReply, Object? id) => expectsReply
      ? [jsonEncode(_error(id, -32000, '居见未运行，或没有在设置里开启 MCP 服务'))]
      : const [];
}

/// 读取 [input] 的每一行并转发，把结果逐行写到 [output]。
Future<void> run(
  Bridge bridge,
  Stream<List<int>> input,
  StringSink output,
) async {
  final lines = input.transform(utf8.decoder).transform(const LineSplitter());
  await for (final line in lines) {
    for (final reply in await bridge.forward(line)) {
      output.writeln(reply);
    }
  }
}
