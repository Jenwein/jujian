import 'dart:convert';

import 'package:jujian_core/jujian_core.dart';
import 'package:test/test.dart';

import 'fixtures.dart';

const _sample = '''
{
  "jujian_format": 1,
  "listings": [
    {
      "title": "某某小区 两室一厅 朝南",
      "rental_type": "whole",
      "landlord_type": "agent",
      "community": { "name": "某某小区", "district_name": "浦东新区" },
      "bedrooms": 2,
      "living_rooms": 1,
      "bathrooms": 1,
      "area_sqm": 78,
      "floor": 5,
      "total_floors": 6,
      "elevator": false,
      "orientation": "s",
      "facilities": ["ac", "washer", "fridge"],
      "lease": {
        "available_from": "2027-01-10",
        "monthly_rent": 650000,
        "deposit_amount": 650000,
        "pay_cycle_months": 3,
        "agent_fee": 325000
      },
      "source": {
        "platform": "示例平台",
        "url": "https://example.com/listing/123",
        "captured_at": "2026-12-21T08:00:00Z",
        "raw_text": "原文……"
      }
    }
  ]
}
''';

void main() {
  group('草稿规范化', () {
    test('设计文档里的示例可以完整读入', () {
      final d = parseExchangeJson(_sample).single;
      expect(d.warnings, isEmpty);
      expect(d.title, '某某小区 两室一厅 朝南');
      expect(d.listing['area_sqm'], 78.0);
      expect(d.listing['elevator'], false);
      expect(d.listing['facilities'], ['ac', 'washer', 'fridge']);
      expect(d.lease['monthly_rent'], 650000);
      expect(d.lease['available_from'], '2027-01-10');
      expect(d.community, {'name': '某某小区', 'district_name': '浦东新区'});
      expect(d.source!['captured_at'], '2026-12-21T08:00:00.000Z');
    });

    test('中文说法换成标准取值，文字去掉首尾空白', () {
      final d = normalizeDraft({
        'title': '  朝南两居  ',
        'orientation': '南北通透',
        'rental_type': '整租',
        'facilities': '空调；洗衣机、fridge',
        'elevator': '有',
        'bedrooms': '两',
        'tags': '近地铁, 安静',
        'lease': {'available_from': '2027/1/5', 'pets_allowed': '否'},
      });
      expect(d.warnings, isEmpty);
      expect(d.listing['title'], '朝南两居');
      expect(d.listing['orientation'], 'ns');
      expect(d.listing['rental_type'], 'whole');
      expect(d.listing['facilities'], ['ac', 'washer', 'fridge']);
      expect(d.listing['elevator'], true);
      expect(d.listing['bedrooms'], 2);
      expect(d.listing['tags'], ['近地铁', '安静']);
      expect(d.lease['available_from'], '2027-01-05');
      expect(d.lease['pets_allowed'], false);
    });

    test('无法识别的内容留空并给出提示', () {
      final d = normalizeDraft({
        'orientation': '朝着太阳',
        'floor': '高层',
        'no_such_field': 1,
        'monthly_rent': 650000,
        'condition_rating': 9,
        'lease': {'monthly_rent': -5, 'available_from': '明年'},
      });
      expect(d.listing.keys, ['title']);
      expect(d.lease, isEmpty);
      expect(d.warnings, hasLength(7));
      expect(d.warnings, contains('不认识的字段 no_such_field，已忽略'));
      expect(d.warnings, contains('不认识的字段 monthly_rent，已忽略'));
      expect(d.title, '未命名房源');
    });

    test('没有标题时用小区和户型生成', () {
      expect(
        normalizeDraft({
          'community': {'name': '甲小区'},
          'bedrooms': 2,
        }).title,
        '甲小区 2 室',
      );
    });

    test('过长的文字被截断', () {
      final d = normalizeDraft({'title': 'a' * 500, 'notes': 'b' * 9000});
      expect((d.listing['title'] as String).length, 200);
      expect((d.listing['notes'] as String).length, 5000);
    });

    test('草稿里的字段都能建成房源和租赁条款', () {
      final d = parseExchangeJson(_sample).single;
      expect(() => listing('x', d.listing), returnsNormally);
      expect(() => lease('x', d.lease), returnsNormally);
    });
  });

  group('JSON 文件', () {
    test('格式不对时给出明确的原因', () {
      expect(() => parseExchangeJson('不是 JSON'), throwsFormatException);
      expect(
        () => parseExchangeJson('{"listings": []}'),
        throwsFormatException,
      );
      expect(
        () => parseExchangeJson('{"jujian_format": 2, "listings": []}'),
        throwsFormatException,
      );
      expect(
        () => parseExchangeJson('{"jujian_format": 1}'),
        throwsFormatException,
      );
    });

    test('导出再读入，内容不变', () {
      final d = parseExchangeJson(_sample).single;
      final b = ListingBundle(
        listing: listing('x', d.listing),
        lease: lease('x', d.lease),
        community: community('c1', '某某小区', {'district_name': '浦东新区'}),
        sources: [
          SourceRecord(
            id: 's1',
            createdAt: t0,
            updatedAt: t0,
            listingId: 'x',
            origin: SourceOrigin.fileImport,
            platform: '示例平台',
            url: 'https://example.com/listing/123',
            capturedAt: DateTime.utc(2026, 12, 21, 8),
            rawText: '原文……',
          ),
        ],
      );
      final text = encodeExchangeJson([b]);
      expect((jsonDecode(text) as Map)['jujian_format'], 1);
      final back = parseExchangeJson(text).single;
      expect(back.warnings, isEmpty);
      expect(back.toExchange(), d.toExchange());
    });
  });

  group('CSV 文件', () {
    test('拆分单元格，支持引号、换行和转义', () {
      expect(parseCsv('a,b\r\n"x,1","he said ""hi"""\n\n"多\n行",z\n'), [
        ['a', 'b'],
        ['x,1', 'he said "hi"'],
        ['多\n行', 'z'],
      ]);
    });

    test('按字段名读入，租赁条款和小区用点号前缀', () {
      const csv =
          '\uFEFFtitle,rental_type,area_sqm,elevator,facilities,community.name,'
          'lease.monthly_rent,lease.pay_cycle_months,source.url\n'
          '朝南两居,whole,78.5,false,ac;washer,甲小区,650000,3,https://example.com/1\n'
          ',合租单间,,,,,,,\n';
      final drafts = parseExchangeCsv(csv);
      expect(drafts, hasLength(2));
      final d = drafts.first;
      expect(d.warnings, isEmpty);
      expect(d.listing['area_sqm'], 78.5);
      expect(d.listing['elevator'], false);
      expect(d.listing['facilities'], ['ac', 'washer']);
      expect(d.community!['name'], '甲小区');
      expect(d.lease, {'monthly_rent': 650000, 'pay_cycle_months': 3});
      expect(d.source!['url'], 'https://example.com/1');
      expect(drafts[1].listing['rental_type'], 'shared_room');
    });

    test('导出再读入，内容不变', () {
      final d = parseExchangeJson(_sample).single;
      final b = ListingBundle(
        listing: listing('x', {...d.listing, 'notes': '有"引号"，还有\n换行'}),
        lease: lease('x', {
          ...d.lease,
          'other_items': [
            {'name': '保洁', 'amount': 3000, 'cycle': 'monthly'},
          ],
        }),
        community: community('c1', '某某小区', {'district_name': '浦东新区'}),
      );
      final back = parseExchangeCsv(encodeExchangeCsv([b])).single;
      expect(back.warnings, isEmpty);
      expect(
        back.listing,
        b.listing.toJson()..removeWhere((k, v) => !back.listing.containsKey(k)),
      );
      expect(back.lease['other_items'], b.lease.toJson()['other_items']);
      expect(back.lease['monthly_rent'], 650000);
      expect(back.community, {'name': '某某小区', 'district_name': '浦东新区'});
    });
  });

  group('实体', () {
    test('每种实体写成 JSON 再读回，内容不变', () {
      final d = parseExchangeJson(_sample).single;
      final l = listing('x', d.listing);
      expect(EntityType.listing.decode(l.toJson()).toJson(), l.toJson());
      final le = lease('x', d.lease);
      expect(EntityType.lease.decode(le.toJson()).toJson(), le.toJson());
      final r = resident(
        'r1',
        destinations: const [
          Destination(name: '公司', mode: CommuteMode.cycling, maxMinutes: 40),
        ],
      );
      expect(EntityType.resident.decode(r.toJson()).toJson(), r.toJson());
      final p = project();
      expect(EntityType.project.decode(p.toJson()).toJson(), p.toJson());
    });

    test('淘汰必须带原因', () {
      expect(() => listing('x', {'status': 'rejected'}), throwsFormatException);
      expect(
        listing('x', {'status': 'rejected', 'reject_reason': '太吵'}).status,
        ListingStatus.rejected,
      );
    });

    test('取值不在允许范围内时报错', () {
      expect(() => listing('x', {'orientation': 'up'}), throwsFormatException);
      expect(
        () => listing('x', {'condition_rating': 6}),
        throwsFormatException,
      );
      expect(() => listing('x', {'bedrooms': 'two'}), throwsFormatException);
    });

    test('标识是按时间排序的 UUID v7', () {
      var now = DateTime.utc(2026, 12, 21);
      final gen = IdGenerator(clock: () => now);
      final a = gen.next();
      now = now.add(const Duration(milliseconds: 5));
      final b = gen.next();
      expect(
        a,
        matches(
          RegExp(
            r'^[0-9a-f]{8}-[0-9a-f]{4}-7[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
          ),
        ),
      );
      expect(a.compareTo(b), lessThan(0));
      final c = gen.next();
      expect(b.compareTo(c), lessThan(0), reason: '同一毫秒内也递增');
    });
  });
}
