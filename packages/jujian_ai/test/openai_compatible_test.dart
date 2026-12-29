import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:jujian_ai/jujian_ai.dart';
import 'package:test/test.dart';

http.Response _reply(String content) => http.Response.bytes(
  utf8.encode(
    jsonEncode({
      'choices': [
        {
          'message': {'role': 'assistant', 'content': content},
        },
      ],
    }),
  ),
  200,
);

http.Response _error(int status, String message) => http.Response.bytes(
  utf8.encode(
    jsonEncode({
      'error': {'message': message},
    }),
  ),
  status,
);

void main() {
  final requests = <http.Request>[];
  setUp(requests.clear);

  OpenAiCompatibleProvider provider(
    http.Response Function(Map<String, Object?> body) answer, {
    String baseUrl = 'https://api.example.com/v1',
  }) => OpenAiCompatibleProvider(
    baseUrl: baseUrl,
    model: 'test-model',
    apiKey: 'sk-test',
    client: MockClient((request) async {
      requests.add(request);
      return answer(
        (jsonDecode(utf8.decode(request.bodyBytes)) as Map)
            .cast<String, Object?>(),
      );
    }),
  );

  Future<AiErrorKind> kindOf(Future<Object?> Function() call) async {
    try {
      await call();
    } on AiException catch (e) {
      return e.kind;
    }
    fail('应当报错');
  }

  test('请求地址：域名、到 /v1、写全的都可以', () {
    Uri of(String s) => OpenAiCompatibleProvider.endpointOf(s);
    expect(
      '${of('https://api.deepseek.com')}',
      'https://api.deepseek.com/chat/completions',
    );
    expect(
      '${of('https://api.openai.com/v1/')}',
      'https://api.openai.com/v1/chat/completions',
    );
    expect(
      '${of(' https://x.test/v1/chat/completions ')}',
      'https://x.test/v1/chat/completions',
    );
    expect(() => of('不是地址'), throwsA(isA<AiException>()));
    expect(() => of('ftp://x.test'), throwsA(isA<AiException>()));
  });

  test('发出模型、消息和密钥，取回回复', () async {
    final p = provider((_) => _reply('你好'));
    final text = await p.complete(
      const AiRequest(system: '系统', user: '用户', json: true),
    );
    expect(text, '你好');
    final request = requests.single;
    expect('${request.url}', 'https://api.example.com/v1/chat/completions');
    expect(request.headers['authorization'], 'Bearer sk-test');
    final body = jsonDecode(utf8.decode(request.bodyBytes)) as Map;
    expect(body['model'], 'test-model');
    expect(body['messages'], [
      {'role': 'system', 'content': '系统'},
      {'role': 'user', 'content': '用户'},
    ]);
    expect(body['response_format'], {'type': 'json_object'});
  });

  test('不要求 JSON 时不带格式参数', () async {
    final p = provider((_) => _reply('好'));
    await p.complete(const AiRequest(system: 's', user: 'u'));
    final body = jsonDecode(utf8.decode(requests.single.bodyBytes)) as Map;
    expect(body.containsKey('response_format'), isFalse);
  });

  test('图片作为 data 网址随消息发出', () async {
    final p = provider((_) => _reply('好'));
    await p.complete(
      AiRequest(
        system: 's',
        user: 'u',
        images: [
          AiImage(Uint8List.fromList([1, 2, 3]), 'image/png'),
        ],
      ),
    );
    final body = jsonDecode(utf8.decode(requests.single.bodyBytes)) as Map;
    final content = ((body['messages'] as List)[1] as Map)['content'] as List;
    expect(content[0], {'type': 'text', 'text': 'u'});
    expect(content[1], {
      'type': 'image_url',
      'image_url': {'url': 'data:image/png;base64,AQID'},
    });
  });

  test('服务不认格式参数时去掉它重发，之后不再带', () async {
    final p = provider(
      (body) => body.containsKey('response_format')
          ? _error(400, 'Unknown parameter: response_format')
          : _reply('{}'),
    );
    expect(
      await p.complete(const AiRequest(system: 's', user: 'u', json: true)),
      '{}',
    );
    expect(requests, hasLength(2));
    await p.complete(const AiRequest(system: 's', user: 'u', json: true));
    expect(requests, hasLength(3));
  });

  test('各种错误', () async {
    const request = AiRequest(system: 's', user: 'u');
    expect(
      await kindOf(
        () => provider((_) => _error(401, 'bad key')).complete(request),
      ),
      AiErrorKind.invalidKey,
    );
    expect(
      await kindOf(
        () => provider((_) => _error(402, 'no balance')).complete(request),
      ),
      AiErrorKind.quota,
    );
    expect(
      await kindOf(
        () => provider((_) => _error(429, 'slow down')).complete(request),
      ),
      AiErrorKind.quota,
    );
    expect(
      await kindOf(
        () => provider((_) => _error(500, 'oops')).complete(request),
      ),
      AiErrorKind.service,
    );
    expect(
      await kindOf(
        () => provider((_) => http.Response('{}', 200)).complete(request),
      ),
      AiErrorKind.badResponse,
    );
  });

  test('带图片被拒绝时说明模型不能看图', () async {
    final p = provider((_) => _error(400, 'unknown variant `image_url`'));
    expect(
      await kindOf(
        () => p.complete(
          AiRequest(
            system: 's',
            user: 'u',
            images: [AiImage(Uint8List(1), 'image/png')],
          ),
        ),
      ),
      AiErrorKind.noVision,
    );
  });

  test('连不上', () async {
    final p = OpenAiCompatibleProvider(
      baseUrl: 'https://x.test',
      model: 'm',
      apiKey: 'k',
      client: MockClient((_) async => throw http.ClientException('断了')),
    );
    expect(
      await kindOf(() => p.complete(const AiRequest(system: 's', user: 'u'))),
      AiErrorKind.network,
    );
  });

  test('错误说明里不带密钥', () async {
    final p = provider((_) => _error(401, 'Authentication Fails'));
    try {
      await p.complete(const AiRequest(system: 's', user: 'u'));
    } on AiException catch (e) {
      expect(e.message, isNot(contains('sk-test')));
      expect(e.detail, 'HTTP 401 Authentication Fails');
    }
  });
}
