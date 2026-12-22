/// 月均总成本和入住首付的计算。
library;

import 'language.dart';
import 'entities.dart';
import 'enums.dart';
import 'format.dart';

/// 汇总数字里的一项。
class CostLine {
  const CostLine(this.label, this.amount, {this.detail});

  final String label;

  /// 这一项计入汇总的金额，单位分。
  final int amount;

  /// 换算方式的说明，例如“3250 元 ÷ 12 个月”。
  final String? detail;
}

/// 一个汇总数字：合计、逐项明细和“不含”清单。
class CostSummary {
  const CostSummary({
    required this.total,
    required this.lines,
    required this.excluded,
    this.missingBasis = const [],
  });

  final int total;
  final List<CostLine> lines;

  /// 因为信息未知而没有计入的项目，每项形如“电费（电价未知）”。
  final List<String> excluded;

  /// 构成这个数字的主要部分里还不知道的几项，例如“月租”。
  final List<String> missingBasis;

  /// 构成这个数字的主要部分是否已知。主要部分未知时，这个数字写成“未知”，
  /// 合计不能用来判断条件。
  bool get hasBasis => missingBasis.isEmpty;

  /// 主要部分未知时的说明，例如“还不知道月租，无法计算”。
  String? get unknownReason => hasBasis
      ? null
      : tr(
          '还不知道${missingBasis.join('、')}，无法计算',
          'Cannot be calculated: ${missingBasis.join(', ')} unknown',
        );

  /// 写成一句话：“6500 元”“6500 元（不含 9 项）”或“未知”。
  String get briefText {
    if (!hasBasis) return unknownText;
    final money = formatMoney(total);
    return isComplete
        ? money
        : tr(
            '$money（不含 ${excluded.length} 项）',
            '$money (${excluded.length} not included)',
          );
  }

  bool get isComplete => excluded.isEmpty;

  /// “不含”清单写成一句话；没有缺项时返回空。
  String? get excludedText => excluded.isEmpty
      ? null
      : tr('不含${excluded.join('、')}', 'Not included: ${excluded.join(', ')}');
}

class CostBreakdown {
  const CostBreakdown({required this.monthlyTotal, required this.moveInCost});

  final CostSummary monthlyTotal;
  final CostSummary moveInCost;
}

int _yuan(int cents) => cents ~/ 100;

