import 'package:jujian_core/jujian_core.dart';
import 'package:test/test.dart';

import 'fixtures.dart';

/// 除月租以外的各项费用都确认没有，水电燃气单价已知。
const _allFees = <String, Object?>{
  'service_fee_monthly': 0,
  'property_fee_monthly': 0,
  'internet_fee_monthly': 0,
  'heating_fee_yearly': 0,
  'agent_fee': 0,
  'other_items': <Object?>[],
  'electricity_price': 0,
  'water_price': 0,
  'gas_price': 0,
};

void main() {
  final r = resident('r1');

  CriterionResult eval(
    Criterion c,
    ListingBundle b, {
    Resident? who,
    int residents = 1,
  }) {
    final cost = computeCost(
      lease: b.lease,
      project: project(),
      residentCount: residents,
    );
    return evaluateCriterion(c, who ?? r, b, cost);
  }

  test('还有费用未知时：没超出只算按已知信息满足，已经超出就是不满足', () {
    final lte = criterion('c1', 'r1', 'monthly_total', CriterionOp.lte, 900000);
    final partial = eval(
      lte,
      bundle('l1', leaseFields: {'monthly_rent': 650000}),
    );
    expect(partial.verdict, Verdict.satisfiedSoFar);
    expect(partial.actualText, '6500 元（不含 9 项）');
    expect(
      eval(lte, bundle('l1', leaseFields: {'monthly_rent': 950000})).verdict,
      Verdict.violated,
    );
    final complete = eval(
      lte,
      bundle('l1', leaseFields: {..._allFees, 'monthly_rent': 650000}),
    );
    expect(complete.verdict, Verdict.satisfied);
    expect(complete.actualText, '6500 元');

    // 已知的合计是下限：“不低于”达到了就是满足，没达到说不准。
    final gte = criterion('c2', 'r1', 'monthly_total', CriterionOp.gte, 600000);
    expect(
      eval(gte, bundle('l1', leaseFields: {'monthly_rent': 650000})).verdict,
      Verdict.satisfied,
    );
    expect(
      eval(gte, bundle('l1', leaseFields: {'monthly_rent': 500000})).verdict,
      Verdict.unknown,
    );
  });

  test('入住首付的条件同样区分费用是否完整', () {
    final c = criterion('c1', 'r1', 'move_in_cost', CriterionOp.lte, 3000000);
    const basis = {
      'monthly_rent': 650000,
      'deposit_amount': 650000,
      'pay_cycle_months': 3,
    };
    expect(
      eval(c, bundle('l1', leaseFields: basis)).verdict,
      Verdict.satisfiedSoFar,
    );
    expect(
      eval(c, bundle('l1', leaseFields: {..._allFees, ...basis})).verdict,
      Verdict.satisfied,
    );
    expect(
      eval(c, bundle('l1', leaseFields: {'monthly_rent': 650000})).verdict,
      Verdict.unknown,
    );
  });

  test('几条结论合在一起取最不确定的那一档', () {
    expect(combineVerdicts(const []), Verdict.satisfied);
    expect(
      combineVerdicts([Verdict.satisfied, Verdict.satisfiedSoFar]),
      Verdict.satisfiedSoFar,
    );
    expect(
      combineVerdicts([Verdict.satisfiedSoFar, Verdict.unknown]),
      Verdict.unknown,
    );
    expect(
      combineVerdicts([Verdict.unknown, Verdict.violated]),
      Verdict.violated,
    );
  });

  test('数值条件：满足、不满足、字段未知时无法判断', () {
    final c = criterion('c1', 'r1', 'area_sqm', CriterionOp.gte, 60);
    expect(
      eval(c, bundle('l1', fields: {'area_sqm': 78})).verdict,
      Verdict.satisfied,
    );
    expect(
      eval(c, bundle('l1', fields: {'area_sqm': 50})).verdict,
      Verdict.violated,
    );
    expect(eval(c, bundle('l1')).verdict, Verdict.unknown);
  });

  test('是否条件区分“否”和“未知”', () {
    final c = criterion('c1', 'r1', 'elevator', CriterionOp.eq, true);
    expect(
      eval(c, bundle('l1', fields: {'elevator': false})).verdict,
      Verdict.violated,
    );
    expect(eval(c, bundle('l1')).verdict, Verdict.unknown);
  });

  test('设施用包含来判断，租赁条款的字段也能判断', () {
    final c = criterion(
      'c1',
      'r1',
      'facilities',
      CriterionOp.contains,
      'washer',
    );
    expect(
      eval(
        c,
        bundle(
          'l1',
          fields: {
            'facilities': ['ac', 'washer'],
          },
        ),
      ).verdict,
      Verdict.satisfied,
    );
    expect(
      eval(c, bundle('l1', fields: {'facilities': <String>[]})).verdict,
      Verdict.violated,
    );
    final pets = criterion('c2', 'r1', 'pets_allowed', CriterionOp.eq, true);
    expect(
      eval(pets, bundle('l1', leaseFields: {'pets_allowed': true})).verdict,
      Verdict.satisfied,
    );
  });

  test('属于：取值在列表里才满足', () {
    final c = criterion('c1', 'r1', 'orientation', CriterionOp.inList, [
      's',
      'ns',
    ]);
    expect(
      eval(c, bundle('l1', fields: {'orientation': 'ns'})).verdict,
      Verdict.satisfied,
    );
    expect(
      eval(c, bundle('l1', fields: {'orientation': 'n'})).verdict,
      Verdict.violated,
    );
  });

  test('月均总成本：月租未知时无法判断，除非已知部分已经超出', () {
    final c = criterion('c1', 'r1', 'monthly_total', CriterionOp.lte, 500000);
    expect(
      eval(
        c,
        bundle('l1', leaseFields: {..._allFees, 'monthly_rent': 450000}),
      ).verdict,
      Verdict.satisfied,
    );
    expect(
      eval(c, bundle('l1', leaseFields: {'monthly_rent': 550000})).verdict,
      Verdict.violated,
    );
    expect(eval(c, bundle('l1')).verdict, Verdict.unknown);
    expect(
      eval(
        c,
        bundle('l1', leaseFields: {'service_fee_monthly': 600000}),
      ).verdict,
      Verdict.violated,
    );
  });

  test('通勤时长：每个目的地都要满足，缺一个则无法判断', () {
    final two = resident(
      'r1',
      destinations: const [
        Destination(name: '公司'),
        Destination(name: '学校'),
      ],
    );
    final c = criterion('c1', 'r1', 'commute_minutes', CriterionOp.lte, 45);
    CommuteResult cm(int index, int minutes) => CommuteResult(
      id: 'c$index',
      createdAt: t0,
      updatedAt: t0,
      listingId: 'l1',
      residentId: 'r1',
      destinationIndex: index,
      minutes: minutes,
    );
    expect(
      eval(c, bundle('l1', commutes: [cm(0, 30), cm(1, 40)]), who: two).verdict,
      Verdict.satisfied,
    );
    expect(
      eval(c, bundle('l1', commutes: [cm(0, 30)]), who: two).verdict,
      Verdict.unknown,
    );
    expect(
      eval(c, bundle('l1', commutes: [cm(1, 60)]), who: two).verdict,
      Verdict.violated,
    );
  });

  test('写法不成立的条件会被指出', () {
    expect(
      validateCriterion(
        criterion('c', 'r1', 'elevator', CriterionOp.lte, true),
      ),
      isNotNull,
    );
    expect(
      validateCriterion(
        criterion('c', 'r1', 'orientation', CriterionOp.eq, 'x'),
      ),
      isNotNull,
    );
    expect(
      validateCriterion(criterion('c', 'r1', 'no_such', CriterionOp.eq, 1)),
      isNotNull,
    );
    expect(
      validateCriterion(criterion('c', 'r1', 'bedrooms', CriterionOp.gte, 2)),
      isNull,
    );
  });

  test('硬性条件汇总和偏好加权得分', () {
    final b = bundle(
      'l1',
      fields: {'area_sqm': 78, 'elevator': false},
      leaseFields: {'monthly_rent': 450000},
    );
    final cost = computeCost(
      lease: b.lease,
      project: project(),
      residentCount: 1,
    );
    final check = checkResident(
      r,
      [
        criterion('h1', 'r1', 'area_sqm', CriterionOp.gte, 60),
        criterion('h2', 'r1', 'orientation', CriterionOp.eq, 's'),
        criterion(
          's1',
          'r1',
          'elevator',
          CriterionOp.eq,
          true,
          kind: CriterionKind.soft,
          weight: 5,
        ),
        criterion(
          's2',
          'r1',
          'monthly_total',
          CriterionOp.lte,
          500000,
          kind: CriterionKind.soft,
          weight: 3,
        ),
        criterion(
          's3',
          'r1',
          'pets_allowed',
          CriterionOp.eq,
          true,
          kind: CriterionKind.soft,
          weight: 2,
        ),
        criterion('x', 'other', 'area_sqm', CriterionOp.gte, 200),
      ],
      b,
      cost,
    );
    expect(check.hard, hasLength(2));
    expect(check.hardVerdict, Verdict.unknown);
    expect(check.softScore, closeTo(0.3, 1e-9));
    expect(check.softUnknownCount, 1);
    expect(describeCriterion(check.hard.first.criterion), '整套面积 不低于 60 平方米');
  });
}
