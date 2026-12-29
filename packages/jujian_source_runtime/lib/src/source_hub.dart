/// 数据源的总入口：管理已导入的数据源和它们的会话，执行搜索并保存候选。
library;

import 'dart:async';
import 'dart:io';

import 'package:jujian_core/jujian_core.dart';
import 'package:path/path.dart' as p;

import 'browser_host.dart';
import 'errors.dart';
import 'http.dart';
import 'query.dart';
import 'quickjs_engine.dart';
import 'script_engine.dart';
import 'source_draft.dart';
import 'source_registry.dart';
import 'source_session.dart';
import 'storage.dart';

/// 调试面板保留最近多少次调用。
const callRecordLimit = 200;

/// 内存里最多保留多少条候选。
const candidateLimit = 2000;

/// 搜索返回的一条临时结果。收藏之后才成为房源。
class Candidate {
  Candidate({
    required this.id,
    required this.sourceId,
    required this.sourceName,
    required this.draft,
    required this.detailed,
  });

  /// 候选的编号，只在应用这次运行期间有效。
  final String id;
  final String sourceId;
  final String sourceName;
  final SourceDraft draft;

  /// 是否已经用 `detail` 取过完整信息。
  final bool detailed;
}

/// 一页候选。
class CandidatePage {
  CandidatePage({required this.items, required this.hasMore, this.total});

  final List<Candidate> items;
  final bool hasMore;
  final int? total;
}

class _Live {
  _Live(this.session, this.cookies, this.script);

  final SourceSession session;
  final FileCookieStore cookies;
  final String script;
}

/// 数据源的总入口。界面和 MCP 都通过它使用数据源。
class SourceHub {
  SourceHub({
    required Directory directory,
    HttpTransport? http,
    this.browser,
    this._engine = const QuickJsEngine(),
  }) : registry = SourceRegistry(directory),
       _http = http ?? IoHttpTransport(),
       _ownsHttp = http == null,
       _storage = FileSourceStorage(directory);

  final SourceRegistry registry;

  /// 内置浏览器；为空时用到它的数据源报不支持。
  final BrowserHost? browser;

  final HttpTransport _http;
  final bool _ownsHttp;
  final ScriptEngine _engine;
  final SourceStorage _storage;
  final _live = <String, _Live>{};
  final _candidates = <String, Candidate>{};
  final _records = <SourceCallRecord>[];
  final _changes = StreamController<void>.broadcast();
  final _recordAdded = StreamController<SourceCallRecord>.broadcast();
  var _nextCandidate = 0;

  /// 数据源的清单或状态有变化时发出。
  Stream<void> get changes => _changes.stream;

  /// 每完成一次调用发出它的记录。
  Stream<SourceCallRecord> get recordAdded => _recordAdded.stream;

  /// 最近的调用记录，新的在后。
  List<SourceCallRecord> get records => List.unmodifiable(_records);

  /// 清空调用记录。
  void clearRecords() => _records.clear();

  // ---- 管理 ----

  /// 全部已导入的数据源。
  List<InstalledSource> sources() => registry.list();

  /// 已启用的数据源。
  List<InstalledSource> enabledSources() => [
    for (final s in registry.list())
      if (s.enabled) s,
  ];

  /// 检查一份脚本，给出导入前要显示的内容。
  SourcePreview preview(String script) => registry.preview(script);

  /// 从网址下载脚本并给出导入前要显示的内容。
  Future<SourcePreview> previewUrl(Uri url) async =>
      registry.preview(await downloadSourceScript(url, _http));

  /// 导入或更新。
  InstalledSource install(SourcePreview preview, {String? origin}) {
    final source = registry.install(preview.script, origin: origin);
    _drop(source.meta.id);
    _changes.add(null);
    return source;
  }

  /// 有新版本时返回它的预览。
  Future<SourcePreview?> checkUpdate(String id) =>
      checkSourceUpdate(registry, id, _http);

  void setEnabled(String id, bool enabled) {
    registry.setEnabled(id, enabled);
    if (!enabled) _drop(id);
    _changes.add(null);
  }

