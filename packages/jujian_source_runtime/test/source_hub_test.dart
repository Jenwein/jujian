import 'dart:io';

import 'package:jujian_source_runtime/jujian_source_runtime.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import 'support.dart';

final _demo = File(
  p.join(Directory.current.path, '..', '..', 'sdk', 'examples', 'demo.js'),
).readAsStringSync();

/// 记下被调用了什么的内置浏览器。
class FakeBrowser implements BrowserHost {
  final calls = <String>[];
  var answer = true;

  @override
  Future<bool> login(
    String sourceId,
    BrowserLoginRequest request, {
    required bool Function(Uri url) allow,
  }) async {
    calls.add('login ${request.url} ${request.successUrlPattern}');
    return answer;
  }

  @override
  Future<bool> verify(
    String sourceId, {
    required bool Function(Uri url) allow,
  }) async {
    calls.add('verify $sourceId');
    return answer;
  }

  @override
  Future<String> fetchPage(
    String sourceId,
    BrowserPageRequest request, {
    required bool Function(Uri url) allow,
  }) async {
    calls.add('fetchPage ${request.url} ${request.waitFor}');
    return '<p>页面</p>';
  }

  @override
  Future<({String body, int status})> pageRequest(
    String sourceId,
    BrowserFetchRequest request, {
    required bool Function(Uri url) allow,
  }) async {
    calls.add('pageRequest ${request.method} ${request.url}');
    return (status: 200, body: '{"ok":true}');
  }

  @override
  Future<void> clearData(String sourceId) async => calls.add('clear $sourceId');

  @override
  Future<List<BrowserCookie>> cookies(String sourceId) async => [
    BrowserCookie(name: 'sid', value: 'abc', domain: '.example.com'),
    BrowserCookie(name: 'other', value: 'x', domain: 'tracker.net'),
  ];
}

/// 第一次调用报 [code]，登录或验证之后正常。
String gated(String code) =>
    '''
${header()}
let passed = false;
jujian.register({
  async capabilities() { return { filters: { keyword: true } }; },
  async search() {
    if (!passed) throw new jujian.Error("$code", "先处理一下");
    const page = await jujian.browser.fetchPage({ url: "https://example.com/s", waitFor: ".item" });
    const api = await jujian.browser.pageRequest({ pageUrl: "https://example.com/", url: "https://example.com/api" });
    return { items: [{ ref: { itemId: "1" }, title: page + api.status + api.data }], hasMore: false };
  },
  async detail(ref) { return { ref, title: "x" }; },
  async login() {
    const ok = await jujian.browser.login({ url: "https://example.com/login", successWhen: { urlMatches: "https://example.com/home*" } });
    passed = ok;
    return ok;
  },
  async checkLogin() { return { loggedIn: passed, account: "张三" }; },
});
''';

