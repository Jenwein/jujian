/// 数据源会话：加载一个数据源脚本，给它提供各项能力，并执行协议里的函数。
library;

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'browser_host.dart';
import 'errors.dart';
import 'html_host.dart';
import 'http.dart';
import 'prelude.dart';
import 'quickjs_engine.dart';
import 'script_engine.dart';
import 'source_draft.dart';
import 'source_meta.dart';
import 'storage.dart';
import 'util_host.dart';

/// 一次调用最多写多少行日志。
const callLogLimit = 500;

/// 一次 `jujian.sleep` 最长等多久，毫秒。
const sleepLimitMs = 30000;

/// 脚本返回内容的大小上限，字符数。
const callResultLimit = 20 * 1024 * 1024;

/// 调试面板里的一次网络请求。
class SourceRequestLog {
  SourceRequestLog({
    required this.via,
    required this.method,
    required this.url,
    this.status,
    this.bytes,
    required this.duration,
    this.error,
  });

  /// 经过哪项能力发出：`http` 或 `browser`。
  final String via;
  final String method;
  final String url;
  final int? status;
  final int? bytes;
  final Duration duration;
  final String? error;
}

/// 调试面板里的一次调用。
class SourceCallRecord {
  SourceCallRecord({
    required this.sourceId,
    required this.function,
    required this.args,
    required this.startedAt,
  });

  final String sourceId;

  /// 调用的函数名。
  final String function;

  /// 调用的参数。
  final List<Object?> args;
  final DateTime startedAt;

  /// 耗时，含等待用户登录或验证的时间。
  Duration duration = Duration.zero;

  /// `jujian.log` 写的内容。
  final logs = <String>[];
  final requests = <SourceRequestLog>[];

  /// 校验时被丢弃的字段和原因。
  final dropped = <String>[];

  /// 调用失败时的错误。
  SourceException? error;
}

/// 登录状态。
class SourceLoginState {
  SourceLoginState({required this.loggedIn, this.account});

  final bool loggedIn;

  /// 显示用的账号名。
  final String? account;
}

/// 引擎一级的失败：脚本被中断、内存超限等。出现之后脚本环境不再使用。
class _EngineFailure extends SourceException {
  _EngineFailure(String message, {super.stack})
    : super(SourceErrorCode.scriptError, message);
}

class _Loaded {
  _Loaded(this.context, this.functions);

  final ScriptContext context;
  final Set<String> functions;
  var inflight = 0;
  var retired = false;
  var disposed = false;

  void retire() {
    retired = true;
    context.interrupt();
    _disposeWhenIdle();
  }

  void _disposeWhenIdle() {
    if (!retired || disposed || inflight > 0) return;
    disposed = true;
    // 等当前的宿主回调返回之后再释放。
    Timer.run(context.dispose);
  }
}

class _Call {
  _Call(this.record);

  final SourceCallRecord record;
  final html = HtmlScope();

  /// 计入超时的时间：等待用户操作时停表。
  final active = Stopwatch();
  var cancelled = false;
}

/// 一个已导入的数据源。同一个会话的调用串行执行。
class SourceSession {
  SourceSession({
    required this.meta,
    required this._script,
    required this._http,
    required this._storage,
    this._cookies,
    this._browser,
    this._engine = const QuickJsEngine(),
    this.onRecord,
    this.callTimeout = const Duration(seconds: 60),
    this.memoryLimit = 64 * 1024 * 1024,
    this.sliceTimeout = const Duration(seconds: 5),
  }) : _pacer = RequestPacer(Duration(milliseconds: meta.intervalMs));

  final SourceMeta meta;

  /// 每次调用结束时收到它的记录，供调试面板显示。
  final void Function(SourceCallRecord record)? onRecord;

  /// 一次调用的时间上限，等待用户登录或验证的时间不计入。
  final Duration callTimeout;

  /// 脚本环境的内存上限，字节。
  final int memoryLimit;

  /// 脚本一次连续执行最多占用处理器的时间。
  final Duration sliceTimeout;

  final String _script;
  final HttpTransport _http;
  final SourceStorage _storage;
  final CookieStore? _cookies;
  final BrowserHost? _browser;
  final ScriptEngine _engine;
  final RequestPacer _pacer;

  _Loaded? _loaded;
  _Call? _call;
  Map<String, Object?>? _stored;
  Future<void> _tail = Future.value();
  var _closed = false;

  // ---- 对外的调用 ----

  /// 脚本实现了协议里的哪些函数。
  Future<Set<String>> functions() => _enqueue(() async => _ensure().functions);

