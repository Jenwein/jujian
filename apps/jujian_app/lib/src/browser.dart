import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:desktop_webview_window/desktop_webview_window.dart';
import 'package:flutter/services.dart';
import 'package:jujian_source_runtime/jujian_source_runtime.dart';
import 'package:path/path.dart' as p;

import 'strings/sources.dart';

/// 后台页面闲置多久之后关掉。
const _idleLimit = Duration(minutes: 2);

/// 多久看一次页面里的状态。
const _pollInterval = Duration(milliseconds: 250);

/// 页面向居见回话用的消息名。
const _channel = 'jujian';

class _Page {
  _Page(this.view);

  final Webview view;
  Timer? idle;
  bool closed = false;
  var _nextReply = 0;
  final _replies = <int, Completer<Object?>>{};

  int expect(Completer<Object?> completer) {
    final id = ++_nextReply;
    _replies[id] = completer;
    return id;
  }

  void forget(int id) => _replies.remove(id);

  void reply(Object? data) {
    if (data is! Map) return;
    final id = data['id'];
    final waiting = _replies.remove(id);
    if (waiting != null && !waiting.isCompleted) waiting.complete(data);
  }
}

/// 用独立的浏览器窗口实现内置浏览器。登录窗口和人机验证的窗口显示给用户，
/// 后台页面的窗口不显示。Windows 上每个数据源有自己的浏览器数据目录。
class WebviewBrowserHost implements BrowserHost {
  WebviewBrowserHost(this.root);

  /// 数据源的数据目录所在的位置，每个数据源一个子目录。
  final Directory root;

  final _pages = <String, _Page>{};
  final _lastUrl = <String, String>{};
  final _cookies = <String, List<BrowserCookie>>{};
  final _visible = <Webview>{};

  String _dataFolder(String sourceId) => p.join(root.path, sourceId, 'browser');

  SourceException _unsupported(String message) =>
      SourceException(SourceErrorCode.unsupported, message);

  Future<Webview> _open(
    String sourceId, {
    required bool hidden,
    required String title,
    required bool Function(Uri url) allow,
  }) async {
    try {
      if (!await WebviewWindow.isWebviewAvailable()) {
        throw _unsupported(SSrc.browserMissing);
      }
      final view = await WebviewWindow.create(
        configuration: CreateConfiguration(
          windowWidth: 1100,
          windowHeight: 780,
          title: title,
          openHidden: hidden,
          titleBar: const TitleBarOptions(),
          windows: WindowsWebviewOptions(userDataFolder: _dataFolder(sourceId)),
        ),
      );
      // 只加载数据源声明的域名里的页面。
      await view.setOnUrlRequestCallback((url) {
        final uri = Uri.tryParse(url);
        if (uri == null) return false;
        if (uri.scheme == 'about') return true;
        return allow(uri);
      });
      return view;
    } on PlatformException catch (e) {
      throw _unsupported(SSrc.browserFailed(e.message ?? e.code));
    } on MissingPluginException {
      throw _unsupported(SSrc.browserMissing);
    }
  }

  Future<void> _remember(String sourceId, Webview view) async {
    try {
      _cookies[sourceId] = [
        for (final c in await view.getAllCookies())
          BrowserCookie(
            name: c.name,
            value: c.value,
            domain: c.domain,
            path: c.path.isEmpty ? '/' : c.path,
            expires: c.sessionOnly ? null : c.expires,
            secure: c.secure,
            httpOnly: c.httpOnly,
          ),
      ];
    } on PlatformException {
      // 读不到时沿用上一次的。
    }
  }

  void _check(Uri url, bool Function(Uri url) allow) {
    if (!allow(url)) {
      throw _unsupported(SSrc.browserDomain(url.host));
    }
  }

  // ---- 显示给用户的窗口 ----

  /// 打开一个显示给用户的窗口。[done] 在每次网址变化时判断是否已经完成；
  /// 完成时关掉窗口返回真，用户自己关掉窗口时返回 [whenClosed]。
  Future<bool> _show(
    String sourceId,
    Uri url, {
    required String title,
    required bool Function(Uri url) allow,
    required bool Function(String url) done,
    required bool whenClosed,
  }) async {
    _check(url, allow);
    await _closePage(sourceId);
    final view = await _open(
      sourceId,
      hidden: false,
      title: title,
      allow: allow,
    );
    _visible.add(view);
    final result = Completer<bool>();
    void onChange() {
      final now = view.navigationState.value;
      final current = now.url;
      if (current == null || now.isLoading || result.isCompleted) return;
      if (done(current)) result.complete(true);
    }

    view.navigationState.addListener(onChange);
    unawaited(
      view.onClose.then((_) {
        if (!result.isCompleted) result.complete(whenClosed);
      }),
    );
    try {
      await view.launch(url.toString());
      final ok = await result.future;
      if (ok) {
        // 给页面一点时间把登录状态写完。
        await Future<void>.delayed(const Duration(milliseconds: 600));
      }
      return ok;
    } on PlatformException catch (e) {
      throw SourceException(SourceErrorCode.network, e.message ?? e.code);
    } finally {
      view.navigationState.removeListener(onChange);
      _visible.remove(view);
      if (view.nativeWindowHandle != 0) {
        await _remember(sourceId, view);
        try {
          await view.close();
        } on PlatformException {
          // 窗口已经关了。
        }
      }
    }
  }

