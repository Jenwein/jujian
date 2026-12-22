import 'package:jujian_source_runtime/jujian_source_runtime.dart';
import 'package:test/test.dart';

const _full = '''
// ==JujianSource==
// @id          com.example.demo
// @name        示例数据源
// @version     1.0.0
// @protocol    1
// @author      某某
// @description 返回虚构房源，用于演示协议
// @cities      310000, 110000
// @domains     example.com, api.example.com
// @match       https://example.com/listing/*
// @match       https://m.example.com/l/*.html
// @login       none
// @interval    1500
// @updateUrl   https://example.com/sources/demo.js
// ==/JujianSource==

jujian.register({});
''';

String _with(Map<String, String?> changes) {
  final lines = _full.split('\n');
  final out = <String>[];
  for (final line in lines) {
    final m = RegExp(r'^// @(\w+)').firstMatch(line);
    if (m != null && changes.containsKey(m.group(1))) {
      final value = changes[m.group(1)];
      if (value != null) out.add('// @${m.group(1)} $value');
    } else {
      out.add(line);
    }
  }
  return out.join('\n');
}

void main() {
  group('说明信息', () {
    test('全部的项都读出来', () {
      final r = parseSourceMeta(_full);
      expect(r.errors, isEmpty);
      expect(r.warnings, isEmpty);
      final m = r.meta!;
      expect(m.id, 'com.example.demo');
      expect(m.name, '示例数据源');
      expect(m.version.text, '1.0.0');
      expect(m.protocol, 1);
      expect(m.author, '某某');
      expect(m.description, '返回虚构房源，用于演示协议');
      expect(m.cities, ['310000', '110000']);
      expect(m.domains, ['example.com', 'api.example.com']);
      expect(m.matches.map((p) => p.pattern), [
        'https://example.com/listing/*',
        'https://m.example.com/l/*.html',
      ]);
      expect(m.login, SourceLogin.none);
      expect(m.intervalMs, 1500);
      expect(m.updateUrl.toString(), 'https://example.com/sources/demo.js');
      expect(m.coversCity('310000'), isTrue);
      expect(m.coversCity('440100'), isFalse);
    });

    test('只写必填的项，其余取默认', () {
      final r = parseSourceMeta(
        _with({
          'author': null,
          'description': null,
          'match': null,
          'interval': null,
          'updateUrl': null,
        }),
      );
      final m = r.meta!;
      expect(m.author, isNull);
      expect(m.matches, isEmpty);
      expect(m.intervalMs, defaultSourceIntervalMs);
      expect(m.updateUrl, isNull);
    });

    test('文件带 BOM、用 CRLF 换行、前面有别的注释也能读', () {
      final text = '\uFEFF// 版权说明\r\n\r\n${_full.replaceAll('\n', '\r\n')}';
      expect(parseSourceMeta(text).ok, isTrue);
    });

    test('城市写 * 表示不限', () {
      final m = parseSourceMeta(_with({'cities': '*'})).meta!;
      expect(m.allCities, isTrue);
      expect(m.coversCity('440100'), isTrue);
      expect(m.toJson()['cities'], ['*']);
    });

    test('缺少必填的项时逐条报出', () {
      final r = parseSourceMeta(
        _with({'id': null, 'domains': null, 'login': null}),
      );
      expect(r.meta, isNull);
      expect(r.errors, hasLength(3));
      expect(r.errors.join(), allOf(contains('@id'), contains('@domains')));
    });

    test('没有说明信息或没有结束标记', () {
      expect(parseSourceMeta('jujian.register({});').ok, isFalse);
      expect(
        parseSourceMeta('const a = 1;\n$_full').errors.single,
        contains('文件开头'),
      );
      expect(
        parseSourceMeta(_full.replaceAll('// ==/JujianSource==', ''))
            .errors
            .single,
        contains('结束'),
      );
    });

    test('各项的写法不合格', () {
      for (final change in <Map<String, String?>>[
        {'id': 'Demo'},
        {'id': '../evil'},
        {'version': '1.0'},
        {'protocol': 'one'},
        {'protocol': '2'},
        {'cities': '3100'},
        {'cities': '*, 310000'},
        {'domains': 'https://example.com'},
        {'domains': '*.example.com'},
        {'domains': 'localhost'},
        {'domains': '127.0.0.1'},
        {'match': 'https://*.example.com/a'},
        {'match': 'ftp://example.com/a'},
        {'login': 'yes'},
        {'interval': 'fast'},
        {'updateUrl': 'file:///c:/demo.js'},
        {'name': 'x' * 101},
      ]) {
        final r = parseSourceMeta(_with(change));
        expect(r.meta, isNull, reason: '$change');
        expect(r.errors, isNotEmpty, reason: '$change');
      }
    });

    test('同一项写两次算错误，不认识的项只提醒', () {
      final twice = _full.replaceFirst(
        '// @login       none',
        '// @login none\n// @login required',
      );
      expect(parseSourceMeta(twice).errors.single, contains('@login'));
      final unknown = _full.replaceFirst(
        '// @login       none',
        '// @login none\n// @grant everything',
      );
      final r = parseSourceMeta(unknown);
      expect(r.ok, isTrue);
      expect(r.warnings.single, contains('@grant'));
    });

    test('间隔小于下限时按下限执行并提醒', () {
      final r = parseSourceMeta(_with({'interval': '50'}));
      expect(r.meta!.intervalMs, minSourceIntervalMs);
      expect(r.warnings, hasLength(1));
    });

    test('超过大小上限的脚本不解析', () {
      final r = parseSourceMeta('$_full// ${'x' * sourceScriptLimit}');
      expect(r.ok, isFalse);
    });
  });

  group('版本号', () {
    SourceVersion v(String s) => SourceVersion.parse(s)!;

    test('按语义化版本比较新旧', () {
      expect(v('1.2.10').compareTo(v('1.2.9')), greaterThan(0));
      expect(v('2.0.0').compareTo(v('1.99.99')), greaterThan(0));
      expect(v('1.0.0').compareTo(v('1.0.0-beta.2')), greaterThan(0));
      expect(v('1.0.0-beta.10').compareTo(v('1.0.0-beta.2')), greaterThan(0));
      expect(v('1.0.0-beta').compareTo(v('1.0.0-alpha.1')), greaterThan(0));
      expect(v('1.0.0+build5'), v('1.0.0'));
    });

    test('写法不合格的返回空', () {
      for (final s in ['1', '1.0', 'v1.0.0', '1.0.0-', '1.0.0-a..b', '']) {
        expect(SourceVersion.parse(s), isNull, reason: s);
      }
    });
  });

  group('域名限制', () {
    const domains = ['example.com', 'api.other.cn'];

    test('声明的域名和它的子域名可以访问', () {
      expect(hostAllowed('example.com', domains), isTrue);
      expect(hostAllowed('IMG.Example.com.', domains), isTrue);
      expect(hostAllowed('a.b.example.com', domains), isTrue);
      expect(hostAllowed('api.other.cn', domains), isTrue);
    });

    test('其他主机不能访问', () {
      expect(hostAllowed('notexample.com', domains), isFalse);
      expect(hostAllowed('example.com.evil.net', domains), isFalse);
      expect(hostAllowed('other.cn', domains), isFalse);
      expect(hostAllowed('', domains), isFalse);
    });

    test('只允许 http 和 https，不带用户名密码', () {
      expect(urlAllowed(Uri.parse('https://example.com/a'), domains), isTrue);
      expect(urlAllowed(Uri.parse('http://x.example.com'), domains), isTrue);
      expect(urlAllowed(Uri.parse('file:///etc/passwd'), domains), isFalse);
      expect(urlAllowed(Uri.parse('ftp://example.com/a'), domains), isFalse);
      expect(
        urlAllowed(Uri.parse('https://example.com@evil.net/'), domains),
        isFalse,
      );
      expect(
        urlAllowed(Uri.parse('https://u:p@example.com/'), domains),
        isFalse,
      );
    });
  });

  group('链接模式', () {
    test('* 匹配任意一段字符', () {
      final p = UrlPattern.parse('https://example.com/listing/*')!;
      expect(p.matches('https://example.com/listing/123456'), isTrue);
      expect(p.matches('https://EXAMPLE.com/listing/1?from=share#top'), isTrue);
      expect(p.matches(' https://example.com/listing/ '), isTrue);
      expect(p.matches('https://example.com/Listing/1'), isFalse);
      expect(p.matches('https://example.com/other/1'), isFalse);
      expect(p.matches('http://example.com/listing/1'), isFalse);
      expect(p.matches('https://m.example.com/listing/1'), isFalse);
      expect(p.matches('https://example.com.evil.net/listing/1'), isFalse);
      expect(
        p.matches('https://evil.net/https://example.com/listing/1'),
        isFalse,
      );
      expect(p.matches('不是链接'), isFalse);
    });

    test('* 可以在中间，其余字符按原样比较', () {
      final p = UrlPattern.parse('https://m.example.com/l/*.html')!;
      expect(p.matches('https://m.example.com/l/123.html'), isTrue);
      expect(p.matches('https://m.example.com/l/123xhtml'), isFalse);
    });

    test('只写到主机名的模式匹配首页', () {
      final p = UrlPattern.parse('https://example.com')!;
      expect(p.matches('https://example.com'), isTrue);
      expect(p.matches('https://example.com/'), isTrue);
      expect(p.matches('https://example.com/a'), isFalse);
    });
  });
}