  /// 数据源在 [cityCode] 这个城市支持的搜索条件。
  Future<SourceCapabilities> capabilities(String cityCode) =>
      _run('capabilities', [cityCode], (value, record) {
        final result = convertCapabilities(value);
        record.dropped.addAll(result.dropped);
        return result;
      });

  /// 按 [query] 搜索，取第 [page] 页（从 1 开始）。
  Future<SourceSearchPage> search(Map<String, Object?> query, int page) =>
      _run('search', [query, page], (value, record) {
        final result = convertSearchPage(value, meta);
        record.dropped.addAll(result.dropped);
        for (final item in result.items) {
          for (final d in item.dropped) {
            record.dropped.add('${item.ref.key}：$d');
          }
        }
        return result;
      });

  /// 读取 [ref] 这条房源的完整信息。
  Future<SourceDraft> detail(SourceRef ref) =>
      _run('detail', [ref.toJson()], (value, record) {
        final result = convertSourceDraft(_withRef(value, ref.toJson()), meta);
        record.dropped.addAll(result.dropped);
        return result;
      });

  /// 把 [url] 这条链接解析成房源；脚本认不出时返回空。
  Future<SourceDraft?> resolveUrl(String url) =>
      _run('resolveUrl', [url], (value, record) {
        if (value == null) return null;
        final result = convertSourceDraft(_withRef(value, {'url': url}), meta);
        record.dropped.addAll(result.dropped);
        return result;
      });

  /// 检查 [ref] 是否还在出租：`available`、`gone` 或 `unknown`。
  Future<String> checkAvailability(SourceRef ref) async {
    try {
      return await _run('checkAvailability', [ref.toJson()], (value, _) {
        final state = value is Map ? value['state'] : null;
        if (state == 'available' || state == 'gone' || state == 'unknown') {
          return state as String;
        }
        throw SourceException(
          SourceErrorCode.badResult,
          'checkAvailability 应返回 { state: "available" | "gone" | "unknown" }',
        );
      });
    } on SourceException catch (e) {
      if (e.code == SourceErrorCode.notFound) return 'gone';
      rethrow;
    }
  }

  /// 当前是否已登录。
  Future<SourceLoginState> checkLogin() => _run('checkLogin', [], (value, _) {
    if (value is! Map || value['loggedIn'] is! bool) {
      throw SourceException(
        SourceErrorCode.badResult,
        'checkLogin 应返回 { loggedIn, account }',
      );
    }
    final account = value['account'];
    return SourceLoginState(
      loggedIn: value['loggedIn'] as bool,
      account: account is String && account.trim().isNotEmpty
          ? (account.trim().length > 100
                ? account.trim().substring(0, 100)
                : account.trim())
          : null,
    );
  });

  /// 让用户登录：执行脚本的 `login`，它用 `jujian.browser.login` 打开登录窗口。
  /// 登录成功返回真，用户放弃返回假。
  Future<bool> login() => _run('login', [], (value, _) => value != false);

  /// 把内置浏览器里属于本数据源域名的 Cookie 交给 `jujian.http`，
  /// 两边共用一份登录状态。
  Future<void> syncBrowserCookies() async {
    final browser = _browser, store = _cookies;
    if (browser == null || store == null) return;
    for (final c in await browser.cookies(meta.id)) {
      if (!meta.allowsUrl(c.url)) continue;
      await store.save(c.url, [c.toSetCookie()]);
    }
  }

  /// 清除本数据源的存储。
  Future<void> clearStorage() => _enqueue(() async {
    _stored = {};
    _storage.clear(meta.id);
  });

  /// 结束会话，释放脚本环境。
  void close() {
    _closed = true;
    _call?.cancelled = true;
    _loaded?.retire();
    _loaded = null;
  }

  // ---- 调用的执行 ----

  static Object? _withRef(Object? value, Map<String, Object?> ref) {
    if (value is! Map) return value;
    final own = value['ref'];
    return {
      ...value,
      'ref': {...ref, if (own is Map) ...own},
    };
  }

  Future<T> _enqueue<T>(Future<T> Function() body) {
    final done = Completer<T>();
    _tail = _tail.then((_) async {
      try {
        if (_closed) {
          throw SourceException(SourceErrorCode.unsupported, '数据源已经停用');
        }
        done.complete(await body());
      } on Object catch (e, s) {
        done.completeError(e, s);
      }
    });
    return done.future;
  }