  @override
  Future<bool> login(
    String sourceId,
    BrowserLoginRequest request, {
    required bool Function(Uri url) allow,
  }) {
    final pattern = request.successUrlPattern == null
        ? null
        : UrlPattern.parse(request.successUrlPattern!);
    if (request.successUrlPattern != null && pattern == null) {
      throw _unsupported(SSrc.browserPattern);
    }
    return _show(
      sourceId,
      request.url,
      title: SSrc.loginWindow(request.url.host),
      allow: allow,
      done: (url) => pattern != null && pattern.matches(url),
      // 没有写成功条件时，用户关掉窗口就算登录完了，是否登录上由脚本判断。
      whenClosed: pattern == null,
    );
  }

  @override
  Future<bool> verify(
    String sourceId, {
    required bool Function(Uri url) allow,
  }) async {
    final url = Uri.tryParse(_lastUrl[sourceId] ?? '');
    if (url == null || !url.hasScheme) return false;
    return _show(
      sourceId,
      url,
      title: SSrc.verifyWindow(url.host),
      allow: allow,
      done: (_) => false,
      // 用户做完验证后自己关掉窗口。
      whenClosed: true,
    );
  }

  // ---- 后台页面 ----

  Future<_Page> _page(String sourceId, bool Function(Uri url) allow) async {
    final existing = _pages[sourceId];
    if (existing != null && !existing.closed) {
      existing.idle?.cancel();
      return existing;
    }
    final view = await _open(
      sourceId,
      hidden: true,
      title: SSrc.backgroundWindow,
      allow: allow,
    );
    final page = _Page(view);
    view.addJavaScriptHandler(_channel, (data, _) => page.reply(data));
    unawaited(
      view.onClose.then((_) {
        page.closed = true;
        if (identical(_pages[sourceId], page)) _pages.remove(sourceId);
      }),
    );
    return _pages[sourceId] = page;
  }

  void _rest(String sourceId, _Page page) {
    page.idle?.cancel();
    page.idle = Timer(_idleLimit, () => _closePage(sourceId));
  }

  Future<void> _closePage(String sourceId) async {
    final page = _pages.remove(sourceId);
    if (page == null || page.closed) return;
    page.idle?.cancel();
    page.closed = true;
    try {
      await page.view.close();
      await page.view.onClose.timeout(const Duration(seconds: 3));
    } on Object {
      // 关不掉也不影响后面的操作。
    }
  }

  /// 在页面里执行一段代码，等它（或它返回的 Promise）有了结果再回来。
  Future<String> _run(_Page page, String code, Duration timeout) async {
    final completer = Completer<Object?>();
    final id = page.expect(completer);
    final script =
        '''
(function () {
  var send = function (m) { m.id = $id; window.desktopWebview.postMessage(${jsonEncode(_channel)}, m); };
  try {
    Promise.resolve((function () { return (
$code
); })()).then(
      function (v) { send({ ok: true, value: v == null ? "" : String(v) }); },
      function (e) { send({ ok: false, error: String(e && e.message || e) }); });
  } catch (e) { send({ ok: false, error: String(e && e.message || e) }); }
})();''';
    try {
      await page.view.evaluateJavaScript(script);
      final reply = await completer.future.timeout(timeout) as Map;
      if (reply['ok'] != true) {
        throw SourceException(
          SourceErrorCode.scriptError,
          SSrc.browserScript('${reply['error']}'),
        );
      }
      return reply['value'] as String;
    } on TimeoutException {
      throw SourceException(
        SourceErrorCode.timeout,
        SSrc.browserTimeout(timeout.inSeconds),
      );
    } on PlatformException catch (e) {
      throw SourceException(
        SourceErrorCode.scriptError,
        SSrc.browserScript(e.message ?? e.code),
      );
    } finally {
      page.forget(id);
    }
  }

