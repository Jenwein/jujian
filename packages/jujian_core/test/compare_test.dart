import 'package:jujian_core/jujian_core.dart';
import 'package:test/test.dart';

import 'fixtures.dart';

void main() {
  final ctx = ProjectContext(
    project: project(),
    residents: [
      resident('r1', name: '小明'),
      resident('r2', name: '小红'),
    ],
    criteria: [
      criterion('h1', 'r1', 'monthly_total', CriterionOp.lte, 700000),
      criterion(
        's1',
        'r2',
        'elevator',
        CriterionOp.eq,
        true,
        kind: CriterionKind.soft,
        weight: 4,
      ),
    ],
  );
  final a = evaluateListing(
    bundle(
      'a',
      fields: {'rental_type': 'whole', 'area_sqm': 78, 'elevator': true},
      leaseFields: {'monthly_rent': 650000},
      community: community('c1', '甲小区', {'user_rating': 4}),
      commutes: [commute('a', 'r1', 50), commute('a', 'r2', 20)],
      risks: [risk('a', 'noise', RiskState.problem)],
    ),
    ctx,
  );
  final b = evaluateListing(
    bundle(
      'b',
      fields: {'rental_type': 'whole', 'area_sqm': 78, 'elevator': false},
      leaseFields: {'monthly_rent': 750000},
      commutes: [commute('b', 'r1', 30)],
    ),
    ctx,
  );

  test('对比只接受两到五套房源', () {
    expect(() => compareListings([a]), throwsArgumentError);
    expect(() => compareListings([a, b, a, b, a, b]), throwsArgumentError);
  });

  test('表格按区块分组，标出差异、未知和不满足', () {
    final c = compareListings([a, b]);
    expect(c.sections.map((s) => s.key), [
      'hard',
      'cost',
      'commute',
      'house',
      'community',
      'risk',
    ]);
    final hard = c.sections.first.rows.single;
    expect(hard.label, '小明：月均总成本 不超过 7000 元');
    expect(hard.cells[0].bad, isFalse);
    expect(hard.cells[1].bad, isTrue);

    CompareRow row(String section, String label) => c.sections
        .firstWhere((s) => s.key == section)
        .rows
        .firstWhere((r) => r.label == label);
    expect(row('house', '整套面积').differs, isFalse);
    expect(row('house', '电梯').differs, isTrue);
    expect(row('commute', '小红 → 公司').cells[1].unknown, isTrue);
    expect(row('community', '小区').cells[1].unknown, isTrue);
    expect(row('risk', '噪音、是否临街、隔音').cells[0].bad, isTrue);
    final monthly = row('cost', '月均总成本').cells[0];
    expect(monthly.text, '6500 元');
    expect(monthly.note, '不含 ${monthly.details.length} 项');
    expect(monthly.details, contains('电费（电价未知）'));
    final moveIn = row('cost', '入住首付').cells[0];
    expect(moveIn.unknown, isTrue, reason: '押金和付款周期未知时不写成 0 元');
    expect(moveIn.text, '未知');
    expect(moveIn.note, '还不知道押金、付款周期，无法计算');
    expect(hard.cells[0].caution, isTrue, reason: '还有费用未知时只是按已知信息满足');
    expect(hard.cells[0].text, '按已知信息满足');
    expect(
      c.sections.firstWhere((s) => s.key == 'house').rows.map((r) => r.label),
      isNot(contains('室友人数')),
      reason: '都是整租时不出现合租的行',
    );
  });

  test('差异只看已知的取值：一边未知不算差异', () {
    final c = compareListings([a, b]);
    CompareRow row(String section, String label) => c.sections
        .firstWhere((s) => s.key == section)
        .rows
        .firstWhere((r) => r.label == label);
    expect(row('commute', '小明 → 公司').differs, isTrue);
    expect(row('commute', '小红 → 公司').differs, isFalse);
    expect(row('community', '小区').differs, isFalse);
    expect(row('risk', '噪音、是否临街、隔音').differs, isFalse);
    expect(row('cost', '月租').differs, isTrue);
    expect(row('cost', '入住首付').differs, isFalse);
    expect(
      CompareRow('x', [
        const CompareCell('甲'),
        CompareCell.unknown(),
        CompareCell.notApplicable(),
        CompareCell('甲'),
      ]).differs,
      isFalse,
    );
    expect(
      CompareRow('x', [
        const CompareCell('甲'),
        CompareCell.unknown(),
        CompareCell('乙'),
      ]).differs,
      isTrue,
    );
  });

  test('分维度结论各自排序，未知的排在最后', () {
    final c = compareListings([a, b]);
    DimensionResult dim(String key, [String? who]) =>
        c.conclusions.firstWhere((d) => d.key == key && d.residentName == who);
    expect(dim('commute', '小明').entries.map((e) => e.listingId), ['b', 'a']);
    final red = dim('commute', '小红').entries;
    expect(red.first.listingId, 'a');
    expect(red.last.rank, isNull);
    expect(dim('cost').entries.map((e) => e.listingId), ['a', 'b']);
    expect(dim('cost').entries.first.detail, contains('入住首付 未知'));
    expect(dim('risk').entries.map((e) => e.listingId), ['b', 'a']);
    expect(dim('house').ranked, isFalse);
    final comm = dim('community');
    expect(comm.ranked, isTrue);
    expect(comm.entries.first.listingId, 'a');
    expect(comm.entries.last.rank, isNull);
  });

  test('只有设置了偏好的居住者有加权排名', () {
    final c = compareListings([a, b]);
    expect(c.weighted.single.residentName, '小红');
    expect(c.weighted.single.entries.map((e) => e.listingId), ['a', 'b']);
    expect(c.weighted.single.entries.first.detail, '得分 100%');
  });

  test('排序并列时名次相同', () {
    final c = compareListings([a, a, b]);
    final cost = c.conclusions.firstWhere((d) => d.key == 'cost');
    expect(cost.entries.map((e) => e.rank), [1, 1, 3]);
  });
}