void main() {
  late Directory dir;
  late SourceHub hub;
  late FakeBrowser browser;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('jujian_hub');
    browser = FakeBrowser();
    hub = SourceHub(directory: dir, http: FakeHttp(), browser: browser);
  });
  tearDown(() async {
    await hub.dispose();
    dir.deleteSync(recursive: true);
  });

  test('导入示例数据源后搜索、看详情、解析链接、检查是否在租', () async {
    var changes = 0;
    hub.changes.listen((_) => changes++);
    final source = hub.install(hub.preview(_demo));
    const id = 'com.example.demo';
    expect(source.meta.id, id);
    expect(hub.enabledSources(), hasLength(1));

    final page = await hub.search(
      id,
      cityCode: '310000',
      values: {
        'rent': {'max': 700000},
      },
      sort: 'rent_asc',
    );
    expect(page.total, 4);
    final first = page.items.first;
    expect(first.sourceName, '示例数据源');
    expect(first.detailed, isFalse);
    expect(first.draft.draft.listing['floor'], isNull);

    final full = await hub.detail(first.id);
    expect(full.id, first.id);
    expect(full.detailed, isTrue);
    expect(full.draft.draft.listing['floor'], 2);
    expect(identical(await hub.detail(first.id), full), isTrue);

    final again = await hub.search(id, cityCode: '310000', sort: 'rent_asc');
    expect(again.items.first.id, first.id);

    final resolved = await hub.resolveUrl('https://example.com/listing/1003');
    expect(resolved!.draft.ref.itemId, '1003');
    expect(resolved.detailed, isTrue);
    expect(await hub.resolveUrl('https://other.com/listing/1'), isNull);
    expect(await hub.resolveUrl('https://example.com/listing/9999'), isNull);

    expect(await hub.checkAvailability(id, SourceRef(itemId: '1005')), 'gone');
    expect(hub.records.map((r) => r.function), contains('search'));
    await Future<void>.delayed(Duration.zero);
    expect(changes, 1);
  });

  test('停用的数据源不能用，删除后候选也清掉', () async {
    hub.install(hub.preview(_demo));
    const id = 'com.example.demo';
    final page = await hub.search(id, cityCode: '310000');
    hub.setEnabled(id, false);
    expect(hub.sourcesFor('https://example.com/listing/1001'), isEmpty);
    await expectLater(
      hub.search(id, cityCode: '310000'),
      throwsA(isA<SourceException>()),
    );
    hub.setEnabled(id, true);
    expect((await hub.search(id, cityCode: '310000')).items, isNotEmpty);
    await hub.remove(id);
    expect(hub.sources(), isEmpty);
    expect(hub.candidate(page.items.first.id), isNull);
  });

  test('数据源的存储跨会话保留，清除后没有', () async {
    hub.install(hub.preview(_demo));
    const id = 'com.example.demo';
    await hub.search(id, cityCode: '310000');
    hub.setEnabled(id, false);
    hub.setEnabled(id, true);
    await hub.search(id, cityCode: '310000');
    final file = File(p.join(dir.path, id, 'storage.json'));
    expect(file.readAsStringSync(), contains('"searchCount":"2"'));
    await hub.clearStorage(id);
    expect(file.existsSync(), isFalse);
  });

  test('需要登录时打开登录窗口，登录后重试', () async {
    hub.install(hub.preview(gated('NEED_LOGIN')));
    const id = 'com.example.test';
    expect((await hub.loginState(id))!.loggedIn, isFalse);
    final page = await hub.search(id, cityCode: '310000');
    expect(page.items.single.draft.draft.title, '<p>页面</p>200{"ok":true}');
    expect(browser.calls, [
      'login https://example.com/login https://example.com/home*',
      'fetchPage https://example.com/s .item',
      'pageRequest GET https://example.com/api',
    ]);
    expect((await hub.loginState(id))!.account, '张三');
    // 浏览器里属于数据源域名的 Cookie 交给了网络请求，别的域名的不要。
    final saved = File(p.join(dir.path, id, 'cookies.json')).readAsStringSync();
    expect(saved, contains('sid=abc'));
    expect(saved, isNot(contains('tracker.net')));
  });

  test('用户没有完成登录时把错误交出去', () async {
    browser.answer = false;
    hub.install(hub.preview(gated('NEED_LOGIN')));
    await expectLater(
      hub.search('com.example.test', cityCode: '310000'),
      throwsA(
        isA<SourceException>().having(
          (e) => e.code,
          'code',
          SourceErrorCode.needLogin,
        ),
      ),
    );
  });

  test('需要人机验证时显示后台页面，完成后重试一次', () async {
    hub.install(hub.preview(gated('NEED_VERIFICATION')));
    await expectLater(
      hub.search('com.example.test', cityCode: '310000'),
      throwsA(
        isA<SourceException>().having(
          (e) => e.code,
          'code',
          SourceErrorCode.needVerification,
        ),
      ),
    );
    expect(browser.calls, ['verify com.example.test']);
  });

  test('退出登录清掉登录状态', () async {
    hub.install(hub.preview(gated('NEED_LOGIN')));
    const id = 'com.example.test';
    final cookies = File(p.join(dir.path, id, 'cookies.json'))
      ..writeAsStringSync('[]');
    await hub.logout(id);
    expect(cookies.existsSync(), isFalse);
    expect(browser.calls, ['clear $id']);
  });
}