  /// 删除数据源，连同它的存储和登录状态。
  Future<void> remove(String id) async {
    _drop(id);
    await browser?.clearData(id);
    registry.remove(id);
    _candidates.removeWhere((_, c) => c.sourceId == id);
    _changes.add(null);
  }

  /// 清除数据源的存储。
  Future<void> clearStorage(String id) async {
    final live = _live[id];
    if (live != null) {
      await live.session.clearStorage();
    } else {
      _storage.clear(id);
    }
  }

  /// 退出登录：清除数据源的登录状态。
  Future<void> logout(String id) async {
    _drop(id);
    FileCookieStore(_cookieFile(id)).clear();
    await browser?.clearData(id);
    _changes.add(null);
  }

  File _cookieFile(String id) =>
      File(p.join(registry.dataDirectory(id).path, 'cookies.json'));

  void _drop(String id) => _live.remove(id)?.session.close();

  _Live _session(String id) {
    final source = registry.find(id);
    if (source == null) {
      throw SourceException(SourceErrorCode.unsupported, '没有这个数据源');
    }
    if (!source.enabled) {
      throw SourceException(SourceErrorCode.unsupported, '这个数据源已经停用');
    }
    final live = _live[id];
    if (live != null && live.script == source.script) return live;
    live?.session.close();
    final cookies = FileCookieStore(_cookieFile(id));
    return _live[id] = _Live(
      SourceSession(
        meta: source.meta,
        script: source.script,
        http: _http,
        storage: _storage,
        cookies: cookies,
        browser: browser,
        engine: _engine,
        onRecord: _record,
      ),
      cookies,
      source.script,
    );
  }

  void _record(SourceCallRecord record) {
    _records.add(record);
    if (_records.length > callRecordLimit) {
      _records.removeRange(0, _records.length - callRecordLimit);
    }
    _recordAdded.add(record);
  }

  /// 执行一次调用。脚本报告需要登录或人机验证时，让用户完成后重试一次；
  /// [interactive] 为假时不打开窗口，直接把错误交给调用方。
  Future<T> _call<T>(
    String id,
    Future<T> Function(SourceSession s) body, {
    bool interactive = true,
  }) async {
    final session = _session(id).session;
    try {
      return await body(session);
    } on SourceException catch (e) {
      if (!interactive) rethrow;
      if (e.code == SourceErrorCode.needLogin) {
        if (browser == null || !(await session.functions()).contains('login')) {
          rethrow;
        }
        if (!await session.login()) rethrow;
        _changes.add(null);
      } else if (e.code == SourceErrorCode.needVerification) {
        final host = browser;
        if (host == null) rethrow;
        if (!await host.verify(id, allow: session.meta.allowsUrl)) rethrow;
        await session.syncBrowserCookies();
      } else {
        rethrow;
      }
      return body(session);
    }
  }

  // ---- 使用 ----

  /// 数据源实现了协议里的哪些函数。
  Future<Set<String>> functions(String id) => _session(id).session.functions();

  Future<SourceCapabilities> capabilities(
    String id,
    String cityCode, {
    bool interactive = true,
  }) => _call(id, (s) => s.capabilities(cityCode), interactive: interactive);

  /// 当前的登录状态；数据源没有实现 `checkLogin` 时返回空。
  Future<SourceLoginState?> loginState(String id) async {
    if (!(await functions(id)).contains('checkLogin')) return null;
    return _session(id).session.checkLogin();
  }

  /// 打开登录窗口让用户登录。
  Future<bool> login(String id) async {
    final ok = await _session(id).session.login();
    _changes.add(null);
    return ok;
  }

  Candidate _keep(
    String sourceId,
    SourceDraft draft, {
    required bool detailed,
  }) {
    final source = registry.find(sourceId)!;
    // 同一条房源再次出现时沿用原来的编号。
    final old = _candidates.values
        .where(
          (c) => c.sourceId == sourceId && c.draft.ref.key == draft.ref.key,
        )
        .firstOrNull;
    final candidate = Candidate(
      id: old?.id ?? 'c${++_nextCandidate}',
      sourceId: sourceId,
      sourceName: source.meta.name,
      draft: draft,
      detailed: detailed,
    );
    _candidates.remove(candidate.id);
    _candidates[candidate.id] = candidate;
    while (_candidates.length > candidateLimit) {
      _candidates.remove(_candidates.keys.first);
    }
    return candidate;
  }