  Future<T> _run<T>(
    String name,
    List<Object?> args,
    T Function(Object? value, SourceCallRecord record) convert,
  ) => _enqueue(() async {
    final record = SourceCallRecord(
      sourceId: meta.id,
      function: name,
      args: args,
      startedAt: DateTime.now(),
    );
    final total = Stopwatch()..start();
    try {
      final value = await _invoke(name, args, record);
      return convert(value, record);
    } on SourceException catch (e) {
      record.error = e;
      rethrow;
    } finally {
      record.duration = total.elapsed;
      onRecord?.call(record);
    }
  });

  SourceException _scriptFailure(ScriptException e) =>
      _EngineFailure(switch (e.kind) {
        ScriptErrorKind.syntax => '脚本的语法不对：$e',
        ScriptErrorKind.interrupted => '脚本连续运行太久，已中断',
        ScriptErrorKind.outOfMemory => '脚本使用的内存超过上限',
        ScriptErrorKind.stackOverflow => '脚本的调用层数太深',
        ScriptErrorKind.runtime => '脚本出错：$e',
      }, stack: e.stack);

  _Loaded _ensure() {
    final current = _loaded;
    if (current != null) return current;
    final context = _engine.createContext(
      memoryLimit: memoryLimit,
      sliceTimeout: sliceTimeout,
    );
    late final _Loaded loaded;
    try {
      context.register('__jj_sync', (a) => _hostSync(a));
      context.register('__jj_async', (a) => _hostAsync(loaded, a));
      context.evaluate(buildPrelude(meta.toJson()), sourceUrl: 'jujian.js');
      context.evaluate(_script, sourceUrl: '${meta.id}.js');
      final names = jsonDecode(context.evaluate('__jj_functions()') as String);
      if (names is! List) {
        throw SourceException(
          SourceErrorCode.scriptError,
          '脚本没有调用 jujian.register',
        );
      }
      loaded = _Loaded(context, names.cast<String>().toSet());
    } on ScriptException catch (e) {
      context.dispose();
      throw _scriptFailure(e);
    } on SourceException {
      context.dispose();
      rethrow;
    }
    for (final required in const ['capabilities', 'search', 'detail']) {
      if (!loaded.functions.contains(required)) {
        context.dispose();
        throw SourceException(
          SourceErrorCode.scriptError,
          '脚本没有实现必需的函数 $required',
        );
      }
    }
    return _loaded = loaded;
  }

  Future<Object?> _invoke(
    String name,
    List<Object?> args,
    SourceCallRecord record,
  ) async {
    final loaded = _ensure();
    final call = _Call(record);
    _call = call;
    call.active.start();
    final done = Completer<Object?>();
    final watch = Timer.periodic(const Duration(milliseconds: 100), (_) {
      if (call.active.elapsed >= callTimeout && !done.isCompleted) {
        done.completeError(
          SourceException(
            SourceErrorCode.timeout,
            '$name 超过 ${callTimeout.inSeconds} 秒没有完成',
          ),
        );
      }
    });
    try {
      final Object? pending;
      try {
        pending = loaded.context.evaluate(
          '__jj_invoke(${jsonEncode(name)}, ${jsonEncode(jsonEncode(args))})',
          sourceUrl: 'jujian.js',
        );
      } on ScriptException catch (e) {
        throw _scriptFailure(e);
      }
      unawaited(
        Future<Object?>.value(pending).then(
          (v) {
            if (!done.isCompleted) done.complete(v);
          },
          onError: (Object e, StackTrace s) {
            if (done.isCompleted) return;
            done.completeError(e is ScriptException ? _scriptFailure(e) : e, s);
          },
        ),
      );
      final text = await done.future;
      if (text is! String || text.length > callResultLimit) {
        throw SourceException(SourceErrorCode.badResult, '$name 返回的内容太大');
      }
      final reply = jsonDecode(text) as Map<String, Object?>;
      if (reply['ok'] == true) return reply['value'];
      final code = reply['code'];
      final message = '${reply['message'] ?? ''}';
      final stack = reply['stack'] as String?;
      if (code == SourceErrorCode.scriptError &&
          message == 'InternalError: out of memory') {
        throw _EngineFailure('脚本使用的内存超过上限', stack: stack);
      }
      if (code is String &&
          (SourceErrorCode.fromScript.contains(code) ||
              code == SourceErrorCode.timeout ||
              code == SourceErrorCode.scriptError)) {
        throw SourceException(
          code,
          code == SourceErrorCode.scriptError ? '脚本出错：$message' : message,
          stack: stack,
        );
      }
      throw SourceException(
        SourceErrorCode.scriptError,
        '脚本报告了不认识的错误代码 $code：$message',
        stack: stack,
      );
    } on SourceException catch (e) {
      // 超时或脚本环境坏掉之后，这个环境不再使用，下次调用重新加载脚本。
      if (e.code == SourceErrorCode.timeout || e is _EngineFailure) {
        call.cancelled = true;
        loaded.retire();
        if (identical(_loaded, loaded)) _loaded = null;
      }
      rethrow;
    } finally {
      watch.cancel();
      call.active.stop();
      call.cancelled = true;
      call.html.clear();
      if (identical(_call, call)) _call = null;
    }
  }