/// 按项目的租期、用量默认值和居住者人数，计算一份租赁条款的两个汇总数字。
CostBreakdown computeCost({
  required Lease lease,
  required Project project,
  required int residentCount,
}) {
  final months = project.leaseMonths;
  final items = lease.otherItems;
  int? otherSum(FeeCycle cycle) => items
      ?.where((i) => i.cycle == cycle)
      .fold<int>(0, (s, i) => s + i.amount);

  // 月均总成本
  final mLines = <CostLine>[];
  final mExcluded = <String>[];
  void monthly(String label, int? amount) {
    if (amount == null) {
      mExcluded.add(tr('$label（未知）', '$label (unknown)'));
    } else if (amount != 0) {
      mLines.add(CostLine(label, amount));
    }
  }

  void spread(String label, int? amount, int over, String unit) {
    if (amount == null) {
      mExcluded.add(tr('$label（未知）', '$label (unknown)'));
    } else if (amount != 0) {
      mLines.add(
        CostLine(
          label,
          (amount / over).round(),
          detail: tr(
            '${_yuan(amount)} 元 ÷ $over $unit',
            '${_yuan(amount)} CNY ÷ $over $unit',
          ),
        ),
      );
    }
  }

  monthly(tr('月租', 'Rent'), lease.monthlyRent);
  monthly(tr('服务费或管理费', 'Service or management fee'), lease.serviceFeeMonthly);
  monthly(tr('物业费', 'Property fee'), lease.propertyFeeMonthly);
  monthly(tr('网费', 'Internet'), lease.internetFeeMonthly);
  spread(
    tr('取暖费', 'Heating fee'),
    lease.heatingFeeYearly,
    12,
    tr('个月', 'months'),
  );
  spread(
    tr('中介费', 'Agent fee'),
    lease.agentFee,
    months,
    tr('个月租期', 'months of lease'),
  );
  if (items == null) {
    mExcluded.add(tr('其他费用（未知）', 'Other fees (unknown)'));
  } else {
    monthly(tr('其他每月费用', 'Other monthly fees'), otherSum(FeeCycle.monthly));
    spread(
      tr('其他每年费用', 'Other yearly fees'),
      otherSum(FeeCycle.yearly),
      12,
      tr('个月', 'months'),
    );
    spread(
      tr('其他一次性费用', 'Other one-off fees'),
      otherSum(FeeCycle.once),
      months,
      tr('个月租期', 'months of lease'),
    );
  }

  if (residentCount <= 0) {
    mExcluded.add(
      tr('水电燃气（项目里还没有居住者）', 'Utilities (no residents in the project yet)'),
    );
  } else {
    final usage = project.usageDefaults;
    void utility(
      String label,
      String priceLabel,
      int? price,
      double perPerson,
      String unit,
    ) {
      if (price == null) {
        mExcluded.add(
          tr('$label（$priceLabel未知）', '$label ($priceLabel unknown)'),
        );
        return;
      }
      final amount = (price * perPerson * residentCount).round();
      if (amount == 0) return;
      final n = perPerson == perPerson.roundToDouble()
          ? perPerson.round().toString()
          : perPerson.toString();
      mLines.add(
        CostLine(
          tr('$label估算', '$label (estimate)'),
          amount,
          detail: tr(
            '每人每月 $n $unit × $residentCount 人',
            '$n $unit per person per month × $residentCount',
          ),
        ),
      );
    }

    utility(
      tr('电费', 'Electricity'),
      tr('电价', 'Electricity price'),
      lease.electricityPrice,
      usage.electricityKwh,
      tr('度', 'kWh'),
    );
    utility(
      tr('水费', 'Water'),
      tr('水价', 'Water price'),
      lease.waterPrice,
      usage.waterTon,
      tr('吨', 't'),
    );
    utility(
      tr('燃气费', 'Gas'),
      tr('燃气价', 'Gas price'),
      lease.gasPrice,
      usage.gasM3,
      tr('立方米', 'm³'),
    );
  }

  final monthlyTotal = CostSummary(
    total: mLines.fold(0, (s, l) => s + l.amount),
    lines: mLines,
    excluded: mExcluded,
    missingBasis: [if (lease.monthlyRent == null) tr('月租', 'Rent')],
  );

  // 入住首付
  final iLines = <CostLine>[];
  final iExcluded = <String>[];
  void once(String label, int? amount) {
    if (amount == null) {
      iExcluded.add(tr('$label（未知）', '$label (unknown)'));
    } else if (amount != 0) {
      iLines.add(CostLine(label, amount));
    }
  }

  once(tr('押金', 'Deposit'), lease.depositAmount);
  final cycle = lease.payCycleMonths;
  void prepaid(String label, int? amount) {
    if (amount == null) {
      iExcluded.add(tr('$label（未知）', '$label (unknown)'));
    } else if (cycle == null) {
      if (amount != 0) {
        iExcluded.add(tr('$label（付款周期未知）', '$label (payment cycle unknown)'));
      }
    } else if (amount != 0) {
      // 日付时首期按一天算。
      iLines.add(
        cycle == 0
            ? CostLine(
                label,
                (amount / 30).round(),
                detail: tr(
                  '${_yuan(amount)} 元 ÷ 30 天',
                  '${_yuan(amount)} CNY ÷ 30 days',
                ),
              )
            : CostLine(
                label,
                amount * cycle,
                detail: tr(
                  '${_yuan(amount)} 元 × $cycle 个月',
                  '${_yuan(amount)} CNY × $cycle months',
                ),
              ),
      );
    }
  }

  prepaid(tr('首期租金', 'First rent payment'), lease.monthlyRent);
  prepaid(
    tr('首期服务费或管理费', 'First service or management fee'),
    lease.serviceFeeMonthly,
  );
  prepaid(tr('首期物业费', 'First property fee'), lease.propertyFeeMonthly);
  prepaid(tr('首期网费', 'First internet fee'), lease.internetFeeMonthly);
  once(tr('中介费', 'Agent fee'), lease.agentFee);
  if (items == null) {
    iExcluded.add(tr('其他费用（未知）', 'Other fees (unknown)'));
  } else {
    prepaid(
      tr('首期其他每月费用', 'First other monthly fees'),
      otherSum(FeeCycle.monthly),
    );
    once(tr('其他一次性费用', 'Other one-off fees'), otherSum(FeeCycle.once));
  }

  final moveInCost = CostSummary(
    total: iLines.fold(0, (s, l) => s + l.amount),
    lines: iLines,
    excluded: iExcluded,
    missingBasis: [
      if (lease.monthlyRent == null) tr('月租', 'Rent'),
      if (lease.depositAmount == null) tr('押金', 'Deposit'),
      if (lease.payCycleMonths == null) tr('付款周期', 'Payment cycle'),
    ],
  );

  return CostBreakdown(monthlyTotal: monthlyTotal, moveInCost: moveInCost);
}