  /// 搜索。[values] 的写法见 [buildSearchQuery]。
  Future<CandidatePage> search(
    String id, {
    required String cityCode,
    Map<String, Object?> values = const {},
    String sort = 'default',
    int page = 1,
    bool interactive = true,
  }) async {
    final capabilities = await this.capabilities(
      id,
      cityCode,
      interactive: interactive,
    );
    final query = buildSearchQuery(
      cityCode: cityCode,
      capabilities: capabilities,
      values: values,
      sort: sort,
    );
    final result = await _call(
      id,
      (s) => s.search(query, page),
      interactive: interactive,
    );
    return CandidatePage(
      items: [for (final d in result.items) _keep(id, d, detailed: false)],
      hasMore: result.hasMore,
      total: result.total,
    );
  }

  /// 按编号找候选。
  Candidate? candidate(String candidateId) => _candidates[candidateId];

  /// 取候选的完整信息。已经取过的直接返回。
  Future<Candidate> detail(
    String candidateId, {
    bool interactive = true,
  }) async {
    final candidate = _candidates[candidateId];
    if (candidate == null) {
      throw SourceException(SourceErrorCode.notFound, '这条候选已经不在了，请重新搜索');
    }
    if (candidate.detailed) return candidate;
    final draft = await _call(
      candidate.sourceId,
      (s) => s.detail(candidate.draft.ref),
      interactive: interactive,
    );
    return _keep(candidate.sourceId, draft, detailed: true);
  }

  /// 能解析 [url] 的已启用数据源。
  List<InstalledSource> sourcesFor(String url) => [
    for (final s in enabledSources())
      if (s.meta.matchesUrl(url)) s,
  ];

  /// 用匹配的数据源把链接解析成候选。没有数据源能解析时返回空。
  Future<Candidate?> resolveUrl(String url, {bool interactive = true}) async {
    SourceException? failure;
    for (final source in sourcesFor(url)) {
      final id = source.meta.id;
      if (!(await functions(id)).contains('resolveUrl')) continue;
      try {
        final draft = await _call(
          id,
          (s) => s.resolveUrl(url),
          interactive: interactive,
        );
        if (draft != null) return _keep(id, draft, detailed: true);
      } on SourceException catch (e) {
        failure ??= e;
      }
    }
    if (failure != null) throw failure;
    return null;
  }

  /// 检查一条房源是否还在出租；数据源没有实现时返回 `unknown`。
  Future<String> checkAvailability(
    String id,
    SourceRef ref, {
    bool interactive = true,
  }) async {
    if (!(await functions(id)).contains('checkAvailability')) return 'unknown';
    return _call(id, (s) => s.checkAvailability(ref), interactive: interactive);
  }

  /// 一套房源能向哪个数据源检查是否还在出租：来源记录里记着数据源、
  /// 那个数据源现在启用着。没有时返回空。
  (InstalledSource, SourceRef)? checkTarget(ListingBundle bundle) {
    final enabled = {for (final s in enabledSources()) s.meta.id: s};
    for (final record in bundle.sources.reversed) {
      final source = enabled[record.dataSourceId];
      if (source == null || record.isDeleted) continue;
      if (record.platformItemId == null && record.url == null) continue;
      return (
        source,
        SourceRef(itemId: record.platformItemId, url: record.url),
      );
    }
    return null;
  }

  /// 清除全部候选。
  void clearCandidates() => _candidates.clear();

  /// 释放全部会话。
  Future<void> dispose() async {
    for (final live in _live.values) {
      live.session.close();
    }
    _live.clear();
    if (_ownsHttp) _http.close();
    await _changes.close();
    await _recordAdded.close();
  }
}
