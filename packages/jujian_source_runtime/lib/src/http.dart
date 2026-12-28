/// 网络请求：由宿主代脚本发出，域名检查、登录状态和大小限制都在这里完成。
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'errors.dart';

/// 一次请求最长等多久。
const maxHttpTimeout = Duration(seconds: 60);

/// 没有写 `timeout` 时一次请求等多久。
const defaultHttpTimeout = Duration(seconds: 15);

/// 响应正文的大小上限，字节。
const httpResponseLimit = 10 * 1024 * 1024;

/// 请求正文的大小上限，字节。
const httpRequestLimit = 2 * 1024 * 1024;

/// 最多跟随几次跳转。
const httpRedirectLimit = 5;

/// 脚本不能自己设置的请求头：它们由网络层决定。
const _blockedHeaders = {
  'host',
  'content-length',
  'transfer-encoding',
  'connection',
  'upgrade',
  'proxy-authorization',
};

const _redirects = {301, 302, 303, 307, 308};

const _methods = {'GET', 'POST', 'PUT', 'PATCH', 'DELETE', 'HEAD'};

/// 一次请求。
class HttpCall {
  HttpCall({
    required this.url,
    this.method = 'GET',
    this.headers = const {},
    this.body,
    this.timeout = defaultHttpTimeout,
  });

  final Uri url;
  final String method;
  final Map<String, String> headers;
  final List<int>? body;
  final Duration timeout;
}

/// 一次请求的响应。
class HttpReply {
  HttpReply({
    required this.status,
    required this.headers,
    required this.body,
    required this.url,
  });

  final int status;

  /// 响应头，名称小写；同名的多个值用逗号连起来。
  final Map<String, String> headers;
  final Uint8List body;

  /// 跟随跳转之后最终的网址。
  final Uri url;
}

/// 保存登录状态（Cookie）的地方。一个实例只属于一个数据源。
abstract interface class CookieStore {
  /// 访问 [url] 时要带上的 `Cookie` 请求头；没有时返回空。
  FutureOr<String?> cookieHeader(Uri url);

  /// 记下访问 [url] 时响应里的 `Set-Cookie`。
  FutureOr<void> save(Uri url, List<String> setCookies);

  /// 清除全部登录状态。
  FutureOr<void> clear();
}

class _StoredCookie {
  _StoredCookie(this.cookie, this.domain, this.hostOnly, this.path);

  final Cookie cookie;
  final String domain;
  final bool hostOnly;
  final String path;

  bool get expired {
    final e = cookie.expires;
    return e != null && !e.isAfter(DateTime.now());
  }

  bool matches(Uri url) {
    final host = url.host.toLowerCase();
    if (hostOnly
        ? host != domain
        : !(host == domain || host.endsWith('.$domain'))) {
      return false;
    }
    if (cookie.secure && url.scheme != 'https') return false;
    final p = url.path.isEmpty ? '/' : url.path;
    if (p == path) return true;
    if (!p.startsWith(path)) return false;
    return path.endsWith('/') || p[path.length] == '/';
  }
}

/// 放在内存里的 [CookieStore]。
class MemoryCookieStore implements CookieStore {
  final _cookies = <String, _StoredCookie>{};

  @override
  String? cookieHeader(Uri url) {
    _cookies.removeWhere((_, c) => c.expired);
    final list = [
      for (final c in _cookies.values)
        if (c.matches(url)) c,
    ]..sort((a, b) => b.path.length.compareTo(a.path.length));
    if (list.isEmpty) return null;
    return list.map((c) => '${c.cookie.name}=${c.cookie.value}').join('; ');
  }

  @override
  void save(Uri url, List<String> setCookies) {
    final host = url.host.toLowerCase();
    for (final line in setCookies) {
      final Cookie cookie;
      try {
        cookie = Cookie.fromSetCookieValue(line);
      } on Object {
        continue;
      }
      var domain = (cookie.domain ?? '').toLowerCase();
      if (domain.startsWith('.')) domain = domain.substring(1);
      final hostOnly = domain.isEmpty;
      if (hostOnly) {
        domain = host;
      } else if (!(host == domain || host.endsWith('.$domain')) ||
          !domain.contains('.')) {
        // 只接受给自己或上级域名设的 Cookie，不接受给顶级域设的。
        continue;
      }
      var path = cookie.path ?? '';
      if (!path.startsWith('/')) {
        final p = url.path;
        final cut = p.lastIndexOf('/');
        path = cut <= 0 ? '/' : p.substring(0, cut);
      }
      final key = '${cookie.name};$domain;$path';
      if (cookie.maxAge != null) {
        cookie.expires = DateTime.now().add(Duration(seconds: cookie.maxAge!));
      }
      final stored = _StoredCookie(cookie, domain, hostOnly, path);
      if (stored.expired) {
        _cookies.remove(key);
      } else {
        _cookies[key] = stored;
      }
    }
  }

