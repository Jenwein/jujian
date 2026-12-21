import 'dart:convert';

import 'package:jujian_mcp/jujian_mcp.dart';
import 'package:jujian_mcp_bridge/jujian_mcp_bridge.dart';
import 'package:jujian_store/jujian_store.dart';
import 'package:test/test.dart';

String _request(int id, String method, [Map<String, Object?>? params]) =>
    jsonEncode({
      'jsonrpc': '2.0',
      'id': id,
      'method': method,
      'params': ?params,
    });

final _init = _request(1, 'initialize', {
  'protocolVersion': '2025-06-18',
  'capabilities': <String, Object?>{},
  'clientInfo': {'name': '本地客户端', 'version': '1'},
});

void main() {
  late Workbench wb;
  late JujianMcpServer server;

  setUp(() async {
    wb = Workbench(Store.memory());
    wb.createProject({'name': '春天找房'});
    server = JujianMcpServer(workbench: wb, token: 't0ken', port: 0);
    await server.start();
  });
  tearDown(() => server.stop());

  test('把请求转发给居见并把结果写回', () async {
    final bridge = Bridge(endpoint: server.endpoint, token: 't0ken');
    addTearDown(bridge.close);
    final init = jsonDecode((await bridge.forward(_init)).single) as Map;
    expect(
      (init['result'] as Map)['serverInfo'],
      containsPair('name', 'jujian'),
    );
    expect(
      await bridge.forward(
        '{"jsonrpc":"2.0","method":"notifications/initialized"}',
      ),
      isEmpty,
    );
    final called = jsonDecode(
      (await bridge.forward(
        _request(2, 'tools/call', {
          'name': 'list_projects',
          'arguments': <String, Object?>{},
        }),
      )).single,
    ) as Map;
    expect(called['id'], 2);
    final text =
        (((called['result'] as Map)['content'] as List).single as Map)['text']
            as String;
    expect(text, contains('春天找房'));
  });

  test('整段输入逐行处理', () async {
    final bridge = Bridge(endpoint: server.endpoint, token: 't0ken');
    addTearDown(bridge.close);
    final out = StringBuffer();
    await run(
      bridge,
      Stream.value(utf8.encode('$_init\n\n${_request(2, 'tools/list')}\n')),
      out,
    );
    final lines = const LineSplitter().convert(out.toString());
    expect(lines, hasLength(2));
    expect((jsonDecode(lines[1]) as Map)['id'], 2);
  });

  test('令牌不对时给出说明', () async {
    final bridge = Bridge(endpoint: server.endpoint, token: 'wrong');
    addTearDown(bridge.close);
    final reply = jsonDecode((await bridge.forward(_init)).single) as Map;
    expect(reply['id'], 1);
    expect((reply['error'] as Map)['message'], contains('访问令牌'));
  });

  test('居见没有运行时返回“居见未运行”', () async {
    final port = server.boundPort;
    await server.stop();
    final bridge = Bridge(
      endpoint: Uri.parse('http://127.0.0.1:$port/mcp'),
      token: 't0ken',
    );
    addTearDown(bridge.close);
    final reply = jsonDecode((await bridge.forward(_init)).single) as Map;
    expect((reply['error'] as Map)['message'], contains('居见未运行'));
    expect(
      await bridge.forward(
        '{"jsonrpc":"2.0","method":"notifications/initialized"}',
      ),
      isEmpty,
    );
  });

  test('不是 JSON 的输入返回解析错误', () async {
    final bridge = Bridge(endpoint: server.endpoint, token: 't0ken');
    addTearDown(bridge.close);
    final reply = jsonDecode((await bridge.forward('not json')).single) as Map;
    expect((reply['error'] as Map)['code'], -32700);
  });
}
