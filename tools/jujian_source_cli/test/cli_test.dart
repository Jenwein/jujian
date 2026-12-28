import 'dart:convert';
import 'dart:io';

import 'package:jujian_source_cli/jujian_source_cli.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

final _root = p.normalize(p.join(Directory.current.path, '..', '..'));
final _demo = p.join(_root, 'sdk', 'examples', 'demo.js');

Future<(int, String, String)> cli(List<String> args) async {
  final out = StringBuffer(), err = StringBuffer();
  final code = await runCli(args, out: out, err: err);
  return (code, out.toString(), err.toString());
}

void main() {
  group('示例数据源', () {
    test('check：说明信息合格，全部函数都实现了', () async {
      final (code, out, err) = await cli(['check', _demo]);
      expect(code, 0, reason: err);
      expect(out, contains('示例数据源 1.0.0'));
      expect(out, contains('example.com'));
      expect(out, isNot(contains('没有实现')));
      expect(err, isNot(contains('提醒')));
    });

    test('capabilities：输出支持的搜索条件', () async {
      final (code, out, _) = await cli([
        'capabilities',
        _demo,
        '--city',
        '310000',
      ]);
      expect(code, 0);
      final c = jsonDecode(out) as Map;
      expect((c['filters'] as Map).keys, [
        'keyword',
        'district',
        'rent',
        'rental_type',
        'bedrooms',
      ]);
      expect(c['pageSize'], 5);
    });

    test('search：按条件筛选、排序、翻页，草稿没有被丢弃的字段', () async {
      final (code, out, err) = await cli([
        'search', _demo, '--city', '310000', '--rent-max', '7000', //
        '--sort', 'rent_asc',
      ]);
      expect(code, 0, reason: err);
      final r = jsonDecode(out) as Map;
      final items = (r['items'] as List).cast<Map<String, Object?>>();
      expect(r['total'], 4);
      expect(r['hasMore'], isFalse);
      expect(items.map((i) => (i['ref'] as Map)['itemId']), [
        '1004',
        '1006',
        '1002',
        '1001',
      ]);
      expect(items.every((i) => i['dropped'] == null), isTrue);
      final first = items.first['draft'] as Map;
      expect(first['rental_type'], 'shared_room');
      expect(first['room_area_sqm'], 18);
      expect((first['lease'] as Map)['monthly_rent'], 320000);
      expect((first['source'] as Map)['platform'], '示例数据源');
      expect(err, contains('日志：搜索'));
      expect(err, isNot(contains('丢弃')));

      final (_, page2, _) = await cli([
        'search', _demo, '--city', '310000', '--page', '2', //
      ]);
      final second = jsonDecode(page2) as Map;
      expect(second['total'], 6);
      expect(second['items'], hasLength(1));
    });

    test('search：--filter 传选项和关键词', () async {
      final (code, out, _) = await cli([
        'search', _demo, '--city', '310000', '--filter', 'bedrooms=3', //
        '--filter', 'district=310115', '--keyword', '电梯',
      ]);
      expect(code, 0);
      final items = (jsonDecode(out) as Map)['items'] as List;
      expect(((items.single as Map)['ref'] as Map)['itemId'], '1003');
    });

    test('search：数据源不支持的条件和选项说清楚', () async {
      var (code, _, err) = await cli([
        'search', _demo, '--city', '310000', '--filter', 'area=50-', //
      ]);
      expect(code, 1);
      expect(err, contains('不支持搜索条件 area'));
      (code, _, err) = await cli([
        'search', _demo, '--city', '310000', '--filter', 'bedrooms=9', //
      ]);
      expect(code, 1);
      expect(err, contains('没有“9”这个选项'));
    });

    test('detail：按编号或链接读出完整的草稿', () async {
      final (code, out, err) = await cli(['detail', _demo, '1001']);
      expect(code, 0, reason: err);
      final d = jsonDecode(out) as Map;
      final draft = d['draft'] as Map;
      expect(d['dropped'], isNull);
      expect(draft['facilities'], ['ac', 'washer', 'fridge']);
      expect(draft['orientation'], 's');
      expect(draft['floor'], 5);
      expect(draft['elevator'], isFalse);
      expect((draft['lease'] as Map)['deposit_amount'], 650000);
      expect(draft['images'], hasLength(3));
      expect(
        (draft['source'] as Map)['raw_payload'],
        isA<Map<String, Object?>>(),
      );
      expect(d['publisher'], {
        'name': '张先生',
        'role': 'agent',
        'company': '明月路门店',
      });

      final (_, byUrl, _) = await cli([
        'detail', _demo, 'https://example.com/listing/2002', //
      ]);
      expect(
        ((jsonDecode(byUrl) as Map)['draft'] as Map)['title'],
        contains('学院路'),
      );
    });

    test('detail：下架的房源报 NOT_FOUND', () async {
      final (code, _, err) = await cli(['detail', _demo, '1005']);
      expect(code, 1);
      expect(err, contains('NOT_FOUND'));
    });

    test('resolve：解析链接；不符合 @match 的链接给出提醒', () async {
      var (code, out, err) = await cli([
        'resolve', _demo, 'https://example.com/listing/1003', //
      ]);
      expect(code, 0, reason: err);
      expect(((jsonDecode(out) as Map)['ref'] as Map)['itemId'], '1003');
      expect(err, isNot(contains('@match')));
      (code, out, err) = await cli([
        'resolve',
        _demo,
        'https://example.com/other',
      ]);
      expect(code, 0);
      expect(out, contains('认不出'));
      expect(err, contains('@match'));
    });

    test('availability：在租、已下架、不知道', () async {
      expect(
        (await cli(['availability', _demo, '1001'])).$2.trim(),
        'available',
      );
      expect((await cli(['availability', _demo, '1005'])).$2.trim(), 'gone');
      expect((await cli(['availability', _demo, '9999'])).$2.trim(), 'unknown');
    });
  });

  group('用法', () {
    test('不带参数或写错时输出用法并返回 64', () async {
      expect((await cli([])).$1, 64);
      expect((await cli(['help'])).$1, 0);
      expect((await cli(['explode', _demo])).$1, 64);
      expect((await cli(['check'])).$3, contains('缺少脚本文件'));
      expect((await cli(['check', 'nope.js'])).$3, contains('找不到'));
      expect((await cli(['search', _demo])).$3, contains('--city'));
      expect((await cli(['detail', _demo])).$3, contains('缺少房源链接或编号'));
    });

    test('说明信息不合格时逐条列出', () async {
      final dir = Directory.systemTemp.createTempSync('jujian_cli');
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = File(p.join(dir.path, 'bad.js'))
        ..writeAsStringSync(
          '// ==JujianSource==\n// @id bad\n// ==/JujianSource==\n',
        );
      final (code, _, err) = await cli(['check', file.path]);
      expect(code, 1);
      expect(err, contains('@name'));
      expect(err, contains('@id'));
    });
  });

  test('sdk 里的类型定义和生成器的输出一致', () async {
    final file = File(p.join(_root, 'sdk', 'jujian-source.d.ts'));
    expect(
      file.readAsStringSync().replaceAll('\r\n', '\n'),
      buildTypeDefinitions(),
      reason:
          '运行 dart run tools/jujian_source_cli/bin/jujian_source.dart types '
          '> sdk/jujian-source.d.ts 重新生成',
    );
    expect((await cli(['types'])).$2, buildTypeDefinitions());
  });
}