  @override
  void clear() => _cookies.clear();
}

/// 发出网络请求的底层。
abstract interface class HttpTransport {
  /// 发出 [call] 并跟随跳转。每到一个网址先用 [allow] 检查，不允许的不访问。
  ///
  /// 失败时抛出 [SourceException]。
  Future<HttpReply> send(
    HttpCall call, {
    required bool Function(Uri url) allow,
    CookieStore? cookies,
  });

  /// 释放连接。
  void close();
}

SourceException _blocked(Uri url) => SourceException(
  SourceErrorCode.unsupported,
  '不能访问 ${url.host.isEmpty ? url : url.host}：不在数据源声明的域名里',
);

bool _isPrivate(InternetAddress a) {
  if (a.isLoopback || a.isLinkLocal || a.isMulticast) return true;
  final b = a.rawAddress;
  if (a.type == InternetAddressType.IPv4) {
    return b[0] == 10 ||
        b[0] == 0 ||
        (b[0] == 172 && b[1] >= 16 && b[1] <= 31) ||
        (b[0] == 192 && b[1] == 168) ||
        (b[0] == 100 && b[1] >= 64 && b[1] <= 127) ||
        (b[0] == 169 && b[1] == 254);
  }
  // fc00::/7 是本地地址；::ffff:a.b.c.d 按里面的 IPv4 地址判断。
  if ((b[0] & 0xfe) == 0xfc) return true;
  final mapped =
      b.sublist(0, 10).every((x) => x == 0) && b[10] == 0xff && b[11] == 0xff;
  if (mapped) {
    return _isPrivate(
      InternetAddress.fromRawAddress(Uint8List.fromList(b.sublist(12))),
    );
  }
  return b.every((x) => x == 0);
}

/// 用 `dart:io` 实现的 [HttpTransport]。
class IoHttpTransport implements HttpTransport {
  /// [allowPrivateHosts] 为假时，解析到本机或内网地址的域名不访问。
  /// [userAgent] 是脚本没有自己设置时用的 `User-Agent`。
  IoHttpTransport({this.allowPrivateHosts = false, this.userAgent})
    : _client = HttpClient() {
    _client.autoUncompress = true;
    _client.idleTimeout = const Duration(seconds: 15);
  }

  final bool allowPrivateHosts;
  final String? userAgent;
  final HttpClient _client;

  Future<void> _checkAddress(Uri url) async {
    if (allowPrivateHosts) return;
    final List<InternetAddress> addresses;
    try {
      addresses = await InternetAddress.lookup(url.host);
    } on SocketException catch (e) {
      throw SourceException(
        SourceErrorCode.network,
        '找不到 ${url.host}：${e.message}',
      );
    }
    if (addresses.isEmpty || addresses.any(_isPrivate)) {
      throw SourceException(
        SourceErrorCode.unsupported,
        '不能访问 ${url.host}：它指向本机或内网地址',
      );
    }
  }

