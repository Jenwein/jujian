import 'package:jujian_core/jujian_core.dart';
import 'package:test/test.dart';

import 'fixtures.dart';

void main() {
  group('月均总成本', () {
    test('各项费用按周期折算到每月', () {
      final cost = computeCost(
        project: project(),
        residentCount: 2,
        lease: lease('l1', {
          'monthly_rent': 650000,
          'service_fee_monthly': 10000,
          'property_fee_monthly': 20000,
          'internet_fee_monthly': 5000,
          'heating_fee_yearly': 240000,
          'agent_fee': 325000,
          'electricity_price': 60,
          'water_price': 500,
          'gas_price': 300,
          'other_items': [
            {'name': '保洁', 'amount': 3000, 'cycle': 'monthly'},
            {'name': '车位', 'amount': 120000, 'cycle': 'yearly'},
            {'name': '门禁卡', 'amount': 6000, 'cycle': 'once'},
          ],
        }),
      ).monthlyTotal;
      // 650000+10000+20000+5000 + 240000/12 + 325000/12 + 3000 + 120000/12
      // + 6000/12 + 电 60*100*2 + 水 500*3*2 + 燃气 300*8*2
      expect(
        cost.total,
        650000 +
            10000 +
            20000 +
            5000 +
            20000 +
            27083 +
            3000 +
            10000 +
            500 +
            12000 +
            3000 +
            4800,
      );
      expect(cost.excluded, isEmpty);
      expect(cost.excludedText, isNull);
      expect(cost.hasBasis, isTrue);
    });

    test('一次性费用按项目的预期租期摊销', () {
      final cost = computeCost(
        project: project(leaseMonths: 6),
        residentCount: 1,
        lease: lease('l1', {'monthly_rent': 300000, 'agent_fee': 300000}),
      ).monthlyTotal;
      expect(cost.lines.firstWhere((l) => l.label == '中介费').amount, 50000);
    });

    test('未知的项目不计入，并列入“不含”清单', () {
      final cost = computeCost(
        project: project(),
        residentCount: 1,
        lease: lease('l1', {'monthly_rent': 300000, 'electricity_price': 60}),
      ).monthlyTotal;
      expect(cost.total, 300000 + 6000);
      expect(cost.excluded, contains('水费（水价未知）'));
      expect(cost.excluded, contains('服务费或管理费（未知）'));
      expect(cost.excluded, contains('其他费用（未知）'));
      expect(cost.excluded, isNot(contains('电费（电价未知）')));
      expect(cost.excludedText, startsWith('不含'));
    });

    test('填 0 表示没有这项费用，不算未知', () {
      final cost = computeCost(
        project: project(),
        residentCount: 1,
        lease: lease('l1', {
          'monthly_rent': 300000,
          'agent_fee': 0,
          'other_items': <Object?>[],
        }),
      ).monthlyTotal;
      expect(cost.excluded, isNot(contains('中介费（未知）')));
      expect(cost.excluded, isNot(contains('其他费用（未知）')));
    });

    test('月租未知时仍给出合计，但标明没有依据', () {
      final cost = computeCost(
        project: project(),
        residentCount: 1,
        lease: lease('l1', {'property_fee_monthly': 20000}),
      ).monthlyTotal;
      expect(cost.total, 20000);
      expect(cost.hasBasis, isFalse);
      expect(cost.excluded.first, '月租（未知）');
    });

    test('项目没有居住者时不估算水电燃气', () {
      final cost = computeCost(
        project: project(),
        residentCount: 0,
        lease: lease('l1', {'monthly_rent': 300000, 'electricity_price': 60}),
      ).monthlyTotal;
      expect(cost.total, 300000);
      expect(cost.excluded, contains('水电燃气（项目里还没有居住者）'));
    });

    test('押金不计入月均总成本', () {
      final cost = computeCost(
        project: project(),
        residentCount: 1,
        lease: lease('l1', {'monthly_rent': 300000, 'deposit_amount': 300000}),
      ).monthlyTotal;
      expect(cost.lines.map((l) => l.label), isNot(contains('押金')));
    });
  });

  group('入住首付', () {
    test('押金、首期租金和随租金预付的每月费用、一次性费用相加', () {
      final cost = computeCost(
        project: project(),
        residentCount: 1,
        lease: lease('l1', {
          'monthly_rent': 650000,
          'deposit_amount': 650000,
          'pay_cycle_months': 3,
          'agent_fee': 325000,
          'service_fee_monthly': 10000,
          'property_fee_monthly': 0,
          'internet_fee_monthly': 0,
          'other_items': [
            {'name': '门禁卡', 'amount': 6000, 'cycle': 'once'},
          ],
        }),
      ).moveInCost;
      expect(cost.total, 650000 + 650000 * 3 + 10000 * 3 + 325000 + 6000);
      expect(cost.excluded, isEmpty);
      expect(cost.hasBasis, isTrue);
    });

    test('付款周期未知时首期租金列入“不含”', () {
      final cost = computeCost(
        project: project(),
        residentCount: 1,
        lease: lease('l1', {'monthly_rent': 650000, 'deposit_amount': 650000}),
      ).moveInCost;
      expect(cost.total, 650000);
      expect(cost.excluded, contains('首期租金（付款周期未知）'));
      expect(cost.hasBasis, isFalse);
      expect(cost.missingBasis, ['付款周期']);
      expect(cost.unknownReason, '还不知道付款周期，无法计算');
      expect(cost.briefText, '未知');
    });

    test('日付时首期按一天算', () {
      final cost = computeCost(
        project: project(),
        residentCount: 1,
        lease: lease('l1', {
          'monthly_rent': 600000,
          'deposit_amount': 100000,
          'pay_cycle_months': 0,
        }),
      ).moveInCost;
      expect(cost.hasBasis, isTrue);
      expect(cost.total, 100000 + 20000);
    });
  });
}
