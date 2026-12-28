import 'dart:convert';

import 'package:jujian_source_runtime/jujian_source_runtime.dart';
import 'package:test/test.dart';

import 'support.dart';

Matcher fails(String code, [Object? message]) => throwsA(
  isA<SourceException>()
      .having((e) => e.code, 'code', code)
      .having((e) => e.message, 'message', message ?? anything),
);

void main() {
  group('加载脚本', () {
    test('读出脚本实现了哪些函数', () async {
      final s = session(
        impl('async checkLogin() { return { loggedIn: false }; },'),
      );
      expect(await s.functions(), {
        'capabilities',
        'search',
        'detail',
        'checkLogin',
      });
      s.close();
    });

    test('语法错误、没有登记、缺少必需的函数都报脚本错误', () async {
      await expectLater(
        session('jujian.register({').functions(),
        fails(SourceErrorCode.scriptError, contains('语法')),
      );
      await expectLater(
        session('const a = 1;').functions(),
        fails(SourceErrorCode.scriptError, contains('jujian.register')),
      );
      await expectLater(
        session('jujian.register({ async search() {} });').functions(),
        fails(SourceErrorCode.scriptError, contains('capabilities')),
      );
      await expectLater(
        session('null.x;').functions(),
        fails(SourceErrorCode.scriptError),
      );
    });

    test('脚本环境里没有文件、网络、定时器这些东西', () async {
      final s = session(
        impl('''
        async resolveUrl() {
          return { ref: { itemId: [typeof fetch, typeof require, typeof setTimeout,
            typeof process, typeof std, typeof os, typeof __jj_sync, typeof __jj_async].join() } };
        },'''),
      );
      final d = await s.resolveUrl('https://example.com/listing/1');
      expect(d!.ref.itemId, List.filled(8, 'undefined').join(','));
      s.close();
    });

    test('jujian 对象不能被脚本改掉', () async {
      final s = session(
        impl('''
        async resolveUrl() {
          try { jujian.http = null; } catch (e) {}
          try { jujian.source.id = "x"; } catch (e) {}
          return { ref: { itemId: typeof jujian.http.request + ":" + jujian.source.id } };
        },'''),
      );
      final d = await s.resolveUrl('https://example.com/listing/1');
      expect(d!.ref.itemId, 'function:com.example.test');
      s.close();
    });
  });

  group('调用', () {
    test('搜索：参数传进去，草稿校验后返回', () async {
      final records = <SourceCallRecord>[];
      final s = session(
        impl('').replaceFirst('return { items: [], hasMore: false };', '''
          jujian.log("搜索", query, page);
          return {
            items: [
              { ref: { itemId: "1", url: "https://example.com/listing/1" },
                title: "某某小区 两室一厅", rental_type: "whole", bedrooms: 2,
                area_sqm: 78, orientation: "s", facilities: ["ac", "washer"],
                community: { name: "某某小区", district_name: "浦东新区" },
                lease: { monthly_rent: query.rent.max, pay_cycle_months: 3 },
                publisher: { name: "张某", role: "agent", company: "某某门店", age: 3 },
                images: ["https://example.com/img/1.jpg", "javascript:alert(1)"],
                published_at: "2026-12-18T02:00:00Z",
                raw_text: "原文", raw: { id: 1 }, mystery: 1, floor: "高" },
              { title: "没有 ref" },
              { ref: { itemId: "1" }, title: "重复" },
            ],
            hasMore: true, total: 256,
          };'''),
        records: records,
      );
      final page = await s.search({
        'city': '310000',
        'rent': {'max': 700000},
      }, 2);
      expect(page.hasMore, isTrue);
      expect(page.total, 256);
      expect(page.items, hasLength(1));
      expect(page.dropped, hasLength(2));
      final d = page.items.single;
      expect(d.ref.itemId, '1');
      expect(d.draft.title, '某某小区 两室一厅');
      expect(d.draft.listing['facilities'], ['ac', 'washer']);
      expect(d.draft.lease['monthly_rent'], 700000);
      expect(d.draft.community!['name'], '某某小区');
      expect(d.draft.images, ['https://example.com/img/1.jpg']);
      expect(d.draft.source, {
        'platform': '测试数据源',
        'captured_at': isA<String>(),
        'url': 'https://example.com/listing/1',
        'platform_item_id': '1',
        'published_at': '2026-12-18T02:00:00.000Z',
        'raw_text': '原文',
        'raw_payload': {'id': 1},
      });
      expect(d.publisher, {'name': '张某', 'role': 'agent', 'company': '某某门店'});
      expect(d.dropped.join('\n'), allOf(contains('mystery'), contains('age')));
      final r = records.single;
      expect(r.function, 'search');
      expect(r.logs.single, '搜索 {"city":"310000","rent":{"max":700000}} 2');
      expect(r.error, isNull);
      expect(r.dropped, isNotEmpty);
      s.close();
    });

    test('搜索条件：只留标准的条件和排序', () async {
      final s = session(
        impl('').replaceFirst(
          'return { filters: { keyword: true }, sorts: ["default"] };',
          '''return {
            filters: {
              keyword: true,
              district: { options: [{ value: "310115", label: "浦东新区" }] },
              subway: { options: [{ value: "L2", label: "2 号线",
                children: [{ value: "S1", label: "世纪大道" }] }] },
              rent: { min: true, max: true },
              area: { max: true },
              rental_type: { options: ["whole", "shared_room"] },
              bedrooms: { options: [1, 2, 3, {}] },
              orientation: false,
              pets: true,
            },
            sorts: ["rent_asc", "hot"], pageSize: 30,
          };''',
        ),
      );
      final c = await s.capabilities('310000');
      expect(c.filters.keys, [
        'keyword',
        'district',
        'subway',
        'rent',
        'rental_type',
        'bedrooms',
        'area',
      ]);
      expect((c.filters['area']! as RangeFilter).min, isFalse);
      final subway = c.filters['subway']! as OptionFilter;
      expect(subway.options.single.children.single.label, '世纪大道');
      expect((c.filters['bedrooms']! as OptionFilter).options, hasLength(3));
      expect(c.sorts, ['default', 'rent_asc']);
      expect(c.pageSize, 30);
      expect(c.dropped, hasLength(3));
      s.close();
    });

    test('详情和链接解析：脚本没写 ref 时用调用时给的', () async {
      final s = session(
        impl('''
        async resolveUrl(url) {
          return url.endsWith("/0") ? null : { title: "解析出的", bedrooms: 1 };
        },''').replaceFirst(
          'return { ref, title: "x" };',
          'return { title: "详情", ref: { url: "https://example.com/listing/9" } };',
        ),
      );
      final d = await s.detail(SourceRef(itemId: '9'));
      expect(d.ref.itemId, '9');
      expect(d.ref.url, 'https://example.com/listing/9');
      final r = await s.resolveUrl('https://example.com/listing/5');
      expect(r!.ref.url, 'https://example.com/listing/5');
      expect(r.draft.source!['url'], 'https://example.com/listing/5');
      expect(await s.resolveUrl('https://example.com/listing/0'), isNull);
      s.close();
    });

    test('是否在租和登录状态', () async {
      final s = session(
        impl('''
        async checkAvailability(ref) {
          if (ref.itemId === "404") throw new jujian.Error("NOT_FOUND", "没了");
          if (ref.itemId === "bad") return { state: "maybe" };
          return { state: "available" };
        },
        async checkLogin() { return { loggedIn: true, account: " 张三 " }; },'''),
      );
      expect(await s.checkAvailability(SourceRef(itemId: '1')), 'available');
      expect(await s.checkAvailability(SourceRef(itemId: '404')), 'gone');
      await expectLater(
        s.checkAvailability(SourceRef(itemId: 'bad')),
        fails(SourceErrorCode.badResult),
      );
      final login = await s.checkLogin();
      expect(login.loggedIn, isTrue);
      expect(login.account, '张三');
      s.close();
    });

    test('没有实现的可选函数报不支持', () async {
      final s = session(impl(''));
      await expectLater(
        s.checkLogin(),
        fails(SourceErrorCode.unsupported, contains('checkLogin')),
      );
      s.close();
    });

    test('同一个会话的调用一个接一个执行', () async {
      final http = FakeHttp({'https://example.com/a': 'ok'})
        ..delay = const Duration(milliseconds: 80);
      final s = session(
        impl('''
        async resolveUrl(url) {
          jujian.storage.set("n", (jujian.storage.get("n") || 0) + 1);
          const before = jujian.storage.get("n");
          await jujian.http.request({ url: "https://example.com/a" });
          return { ref: { itemId: before + "-" + jujian.storage.get("n") } };
        },'''),
        http: http,
      );
      final results = await Future.wait([
        for (var i = 0; i < 3; i++)
          s.resolveUrl('https://example.com/listing/$i'),
      ]);
      expect(results.map((d) => d!.ref.itemId), ['1-1', '2-2', '3-3']);
      s.close();
    });
  });

  group('错误', () {
    test('脚本报告的错误带着代码传出来', () async {
      final records = <SourceCallRecord>[];
      final s = session(
        impl('''
        async resolveUrl(url) {
          const code = url.split("/").pop();
          if (code === "plain") throw new Error("坏了");
          if (code === "type") return null.x;
          if (code === "string") throw "字符串";
          throw new jujian.Error(code, "说明");
        },'''),
        records: records,
      );
      for (final code in SourceErrorCode.fromScript) {
        await expectLater(
          s.resolveUrl('https://example.com/listing/$code'),
          fails(code, '说明'),
        );
      }
      await expectLater(
        s.resolveUrl('https://example.com/listing/WHATEVER'),
        fails(SourceErrorCode.scriptError, contains('WHATEVER')),
      );
      await expectLater(
        s.resolveUrl('https://example.com/listing/plain'),
        fails(SourceErrorCode.scriptError, contains('坏了')),
      );
      await expectLater(
        s.resolveUrl('https://example.com/listing/type'),
        fails(SourceErrorCode.scriptError, contains('TypeError')),
      );
      await expectLater(
        s.resolveUrl('https://example.com/listing/string'),
        fails(SourceErrorCode.scriptError, contains('字符串')),
      );
      expect(records.last.error!.code, SourceErrorCode.scriptError);
      s.close();
    });

    test('死循环被中断，之后会话还能用', () async {
      final s = session(
        impl('''
        async resolveUrl(url) {
          if (url.endsWith("/loop")) while (true) {}
          return { ref: { itemId: "ok" } };
        },'''),
      );
      await expectLater(
        s.resolveUrl('https://example.com/listing/loop'),
        fails(SourceErrorCode.scriptError, contains('中断')),
      );
      expect(
        (await s.resolveUrl('https://example.com/listing/1'))!.ref.itemId,
        'ok',
      );
      s.close();
    });

    test('内存超限被拦下，之后会话还能用', () async {
      final s = session(
        impl('''
        async resolveUrl(url) {
          if (url.endsWith("/big")) { const a = []; while (true) a.push(new Array(100000).fill(1)); }
          return { ref: { itemId: "ok" } };
        },'''),
        sliceTimeout: const Duration(seconds: 10),
      );
      await expectLater(
        s.resolveUrl('https://example.com/listing/big'),
        fails(SourceErrorCode.scriptError, contains('内存')),
      );
      expect(
        (await s.resolveUrl('https://example.com/listing/1'))!.ref.itemId,
        'ok',
      );
      s.close();
    });

    test('调用超时：等着的请求不再把结果交给脚本，之后会话重新加载', () async {
      final http = FakeHttp({'https://example.com/slow': 'late'})
        ..delay = const Duration(milliseconds: 600);
      final s = session(
        impl('''
        async resolveUrl(url) {
          if (url.endsWith("/slow")) {
            while (true) { try { await jujian.http.request({ url: "https://example.com/slow" }); } catch (e) {} }
          }
          return { ref: { itemId: "ok" } };
        },'''),
        http: http,
        callTimeout: const Duration(milliseconds: 300),
      );
      await expectLater(
        s.resolveUrl('https://example.com/listing/slow'),
        fails(SourceErrorCode.timeout),
      );
      expect(
        (await s.resolveUrl('https://example.com/listing/1'))!.ref.itemId,
        'ok',
      );
      await Future<void>.delayed(const Duration(seconds: 1));
      expect(http.calls, hasLength(1));
      s.close();
    });

    test('返回不能写成 JSON 的内容报脚本错误', () async {
      final s = session(
        impl('async resolveUrl() { const a = {}; a.self = a; return a; },'),
      );
      await expectLater(
        s.resolveUrl('https://example.com/listing/1'),
        fails(SourceErrorCode.scriptError),
      );
      s.close();
    });
  });

  group('能力', () {
    test('网络请求：三种返回形式，请求内容原样发出', () async {
      final http = FakeHttp({
        'https://api.example.com/json': '{"n": 1, "名": "值"}',
        'https://example.com/text': '<p>你好</p>',
        'https://example.com/bytes': [0, 1, 254, 255],
        'https://example.com/missing': 404,
      });
      final records = <SourceCallRecord>[];
      final s = session(
        impl('''
        async resolveUrl() {
          const j = await jujian.http.request({
            url: "https://api.example.com/json", method: "post",
            headers: { "Content-Type": "application/json", "X-N": 5 },
            body: JSON.stringify({ city: "上海" }), responseType: "json", timeout: 3000,
          });
          const t = await jujian.http.request({ url: "https://example.com/text" });
          const b = await jujian.http.request({ url: "https://example.com/bytes", responseType: "bytes" });
          const m = await jujian.http.request({ url: "https://example.com/missing" });
          let bad = "";
          try { await jujian.http.request({ url: "https://example.com/text", responseType: "json" }); }
          catch (e) { bad = e.code; }
          return { ref: { itemId: [j.status, j.data.n, j.data["名"], t.data, b.data instanceof Uint8Array,
            Array.from(b.data).join("."), m.status, bad, j.url, j.headers["content-type"]].join("|") } };
        },'''),
        http: http,
        records: records,
      );
      final d = await s.resolveUrl('https://example.com/listing/1');
      expect(
        d!.ref.itemId,
        '200|1|值|<p>你好</p>|true|0.1.254.255|404|PARSE_ERROR|'
        'https://api.example.com/json|text/html; charset=utf-8',
      );
      final first = http.calls.first;
      expect(first.method, 'POST');
      expect(first.headers, {'Content-Type': 'application/json', 'X-N': '5'});
      expect(utf8.decode(first.body!), '{"city":"上海"}');
      expect(first.timeout, const Duration(seconds: 3));
      final requests = records.single.requests;
      expect(requests, hasLength(5));
      expect(requests[3].status, 404);
      expect(requests.first.via, 'http');
      s.close();
    });

    test('网络请求：声明之外的域名和别的协议访问不了', () async {
      final http = FakeHttp({'https://example.com/text': 'x'});
      final s = session(
        impl('''
        async resolveUrl() {
          const codes = [];
          for (const url of ["https://evil.net/a", "https://example.com.evil.net/",
              "file:///etc/passwd", "http://127.0.0.1:17800/mcp", "not a url",
              "https://user:pw@example.com/"]) {
            try { await jujian.http.request({ url }); codes.push("ok"); }
            catch (e) { codes.push(e.code); }
          }
          return { ref: { itemId: codes.join() } };
        },'''),
        http: http,
      );
      final d = await s.resolveUrl('https://example.com/listing/1');
      expect(d!.ref.itemId, List.filled(6, 'UNSUPPORTED').join(','));
      expect(http.calls, isEmpty);
      s.close();
    });

    test('网络请求：按间隔排队', () async {
      final http = FakeHttp({'https://example.com/a': 'x'});
      final s = session(
        impl('''
        async resolveUrl() {
          await Promise.all([1, 2, 3].map(() => jujian.http.request({ url: "https://example.com/a" })));
          return { ref: { itemId: "ok" } };
        },'''),
        http: http,
        interval: '300',
      );
      await s.resolveUrl('https://example.com/listing/1');
      final gaps = [
        for (var i = 1; i < http.times.length; i++)
          http.times[i].difference(http.times[i - 1]).inMilliseconds,
      ];
      expect(gaps, hasLength(2));
      expect(gaps, everyElement(greaterThanOrEqualTo(280)));
      s.close();
    });

    test('解析工具：选择器查询、文字、属性、内部 HTML', () async {
      final s = session(
        impl(r'''
        async resolveUrl() {
          const doc = jujian.html.parse(`<html><body>
            <h1 class="title"> 某某小区 </h1>
            <ul><li class="item"><a href="/l/1">一 <b>室</b></a></li>
                <li class="item"><a href="/l/2">两室</a></li></ul>
          </body></html>`);
          const links = doc.selectAll("li.item a").map(a => a.attr("href"));
          const first = doc.select("li.item");
          let bad = "";
          try { doc.select("li["); } catch (e) { bad = e.code; }
          return { ref: { itemId: [doc.select("h1.title").text(), links.join(","),
            first.select("a").text(), first.select("a").html(), String(doc.select(".none")),
            String(first.select("a").attr("title")), doc.selectAll(".none").length, bad].join("|") } };
        },'''),
      );
      final d = await s.resolveUrl('https://example.com/listing/1');
      expect(
        d!.ref.itemId,
        '某某小区|/l/1,/l/2|一 室|一 <b>室</b>|null|null|0|SCRIPT_ERROR',
      );
      s.close();
    });

    test('存储：跨调用保留，各数据源互相独立，超过上限写不进去', () async {
      final storage = MemorySourceStorage();
      const body = '''
        async resolveUrl(url) {
          if (url.endsWith("/set")) { jujian.storage.set("k", { a: [1, "二"] }); jujian.storage.set("gone", 1); jujian.storage.remove("gone"); }
          if (url.endsWith("/big")) {
            try { jujian.storage.set("big", "x".repeat(1100000)); } catch (e) { return { ref: { itemId: e.code } }; }
          }
          return { ref: { itemId: JSON.stringify([jujian.storage.get("k"), jujian.storage.get("gone")]) } };
        },''';
      final s = session(impl(body), storage: storage);
      await s.resolveUrl('https://example.com/listing/set');
      s.close();
      final again = session(impl(body), storage: storage);
      expect(
        (await again.resolveUrl('https://example.com/listing/get'))!.ref.itemId,
        '[{"a":[1,"二"]},null]',
      );
      expect(
        (await again.resolveUrl('https://example.com/listing/big'))!.ref.itemId,
        'UNSUPPORTED',
      );
      await again.clearStorage();
      expect(
        (await again.resolveUrl('https://example.com/listing/get'))!.ref.itemId,
        '[null,null]',
      );
      again.close();
      expect(storage.load('com.other'), isEmpty);
    });

    test('工具函数', () async {
      final s = session(
        impl('''
        async resolveUrl() {
          const u = jujian.util;
          return { ref: { itemId: [
            u.base64.encode("居见"), u.base64.decode("5bGF6KeB"),
            u.base64.decodeBytes("AAH/").length,
            u.md5("abc"), u.sha1("abc").length, u.sha256("abc").length,
            u.hmac("sha256", "key", "abc").length,
            u.urlEncode("a b&居"), u.urlEncode({ q: "两室", n: 1, skip: null }),
            u.parseDate("2026-12-18 10:30") !== null, String(u.parseDate("看不懂")),
            u.parseDate(1766000000).slice(0, 4),
          ].join("|") } };
        },'''),
      );
      final d = await s.resolveUrl('https://example.com/listing/1');
      expect(
        d!.ref.itemId,
        '5bGF6KeB|居见|3|900150983cd24fb0d6963f7d28e17f72|40|64|64|'
        'a+b%26%E5%B1%85|q=%E4%B8%A4%E5%AE%A4&n=1|true|null|2025',
      );
      s.close();
    });

    test('等待、说明信息，以及没有内置浏览器时的提示', () async {
      final s = session(
        impl('''
        async resolveUrl() {
          const t = Date.now();
          await jujian.sleep(120);
          let code = "";
          try { await jujian.browser.fetchPage({ url: "https://example.com/" }); }
          catch (e) { code = e.code; }
          return { ref: { itemId: [Date.now() - t >= 100, jujian.source.name,
            jujian.source.domains.join(), jujian.source.interval, code].join("|") } };
        },'''),
      );
      final d = await s.resolveUrl('https://example.com/listing/1');
      expect(d!.ref.itemId, 'true|测试数据源|example.com|200|UNSUPPORTED');
      s.close();
    });
  });
}