  @override
  Future<HttpReply> send(
    HttpCall call, {
    required bool Function(Uri url) allow,
    CookieStore? cookies,
  }) async {
    final method = call.method.toUpperCase();
    if (!_methods.contains(method)) {
      throw SourceException(SourceErrorCode.unsupported, '不支持的请求方法 $method');
    }
    if ((call.body?.length ?? 0) > httpRequestLimit) {
      throw SourceException(SourceErrorCode.unsupported, '请求正文超过 2 MB');
    }
    final timeout = call.timeout > maxHttpTimeout
        ? maxHttpTimeout
        : call.timeout;
    final deadline = DateTime.now().add(timeout);
    Duration left() {
      final d = deadline.difference(DateTime.now());
      if (d <= Duration.zero) {
        throw SourceException(SourceErrorCode.network, '请求超时');
      }
      return d;
    }

    var url = call.url;
    var currentMethod = method;
    var body = call.body;
    for (var hop = 0; ; hop++) {
      if (!allow(url)) throw _blocked(url);
      await _checkAddress(url).timeout(
        left(),
        onTimeout: () => throw SourceException(SourceErrorCode.network, '请求超时'),
      );
      final HttpClientResponse response;
      final BytesBuilder bytes;
      HttpClientRequest? request;
      try {
        request = await _client.openUrl(currentMethod, url).timeout(left());
        request.followRedirects = false;
        request.persistentConnection = true;
        if (userAgent != null) {
          request.headers.set(HttpHeaders.userAgentHeader, userAgent!);
        }
        call.headers.forEach((name, value) {
          final lower = name.toLowerCase();
          if (_blockedHeaders.contains(lower)) return;
          // 跳到别的主机之后不带脚本自己写的 Cookie 和 Authorization。
          if (hop > 0 &&
              url.host != call.url.host &&
              (lower == 'cookie' || lower == 'authorization')) {
            return;
          }
          request!.headers.set(name, value, preserveHeaderCase: true);
        });
        final cookie = await cookies?.cookieHeader(url);
        if (cookie != null) {
          final own = request.headers.value(HttpHeaders.cookieHeader);
          request.headers.set(
            HttpHeaders.cookieHeader,
            own == null || own.isEmpty ? cookie : '$own; $cookie',
          );
        }
        if (body != null && body.isNotEmpty) {
          request.contentLength = body.length;
          request.add(body);
        }
        response = await request.close().timeout(left());
        bytes = BytesBuilder(copy: false);
        final done = Completer<void>();
        late final StreamSubscription<List<int>> sub;
        sub = response.listen(
          (chunk) {
            bytes.add(chunk);
            if (bytes.length > httpResponseLimit) {
              unawaited(sub.cancel());
              if (!done.isCompleted) {
                done.completeError(
                  SourceException(SourceErrorCode.network, '响应内容超过 10 MB'),
                );
              }
            }
          },
          onError: (Object e) {
            if (!done.isCompleted) done.completeError(e);
          },
          onDone: () {
            if (!done.isCompleted) done.complete();
          },
          cancelOnError: true,
        );
        try {
          await done.future.timeout(left());
        } on TimeoutException {
          unawaited(sub.cancel());
          rethrow;
        }
      } on SourceException {
        request?.abort();
        rethrow;
      } on TimeoutException {
        request?.abort();
        throw SourceException(SourceErrorCode.network, '请求超时');
      } on HandshakeException catch (e) {
        throw SourceException(SourceErrorCode.network, '安全连接失败：${e.message}');
      } on IOException catch (e) {
        throw SourceException(SourceErrorCode.network, '网络错误：$e');
      }

      final setCookies = response.headers[HttpHeaders.setCookieHeader];
      if (cookies != null && setCookies != null) {
        await cookies.save(url, setCookies);
      }
      final location = response.headers.value(HttpHeaders.locationHeader);
      if (_redirects.contains(response.statusCode) && location != null) {
        if (hop >= httpRedirectLimit) {
          throw SourceException(SourceErrorCode.network, '跳转次数太多');
        }
        url = url.resolve(location);
        final status = response.statusCode;
        if (status == 303 ||
            ((status == 301 || status == 302) && currentMethod == 'POST')) {
          currentMethod = 'GET';
          body = null;
        }
        continue;
      }
      final headers = <String, String>{};
      response.headers.forEach((name, values) {
        if (name != HttpHeaders.setCookieHeader) {
          headers[name] = values.join(', ');
        }
      });
      return HttpReply(
        status: response.statusCode,
        headers: headers,
        body: bytes.takeBytes(),
        url: url,
      );
    }
  }

  @override
  void close() => _client.close(force: true);
}

/// 按响应头里的编码把正文解成文字，没有写编码时按 UTF-8。
String decodeBody(HttpReply reply) {
  final type = reply.headers[HttpHeaders.contentTypeHeader];
  String? charset;
  if (type != null) {
    try {
      charset = ContentType.parse(type).charset?.toLowerCase();
    } on Object {
      charset = null;
    }
  }
  if (charset == 'iso-8859-1' || charset == 'latin1') {
    return latin1.decode(reply.body);
  }
  return utf8.decode(reply.body, allowMalformed: true);
}

/// 让请求之间至少隔开一段时间。
class RequestPacer {
  RequestPacer(this.interval);

  final Duration interval;
  DateTime? _next;

  /// 等到可以发下一次请求为止。
  Future<void> wait() async {
    final now = DateTime.now();
    final at = _next == null || _next!.isBefore(now) ? now : _next!;
    _next = at.add(interval);
    final delay = at.difference(now);
    if (delay > Duration.zero) await Future<void>.delayed(delay);
  }
}