  /// 让后台页面加载 [url]，等到页面可用（[waitFor] 对应的元素出现，
  /// 没有写时等页面加载完）。
  Future<void> _load(
    String sourceId,
    _Page page,
    Uri url,
    String? waitFor,
    Duration timeout,
  ) async {
    final watch = Stopwatch()..start();
    final errors = <WebviewLoadError>[];
    final sub = page.view.onLoadError.listen(errors.add);
    try {
      // 给窗口里原来的页面做个记号：带着记号的是上一个页面，新页面没有。
      try {
        await page.view.evaluateJavaScript('window.__jujianStale = true; 1');
      } on PlatformException {
        // 窗口里还没有页面。
      }
      await page.view.launch(url.toString());
      _lastUrl[sourceId] = url.toString();
      // 就绪时返回页面的网址。没有写 waitFor 时要连续两次停在同一个网址，
      // 页面加载完又自己跳走的情况（例如跳去登录页）等它跳完。
      final arrived =
          '!window.__jujianStale && document.documentElement !== null && '
          'location.href !== "about:blank"';
      final ready = waitFor == null
          ? '($arrived && document.readyState === "complete") ? location.href : ""'
          : '($arrived && document.querySelector(${jsonEncode(waitFor)}) !== null) ? location.href : ""';
      String? settled;
      while (true) {
        if (page.closed) {
          throw SourceException(SourceErrorCode.network, SSrc.browserClosed);
        }
        if (errors.isNotEmpty) {
          throw SourceException(
            SourceErrorCode.network,
            errors.first.description,
          );
        }
        Object? ok;
        try {
          ok = await page.view.evaluateJavaScript(ready);
        } on PlatformException {
          ok = null;
        }
        if (ok is String && ok.isNotEmpty) {
          if (waitFor != null || ok == settled) break;
          settled = ok;
        } else {
          settled = null;
        }
        if (watch.elapsed > timeout) {
          final now = page.view.navigationState.value.url;
          if (now != null) _lastUrl[sourceId] = now;
          throw SourceException(
            SourceErrorCode.timeout,
            waitFor == null
                ? SSrc.browserTimeout(timeout.inSeconds)
                : SSrc.browserWaitFor(waitFor, timeout.inSeconds),
          );
        }
        await Future<void>.delayed(_pollInterval);
      }
      final now = page.view.navigationState.value.url;
      if (now != null) _lastUrl[sourceId] = now;
    } on PlatformException catch (e) {
      throw SourceException(SourceErrorCode.network, e.message ?? e.code);
    } finally {
      await sub.cancel();
    }
  }

  @override
  Future<String> fetchPage(
    String sourceId,
    BrowserPageRequest request, {
    required bool Function(Uri url) allow,
  }) async {
    _check(request.url, allow);
    final page = await _page(sourceId, allow);
    try {
      final watch = Stopwatch()..start();
      await _load(
        sourceId,
        page,
        request.url,
        request.waitFor,
        request.timeout,
      );
      final left = request.timeout - watch.elapsed;
      return await _run(
        page,
        request.evaluate ?? 'document.documentElement.outerHTML',
        left > const Duration(seconds: 2) ? left : const Duration(seconds: 2),
      );
    } finally {
      if (!page.closed) {
        await _remember(sourceId, page.view);
        _rest(sourceId, page);
      }
    }
  }

  @override
  Future<({String body, int status})> pageRequest(
    String sourceId,
    BrowserFetchRequest request, {
    required bool Function(Uri url) allow,
  }) async {
    _check(request.pageUrl, allow);
    _check(request.url, allow);
    final page = await _page(sourceId, allow);
    try {
      final watch = Stopwatch()..start();
      // 已经停在这个页面上时不重新加载。
      final current = page.view.navigationState.value.url;
      if (current != request.pageUrl.toString()) {
        await _load(sourceId, page, request.pageUrl, null, request.timeout);
      }
      final options = jsonEncode({
        'method': request.method,
        'headers': request.headers,
        'body': ?request.body,
        'credentials': 'include',
      });
      final left = request.timeout - watch.elapsed;
      final text = await _run(
        page,
        'fetch(${jsonEncode(request.url.toString())}, $options)'
        '.then(function (r) { return r.text().then(function (t) {'
        ' return JSON.stringify({ status: r.status, body: t }); }); })',
        left > const Duration(seconds: 2) ? left : const Duration(seconds: 2),
      );
      final value = jsonDecode(text) as Map;
      return (status: value['status'] as int, body: value['body'] as String);
    } on SourceException catch (e) {
      // 页面里的 fetch 失败是网络问题，不是脚本的错。
      if (e.code == SourceErrorCode.scriptError) {
        throw SourceException(SourceErrorCode.network, e.message);
      }
      rethrow;
    } finally {
      if (!page.closed) {
        await _remember(sourceId, page.view);
        _rest(sourceId, page);
      }
    }
  }

  @override
  Future<List<BrowserCookie>> cookies(String sourceId) async =>
      _cookies[sourceId] ?? const [];

  @override
  Future<void> clearData(String sourceId) async {
    await _closePage(sourceId);
    _cookies.remove(sourceId);
    _lastUrl.remove(sourceId);
    if (Platform.isWindows) {
      final folder = Directory(_dataFolder(sourceId));
      // 浏览器进程退出后才放开这个目录。
      for (var i = 0; i < 6 && folder.existsSync(); i++) {
        try {
          folder.deleteSync(recursive: true);
        } on FileSystemException {
          await Future<void>.delayed(const Duration(milliseconds: 500));
        }
      }
    } else {
      // 这两个系统上各数据源共用一份浏览器数据，只能一起清掉。
      for (final id in _pages.keys.toList()) {
        await _closePage(id);
      }
      try {
        await WebviewWindow.clearAll();
      } on PlatformException {
        // 清不掉时保持原样。
      } on MissingPluginException {
        // 没有浏览器组件时没有东西要清。
      }
    }
  }

  /// 关掉全部窗口。
  Future<void> dispose() async {
    for (final id in _pages.keys.toList()) {
      await _closePage(id);
    }
    for (final view in _visible.toList()) {
      try {
        await view.close();
      } on Object {
        // 已经关了。
      }
    }
  }
}
