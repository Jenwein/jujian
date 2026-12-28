import 'dart:io';

import 'package:jujian_source_runtime/jujian_source_runtime.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import 'support.dart';

String script({
  String id = 'com.example.demo',
  String version = '1.0.0',
  String domains = 'example.com',
  String extra = '',
}) =>
    '''
// ==JujianSource==
// @id $id
// @name 示例
// @version $version
// @protocol 1
// @cities *
// @domains $domains
// @login none
$extra
// ==/JujianSource==
jujian.register({});
''';

void main() {
  late Directory dir;
  late SourceRegistry registry;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('jujian_sources');
    registry = SourceRegistry(Directory(p.join(dir.path, 'sources')));
  });
  tearDown(() => dir.deleteSync(recursive: true));

  test('导入后能列出来，默认启用，记下从哪里导入', () {
    expect(registry.list(), isEmpty);
    final s = registry.install(script(), origin: r'C:\demo.js');
    expect(s.enabled, isTrue);
    expect(s.origin, r'C:\demo.js');
    expect(registry.list().single.meta.id, 'com.example.demo');
    expect(registry.find('com.example.demo')!.script, script());
    expect(registry.find('com.other'), isNull);
  });

  test('说明信息不合格的脚本不能导入', () {
    expect(
      () => registry.install('jujian.register({})'),
      throwsA(isA<SourceRejected>()),
    );
    expect(registry.list(), isEmpty);
  });

  test('预览：新导入、更新、域名的增减', () {
    final fresh = registry.preview(script());
    expect(fresh.isUpdate, isFalse);
    expect(fresh.addedDomains, ['example.com']);
    registry.install(script());
    final update = registry.preview(
      script(version: '1.1.0', domains: 'example.com, cdn.example.net'),
    );
    expect(update.isUpdate, isTrue);
    expect(update.versionChange, greaterThan(0));
    expect(update.addedDomains, ['cdn.example.net']);
    expect(update.removedDomains, isEmpty);
    expect(
      registry.preview(script(version: '0.9.0')).versionChange,
      lessThan(0),
    );
    final narrowed = registry.preview(script(domains: 'other.com'));
    expect(narrowed.removedDomains, ['example.com']);
  });

  test('更新时保留启用状态、存储和登录状态', () {
    registry.install(script());
    registry.setEnabled('com.example.demo', false);
    final data = registry.dataDirectory('com.example.demo');
    File(p.join(data.path, 'storage.json')).writeAsStringSync('{"k":"1"}');
    final updated = registry.install(script(version: '2.0.0'));
    expect(updated.enabled, isFalse);
    expect(updated.meta.version.text, '2.0.0');
    expect(File(p.join(data.path, 'storage.json')).existsSync(), isTrue);
  });

  test('启用停用和删除', () {
    registry.install(script());
    registry.install(script(id: 'com.example.other'));
    registry.setEnabled('com.example.demo', false);
    expect(registry.find('com.example.demo')!.enabled, isFalse);
    registry.remove('com.example.demo');
    expect(registry.list().single.meta.id, 'com.example.other');
    registry.remove('../sources');
    expect(registry.list(), hasLength(1));
  });

  test('目录名和脚本标识对不上的不认', () {
    final odd = Directory(p.join(registry.directory.path, 'com.fake'))
      ..createSync(recursive: true);
    File(p.join(odd.path, 'source.js')).writeAsStringSync(script());
    expect(registry.list(), isEmpty);
  });

  group('下载和检查更新', () {
    const url = 'https://example.com/demo.js';

    test('有新版本时给出预览，没有时返回空', () async {
      registry.install(script(extra: '// @updateUrl $url'));
      final newer = FakeHttp({url: script(version: '1.2.0')});
      final preview = await checkSourceUpdate(
        registry,
        'com.example.demo',
        newer,
      );
      expect(preview!.meta.version.text, '1.2.0');
      final same = FakeHttp({url: script()});
      expect(
        await checkSourceUpdate(registry, 'com.example.demo', same),
        isNull,
      );
    });

    test('没有写 @updateUrl 的不检查', () async {
      registry.install(script());
      final http = FakeHttp();
      expect(
        await checkSourceUpdate(registry, 'com.example.demo', http),
        isNull,
      );
      expect(http.calls, isEmpty);
    });

    test('下载到别的数据源、下载失败、网址不对', () async {
      registry.install(script(extra: '// @updateUrl $url'));
      await expectLater(
        checkSourceUpdate(
          registry,
          'com.example.demo',
          FakeHttp({url: script(id: 'com.evil.x', version: '9.0.0')}),
        ),
        throwsA(isA<SourceRejected>()),
      );
      await expectLater(
        checkSourceUpdate(registry, 'com.example.demo', FakeHttp({url: 404})),
        throwsA(isA<SourceException>()),
      );
      await expectLater(
        downloadSourceScript(Uri.parse('file:///c:/a.js'), FakeHttp()),
        throwsA(isA<SourceException>()),
      );
    });
  });

  test('登录状态保存在文件里，重新打开还在，清除后没有', () {
    final file = File(p.join(dir.path, 'x', 'cookies.json'));
    final url = Uri.parse('https://www.example.com/account/login?next=1');
    FileCookieStore(file)
      ..save(url, ['sid=1; Path=/', 'tmp=2'])
      ..save(url, ['sid=3; Path=/']);
    final again = FileCookieStore(file);
    expect(again.cookieHeader(Uri.parse('https://www.example.com/a')), 'sid=3');
    expect(
      again.cookieHeader(Uri.parse('https://www.example.com/account/x')),
      'tmp=2; sid=3',
    );
    again.clear();
    expect(FileCookieStore(file).cookieHeader(url), isNull);
  });
}
