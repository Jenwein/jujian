import 'dart:io';

import 'package:jujian_mcp_bridge/jujian_mcp_bridge.dart';

Future<void> main(List<String> arguments) async {
  final env = Platform.environment;
  final token = env[tokenVariable];
  if (token == null || token.isEmpty) {
    stderr.writeln('没有找到访问令牌：请把居见设置里的令牌放进环境变量 $tokenVariable');
    exitCode = 64;
    return;
  }
  final endpoint = Uri.tryParse(env[endpointVariable] ?? defaultEndpoint);
  if (endpoint == null ||
      !const {'127.0.0.1', 'localhost'}.contains(endpoint.host)) {
    stderr.writeln('$endpointVariable 必须是本机地址，例如 $defaultEndpoint');
    exitCode = 64;
    return;
  }
  final bridge = Bridge(endpoint: endpoint, token: token);
  try {
    await run(bridge, stdin, stdout);
    await stdout.flush();
  } finally {
    bridge.close();
  }
}
