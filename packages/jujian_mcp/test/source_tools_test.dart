import 'dart:io';

import 'package:jujian_core/jujian_core.dart';
import 'package:jujian_mcp/jujian_mcp.dart';
import 'package:jujian_source_runtime/jujian_source_runtime.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import 'support.dart';

final _demo = File(
  p.join(Directory.current.path, '..', '..', 'sdk', 'examples', 'demo.js'),
).readAsStringSync();

/// 搜索时总是报 [code] 的数据源。
String _failing(String code) =>
    '''
// ==JujianSource==
// @id          com.example.gated
// @name        要登录的数据源
// @version     1.0.0
// @protocol    1
// @cities      310000
// @domains     example.com
// @login       required
// ==/JujianSource==
jujian.register({
  async capabilities() { return { filters: { keyword: true } }; },
  async search() { throw new jujian.Error("$code", "先处理一下"); },
  async detail(ref) { return { ref, title: "x" }; },
  async checkLogin() { return { loggedIn: false }; },
});
''';

void main() {
  late Directory dir;
  late SourceHub hub;
  late Fixture f;
  late JujianTools tools;
  final saved = <String>[];

  setUp(() {
    dir = Directory.systemTemp.createTempSync('jujian_mcp_sources');
    hub = SourceHub(directory: dir);
    hub.install(hub.preview(_demo));
    f = Fixture();
    saved.clear();
    tools = JujianTools(f.wb, sources: hub, onListingSaved: saved.add);
  });

  tearDown(() async {
    await hub.dispose();
    dir.deleteSync(recursive: true);
  });

  Future<Json> call(String name, [Json args = const {}]) =>
      tools.callAsync(name, args, client: '测试客户端');

  test('没有数据源入口时不提供数据源工具组', () {
    expect(JujianTools(f.wb).find('list_sources'), isNull);
    expect(tools.find('list_sources'), isNotNull);
    expect(
      () => tools.call('list_sources', {}, client: '测试客户端'),
      throwsA(isA<ToolException>()),
    );
  });

  test('列出数据源和搜索条件', () async {
    final sources = (await call('list_sources'))['sources'] as List;
    final demo = sources.single as Json;
    expect(demo['id'], 'com.example.demo');
    expect(demo['name'], '示例数据源');
    expect(demo['can_resolve_url'], isTrue);
    expect(demo['can_check_availability'], isTrue);
    expect((demo['cities'] as List).first, {
      'city_code': '310000',
      'city_name': '上海',
    });

    final caps = await call('get_source_capabilities', {
      'source_id': 'com.example.demo',
      'city_code': '310000',
    });
    expect((caps['filters'] as Map).keys, contains('rent'));
    expect(caps['sorts'], contains('default'));
  });

  test('搜索、收藏候选、检查是否在租', () async {
    final found = await call('search_sources', {
      'source_id': 'com.example.demo',
      'city_code': '310000',
      'filters': {
        'rent': {'max': 700000},
      },
    });
    final candidates = (found['candidates'] as List).cast<Json>();
    expect(candidates, isNotEmpty);
    final first = candidates.first;
    final content = first['external_content'] as Json;
    expect(content['note'], externalContentNote);
    expect(content['title'], isNotNull);
    expect(first.containsKey('saved_listing_id'), isFalse);

    final r = await call('save_candidate', {
      'project_id': f.projectId,
      'candidate_id': first['candidate_id'],
    });
    final listingId = r['listing_id'] as String;
    expect(r['merged_into_existing'], isFalse);
    expect(saved, [listingId]);
    final bundle = f.wb.bundle(listingId)!;
    expect(bundle.sources.single.origin, SourceOrigin.dataSource);
    expect(bundle.sources.single.dataSourceId, 'com.example.demo');
    expect(f.store.batch(r['batch_id'] as String)!.actor, 'ai:测试客户端');

    // 再搜一次，同一条候选标出已收藏。
    final again = await call('search_sources', {
      'source_id': 'com.example.demo',
      'city_code': '310000',
      'filters': {
        'rent': {'max': 700000},
      },
    });
    expect(
      ((again['candidates'] as List).first as Json)['saved_listing_id'],
      listingId,
    );

    final checked = await call('check_availability', {'listing_id': listingId});
    expect(checked['result'], 'available');
    expect(
      f.wb.bundle(listingId)!.listing.availability,
      Availability.available,
    );

    // 手动录入的房源没法向数据源检查。
    final manual = f.create();
    await expectLater(
      call('check_availability', {'listing_id': manual}),
      throwsA(
        isA<ToolException>().having(
          (e) => e.message,
          'message',
          contains('没法检查'),
        ),
      ),
    );
  });

  test('解析链接；没有数据源能解析时报错', () async {
    final r = await call('resolve_url', {
      'url': 'https://example.com/listing/1003',
    });
    final c = r['candidate'] as Json;
    expect(c['detailed'], isTrue);
    expect((c['external_content'] as Json)['platform_item_id'], '1003');
    await expectLater(
      call('resolve_url', {'url': 'https://other.test/1'}),
      throwsA(isA<ToolException>()),
    );
  });

  test('数据源需要登录或人机验证时返回说明，不打开窗口', () async {
    for (final code in ['NEED_LOGIN', 'NEED_VERIFICATION']) {
      hub.install(hub.preview(_failing(code)));
      await expectLater(
        call('search_sources', {
          'source_id': 'com.example.gated',
          'city_code': '310000',
        }),
        throwsA(
          isA<ToolException>().having(
            (e) => e.message,
            'message',
            allOf(contains(code), contains('居见应用')),
          ),
        ),
      );
    }
    final sources = (await call('list_sources'))['sources'] as List;
    expect(
      sources.cast<Json>().firstWhere(
        (s) => s['id'] == 'com.example.gated',
      )['login'],
      'logged_out',
    );
  });
}
