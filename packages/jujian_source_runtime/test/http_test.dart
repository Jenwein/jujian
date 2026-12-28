import 'dart:convert';
import 'dart:io';

import 'package:jujian_source_runtime/jujian_source_runtime.dart';
import 'package:test/test.dart';

Matcher fails(String code) =>
    throwsA(isA<SourceException>().having((e) => e.code, 'code', code));

void main() {
  late HttpServer server;
  late Uri base;
  late IoHttpTransport transport;
  final seen = <String, HttpHeaders>{};

  setUp(() async {
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    base = Uri.parse('http://localhost:${server.port}');
    transport = IoHttpTransport(
      allowPrivateHosts: true,
      userAgent: 'jujian-test',
    );
    server.listen((req) async {
      seen[req.uri.path] = req.headers;
      final res = req.response;
      switch (req.uri.path) {
        case '/echo':
          final body = await utf8.decodeStream(req);
          res.headers.contentType = ContentType.json;
          res.write(
            jsonEncode({
              'method': req.method,
              'body': body,
              'x': req.headers.value('x-test'),
              'host': req.headers.value('host'),
              'cookie': req.headers.value('cookie'),
              'ua': req.headers.value('user-agent'),
            }),
          );
        case '/login':
          res.headers.add('set-cookie', 'sid=abc; Path=/; HttpOnly');
          res.headers.add('set-cookie', 'evil=1; Domain=other.com');
          res.write('ok');
        case '/redirect':
          res.statusCode = 302;
          res.headers.set('location', '/echo');
        case '/away':
          res.statusCode = 302;
          res.headers.set('location', 'http://127.0.0.1:${server.port}/echo');
        case '/loop':
          res.statusCode = 302;
          res.headers.set('location', '/loop');
        case '/slow':
          await Future<void>.delayed(const Duration(seconds: 2));
          res.write('late');
        case '/big':
          res.bufferOutput = false;
          final chunk = List.filled(1024 * 1024, 120);
          for (var i = 0; i < 12; i++) {
            res.add(chunk);
            await res.flush();
          }
        case '/gbk':
          res.headers.set('content-type', 'text/plain; charset=iso-8859-1');
          res.add([0xe9]);
        default:
          res.statusCode = 404;
      }
      await res.close().catchError((_) {});
    });
  });

  tearDown(() async {
    transport.close();
    await server.close(force: true);
  });

  bool local(Uri url) => url.host == 'localhost';

  test('请求方法、请求头和正文发出去，脚本不能改 Host', () async {
    final reply = await transport.send(
      HttpCall(
        url: base.resolve('/echo'),
        method: 'post',
        headers: {'X-Test': '1', 'Host': 'evil.net', 'Content-Length': '999'},
        body: utf8.encode('你好'),
      ),
      allow: local,
    );
    final data = jsonDecode(decodeBody(reply)) as Map;
    expect(reply.status, 200);
    expect(data['method'], 'POST');
    expect(data['body'], '你好');
    expect(data['x'], '1');
    expect(data['host'], 'localhost:${server.port}');
    expect(data['ua'], 'jujian-test');
    expect(reply.headers['content-type'], contains('application/json'));
  });

  test('登录状态：响应里的 Cookie 记下来，之后的请求带上', () async {
    final cookies = MemoryCookieStore();
    await transport.send(
      HttpCall(url: base.resolve('/login')),
      allow: local,
      cookies: cookies,
    );
    final reply = await transport.send(
      HttpCall(url: base.resolve('/echo'), headers: {'Cookie': 'own=1'}),
      allow: local,
      cookies: cookies,
    );
    expect((jsonDecode(decodeBody(reply)) as Map)['cookie'], 'own=1; sid=abc');
    cookies.clear();
    final after = await transport.send(
      HttpCall(url: base.resolve('/echo')),
      allow: local,
      cookies: cookies,
    );
    expect((jsonDecode(decodeBody(after)) as Map)['cookie'], isNull);
  });

  test('跟随跳转；POST 遇到 302 改成 GET', () async {
    final reply = await transport.send(
      HttpCall(url: base.resolve('/redirect'), method: 'POST', body: [1]),
      allow: local,
    );
    expect(reply.url.path, '/echo');
    expect((jsonDecode(decodeBody(reply)) as Map)['method'], 'GET');
  });

  test('跳到声明之外的主机时停下', () async {
    seen.clear();
    await expectLater(
      transport.send(HttpCall(url: base.resolve('/away')), allow: local),
      fails(SourceErrorCode.unsupported),
    );
    expect(seen.keys, ['/away']);
  });

  test('跳转次数太多、超时、响应太大都报网络错误', () async {
    await expectLater(
      transport.send(HttpCall(url: base.resolve('/loop')), allow: local),
      fails(SourceErrorCode.network),
    );
    await expectLater(
      transport.send(
        HttpCall(
          url: base.resolve('/slow'),
          timeout: const Duration(milliseconds: 300),
        ),
        allow: local,
      ),
      fails(SourceErrorCode.network),
    );
    await expectLater(
      transport.send(HttpCall(url: base.resolve('/big')), allow: local),
      fails(SourceErrorCode.network),
    );
  });

  test('指向本机或内网的域名不访问', () async {
    final strict = IoHttpTransport();
    addTearDown(strict.close);
    seen.clear();
    await expectLater(
      strict.send(HttpCall(url: base.resolve('/echo')), allow: (_) => true),
      fails(SourceErrorCode.unsupported),
    );
    expect(seen, isEmpty);
  });

  test('不支持的请求方法和连不上的地址', () async {
    await expectLater(
      transport.send(
        HttpCall(url: base.resolve('/echo'), method: 'TRACE'),
        allow: local,
      ),
      fails(SourceErrorCode.unsupported),
    );
    final port = server.port;
    await server.close(force: true);
    await expectLater(
      transport.send(
        HttpCall(url: Uri.parse('http://localhost:$port/echo')),
        allow: local,
      ),
      fails(SourceErrorCode.network),
    );
  });

  test('正文按响应头里的编码解成文字', () async {
    final reply = await transport.send(
      HttpCall(url: base.resolve('/gbk')),
      allow: local,
    );
    expect(decodeBody(reply), 'é');
  });

  group('Cookie 的范围', () {
    test('按域名、路径和是否加密连接决定带不带', () {
      final store = MemoryCookieStore();
      store.save(Uri.parse('https://www.example.com/a/b'), [
        'host=1',
        'wide=2; Domain=example.com; Path=/',
        'deep=3; Path=/a/b/c',
        'safe=4; Secure; Path=/',
        'top=5; Domain=com',
        'gone=6; Max-Age=0',
      ]);
      expect(
        store.cookieHeader(Uri.parse('https://www.example.com/a/x')),
        'host=1; wide=2; safe=4',
      );
      expect(
        store.cookieHeader(Uri.parse('http://api.example.com/')),
        'wide=2',
      );
      expect(
        store.cookieHeader(Uri.parse('https://www.example.com/a/b/c/d')),
        startsWith('deep=3'),
      );
      expect(store.cookieHeader(Uri.parse('https://example.org/')), isNull);
    });
  });

  group('时间的写法', () {
    final now = DateTime(2026, 12, 22, 15, 0);
    String? local(String text) {
      final iso = parseDateText(text, now: now);
      return iso == null ? null : DateTime.parse(iso).toLocal().toString();
    }

    test('常见写法都认得', () {
      expect(local('2026-12-18 10:30'), '2026-12-18 10:30:00.000');
      expect(local('2026年12月8日'), '2026-12-08 00:00:00.000');
      expect(local('2026/1/5 9:05:07'), '2026-01-05 09:05:07.000');
      expect(local('12-18'), '2026-12-18 00:00:00.000');
      expect(local('12月30日'), '2025-12-30 00:00:00.000');
      expect(local('昨天 10:30'), '2026-12-21 10:30:00.000');
      expect(local('3天前'), '2026-12-19 15:00:00.000');
      expect(local('2 小时前'), '2026-12-22 13:00:00.000');
      expect(local('刚刚'), '2026-12-22 15:00:00.000');
      expect(parseDateText('2026-12-18T02:00:00Z'), '2026-12-18T02:00:00.000Z');
      expect(parseDateText(1766000000000), parseDateText(1766000000));
    });

    test('认不出的返回空', () {
      for (final text in ['看不懂', '2026-02-30', '13-40', '', '昨天 25:00']) {
        expect(parseDateText(text, now: now), isNull, reason: text);
      }
    });
  });
}
