import 'dart:convert';
import 'dart:typed_data';

import 'package:jujian_source_runtime/jujian_source_runtime.dart';

/// 测试用的说明信息，[extra] 是追加的行。
String header({String interval = '200', String extra = ''}) =>
    '''
// ==JujianSource==
// @id          com.example.test
// @name        测试数据源
// @version     1.0.0
// @protocol    1
// @cities      *
// @domains     example.com
// @match       https://example.com/listing/*
// @login       optional
// @interval    $interval
$extra
// ==/JujianSource==
''';

/// 按网址返回固定内容的网络层，并记下收到的请求。
class FakeHttp implements HttpTransport {
  FakeHttp([this.routes = const {}]);

  /// 网址到响应正文；值是 [int] 时作为状态码返回空正文。
  final Map<String, Object> routes;
  final calls = <HttpCall>[];
  final times = <DateTime>[];

  /// 每次请求先等这么久。
  Duration delay = Duration.zero;

  @override
  Future<HttpReply> send(
    HttpCall call, {
    required bool Function(Uri url) allow,
    CookieStore? cookies,
  }) async {
    if (!allow(call.url)) {
      throw SourceException(SourceErrorCode.unsupported, 'blocked');
    }
    calls.add(call);
    times.add(DateTime.now());
    if (delay > Duration.zero) await Future<void>.delayed(delay);
    final route = routes['${call.url}'];
    if (route == null) {
      throw SourceException(SourceErrorCode.network, '没有这个网址');
    }
    return HttpReply(
      status: route is int ? route : 200,
      headers: {'content-type': 'text/html; charset=utf-8'},
      body: route is int
          ? Uint8List(0)
          : (route is List<int>
                ? Uint8List.fromList(route)
                : Uint8List.fromList(utf8.encode('$route'))),
      url: call.url,
    );
  }

  @override
  void close() {}
}

/// 建一个会话；[body] 是说明信息之后的脚本正文。
SourceSession session(
  String body, {
  HttpTransport? http,
  SourceStorage? storage,
  BrowserHost? browser,
  List<SourceCallRecord>? records,
  Duration callTimeout = const Duration(seconds: 5),
  Duration sliceTimeout = const Duration(milliseconds: 500),
  int memoryLimit = 32 * 1024 * 1024,
  String interval = '200',
}) {
  final script = '${header(interval: interval)}\n$body';
  final meta = parseSourceMeta(script).meta!;
  return SourceSession(
    meta: meta,
    script: script,
    http: http ?? FakeHttp(),
    storage: storage ?? MemorySourceStorage(),
    browser: browser,
    onRecord: records?.add,
    callTimeout: callTimeout,
    sliceTimeout: sliceTimeout,
    memoryLimit: memoryLimit,
  );
}

/// 把三个必需的函数补齐，[more] 里写要测的函数。
String impl(String more) =>
    '''
jujian.register({
  async capabilities(city) { return { filters: { keyword: true }, sorts: ["default"] }; },
  async search(query, page) { return { items: [], hasMore: false }; },
  async detail(ref) { return { ref, title: "x" }; },
  $more
});
''';