  // ---- 提供给脚本的能力 ----

  static Map<String, Object?> _error(String code, String message) => {
    'e': [code, message],
  };

  _Call _current() {
    final call = _call;
    if (call == null || call.cancelled) {
      throw SourceException(SourceErrorCode.timeout, '这次调用已经结束');
    }
    return call;
  }

  Map<String, Object?> _hostSync(List<Object?> a) {
    try {
      final name = a[0] as String;
      final args = (a[1] as List).cast<Object?>();
      return {'v': _sync(name, args)};
    } on SourceException catch (e) {
      return _error(e.code, e.message);
    } on Object catch (e) {
      return _error(SourceErrorCode.scriptError, '调用居见的能力时参数不对：$e');
    }
  }

  Object? _sync(String name, List<Object?> args) {
    switch (name) {
      case 'log':
        final record = _current().record;
        if (record.logs.length < callLogLimit) {
          final text = args[0] as String;
          record.logs.add(
            text.length > 2000 ? '${text.substring(0, 2000)}…' : text,
          );
        }
        return null;
      case 'htmlParse':
        return _current().html.parse(args[0] as String);
      case 'htmlQuery':
        return _current().html.query(
          args[0],
          args[1] as String,
          all: args[2] == true,
        );
      case 'htmlRead':
        final html = _current().html;
        return switch (args[1]) {
          'text' => html.text(args[0]),
          'html' => html.innerHtml(args[0]),
          _ => html.attr(args[0], args[2] as String),
        };
      case 'storageGet':
        return _data()[args[0] as String];
      case 'storageSet':
        final key = args[0] as String;
        if (key.isEmpty || key.length > 200) {
          throw SourceException(
            SourceErrorCode.unsupported,
            '存储的键要在 1 到 200 个字之间',
          );
        }
        final next = {..._data(), key: args[1] as String};
        if (utf8.encode(jsonEncode(next)).length > sourceStorageLimit) {
          throw SourceException(SourceErrorCode.unsupported, '数据源的存储超过 1 MB');
        }
        _stored = next;
        _storage.save(meta.id, next);
        return null;
      case 'storageRemove':
        final next = {..._data()}..remove(args[0] as String);
        _stored = next;
        _storage.save(meta.id, next);
        return null;
      default:
        return runUtil(name, args);
    }
  }

  /// 存储里的内容：键到“值的 JSON 写法”。
  Map<String, Object?> _data() {
    return _stored ??= {
      for (final e in _storage.load(meta.id).entries)
        if (e.value is String) e.key: e.value,
    };
  }

  /// 作废的脚本环境不再得到任何回应：它等的结果永远不来，环境随后被释放。
  static Future<Map<String, Object?>> _never() =>
      Completer<Map<String, Object?>>().future;

  Future<Map<String, Object?>> _hostAsync(
    _Loaded loaded,
    List<Object?> a,
  ) async {
    if (loaded.retired) return _never();
    final call = _call;
    if (call == null || call.cancelled) return _never();
    loaded.inflight++;
    Map<String, Object?> reply;
    try {
      final name = a[0] as String;
      final args = (a[1] as List).cast<Object?>();
      reply = {'v': await _async(name, args, call)};
    } on SourceException catch (e) {
      reply = _error(e.code, e.message);
    } on Object catch (e) {
      reply = _error(SourceErrorCode.scriptError, '调用居见的能力时参数不对：$e');
    }
    loaded.inflight--;
    if (loaded.retired || call.cancelled) {
      loaded._disposeWhenIdle();
      return _never();
    }
    return reply;
  }

  Uri _url(Object? value) {
    final uri = value is String ? Uri.tryParse(value.trim()) : null;
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
      throw SourceException(SourceErrorCode.unsupported, '“$value”不是完整的网址');
    }
    if (!meta.allowsUrl(uri)) {
      throw SourceException(
        SourceErrorCode.unsupported,
        '不能访问 ${uri.host}：不在数据源声明的域名里',
      );
    }
    return uri;
  }

  static Duration _timeout(Object? value, Duration fallback) {
    if (value is! num || value <= 0) return fallback;
    final d = Duration(milliseconds: value.round());
    return d > maxHttpTimeout ? maxHttpTimeout : d;
  }

  Future<Object?> _async(String name, List<Object?> args, _Call call) async {
    final o = args.isEmpty ? null : args[0];
    switch (name) {
      case 'sleep':
        final ms = (o as num).round().clamp(0, sleepLimitMs);
        await Future<void>.delayed(Duration(milliseconds: ms));
        return null;
      case 'http':
        return _httpRequest((o as Map).cast<String, Object?>(), call);
    }
    final browser = _browser;
    if (browser == null) {
      throw SourceException(
        SourceErrorCode.unsupported,
        '这里没有内置浏览器，用到 jujian.browser 的数据源要在居见应用里运行',
      );
    }
    final m = (o as Map).cast<String, Object?>();
    switch (name) {
      case 'browserLogin':
        final when = m['successWhen'];
        call.active.stop();
        try {
          final ok = await browser.login(
            meta.id,
            BrowserLoginRequest(
              url: _url(m['url']),
              successUrlPattern: when is Map
                  ? when['urlMatches'] as String?
                  : null,
            ),
            allow: meta.allowsUrl,
          );
          await syncBrowserCookies();
          return ok;
        } finally {
          call.active.start();
        }
      case 'browserFetchPage':
        final url = _url(m['url']);
        final html = await _logged<String>(
          call,
          'browser',
          'GET',
          url,
          () => browser.fetchPage(
            meta.id,
            BrowserPageRequest(
              url: url,
              waitFor: m['waitFor'] as String?,
              evaluate: m['evaluate'] as String?,
              timeout: _timeout(m['timeout'], const Duration(seconds: 30)),
            ),
            allow: meta.allowsUrl,
          ),
          size: (r) => r.length,
        );
        await syncBrowserCookies();
        return html;
      case 'browserPageRequest':
        final url = _url(m['url']);
        final method = '${m['method'] ?? 'GET'}'.toUpperCase();
        final headers = m['headers'];
        final r = await _logged(
          call,
          'browser',
          method,
          url,
          () => browser.pageRequest(
            meta.id,
            BrowserFetchRequest(
              pageUrl: _url(m['pageUrl']),
              url: url,
              method: method,
              headers: headers is Map
                  ? headers.cast<String, String>()
                  : const {},
              body: m['body'] as String?,
              timeout: _timeout(m['timeout'], const Duration(seconds: 30)),
            ),
            allow: meta.allowsUrl,
          ),
          size: (r) => r.body.length,
          status: (r) => r.status,
        );
        await syncBrowserCookies();
        return {'status': r.status, 'data': r.body};
    }
    throw SourceException(SourceErrorCode.unsupported, '没有这项能力：$name');
  }

  Future<T> _logged<T>(
    _Call call,
    String via,
    String method,
    Uri url,
    Future<T> Function() body, {
    int Function(T)? size,
    int Function(T)? status,
  }) async {
    await _pacer.wait();
    final watch = Stopwatch()..start();
    try {
      final result = await body();
      call.record.requests.add(
        SourceRequestLog(
          via: via,
          method: method,
          url: '$url',
          status: status?.call(result),
          bytes: size?.call(result),
          duration: watch.elapsed,
        ),
      );
      return result;
    } on SourceException catch (e) {
      call.record.requests.add(
        SourceRequestLog(
          via: via,
          method: method,
          url: '$url',
          duration: watch.elapsed,
          error: e.toString(),
        ),
      );
      rethrow;
    }
  }

  Future<Map<String, Object?>> _httpRequest(
    Map<String, Object?> o,
    _Call call,
  ) async {
    final url = _url(o['url']);
    final method = '${o['method'] ?? 'GET'}'.toUpperCase();
    final body = o['body'];
    final headers = o['headers'];
    final reply = await _logged(
      call,
      'http',
      method,
      url,
      () => _http.send(
        HttpCall(
          url: url,
          method: method,
          headers: headers is Map ? headers.cast<String, String>() : const {},
          body: switch (body) {
            null => null,
            String() => utf8.encode(body),
            Uint8List() => body,
            ByteBuffer() => body.asUint8List(),
            _ => throw SourceException(
              SourceErrorCode.unsupported,
              '请求正文要传字符串或字节数组',
            ),
          },
          timeout: _timeout(o['timeout'], defaultHttpTimeout),
        ),
        allow: meta.allowsUrl,
        cookies: _cookies,
      ),
      size: (r) => r.body.length,
      status: (r) => r.status,
    );
    return {
      'status': reply.status,
      'headers': reply.headers,
      'url': '${reply.url}',
      if (o['bytes'] == true)
        'bytes': reply.body
      else
        'text': decodeBody(reply),
    };
  }
}
