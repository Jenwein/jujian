/// 月均总成本和入住首付的计算。
library;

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
  String? get unknownReason =>
      hasBasis ? null : '还不知道${missingBasis.join('、')}，无法计算';

  /// 写成一句话：“6500 元”“6500 元（不含 9 项）”或“未知”。
  String get briefText {
    if (!hasBasis) return unknownText;
    final money = formatMoney(total);
    return isComplete ? money : '$money（不含 ${excluded.length} 项）';
  }

  bool get isComplete => excluded.isEmpty;

  /// “不含”清单写成一句话；没有缺项时返回空。
  String? get excludedText =>
      excluded.isEmpty ? null : '不含${excluded.join('、')}';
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
      mExcluded.add('$label（未知）');
    } else if (amount != 0) {
      mLines.add(CostLine(label, amount));
    }
  }

  void spread(String label, int? amount, int over, String unit) {
    if (amount == null) {
      mExcluded.add('$label（未知）');
    } else if (amount != 0) {
      mLines.add(
        CostLine(
          label,
          (amount / over).round(),
          detail: '${_yuan(amount)} 元 ÷ $over $unit',
        ),
      );
    }
  }

  monthly('月租', lease.monthlyRent);
  monthly('服务费或管理费', lease.serviceFeeMonthly);
  monthly('物业费', lease.propertyFeeMonthly);
  monthly('网费', lease.internetFeeMonthly);
  spread('取暖费', lease.heatingFeeYearly, 12, '个月');
  spread('中介费', lease.agentFee, months, '个月租期');
  if (items == null) {
    mExcluded.add('其他费用（未知）');
  } else {
    monthly('其他每月费用', otherSum(FeeCycle.monthly));
    spread('其他每年费用', otherSum(FeeCycle.yearly), 12, '个月');
    spread('其他一次性费用', otherSum(FeeCycle.once), months, '个月租期');
  }

  if (residentCount <= 0) {
    mExcluded.add('水电燃气（项目里还没有居住者）');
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
        mExcluded.add('$label（$priceLabel未知）');
        return;
      }
      final amount = (price * perPerson * residentCount).round();
      if (amount == 0) return;
      final n = perPerson == perPerson.roundToDouble()
          ? perPerson.round().toString()
          : perPerson.toString();
      mLines.add(
        CostLine(
          '$label估算',
          amount,
          detail: '每人每月 $n $unit × $residentCount 人',
        ),
      );
    }

    utility('电费', '电价', lease.electricityPrice, usage.electricityKwh, '度');
    utility('水费', '水价', lease.waterPrice, usage.waterTon, '吨');
    utility('燃气费', '燃气价', lease.gasPrice, usage.gasM3, '立方米');
  }

  final monthlyTotal = CostSummary(
    total: mLines.fold(0, (s, l) => s + l.amount),
    lines: mLines,
    excluded: mExcluded,
    missingBasis: [if (lease.monthlyRent == null) '月租'],
  );

  // 入住首付
  final iLines = <CostLine>[];
  final iExcluded = <String>[];
  void once(String label, int? amount) {
    if (amount == null) {
      iExcluded.add('$label（未知）');
    } else if (amount != 0) {
      iLines.add(CostLine(label, amount));
    }
  }

  once('押金', lease.depositAmount);
  final cycle = lease.payCycleMonths;
  void prepaid(String label, int? amount) {
    if (amount == null) {
      iExcluded.add('$label（未知）');
    } else if (cycle == null) {
      if (amount != 0) iExcluded.add('$label（付款周期未知）');
    } else if (amount != 0) {
      // 日付时首期按一天算。
      iLines.add(
        cycle == 0
            ? CostLine(
                label,
                (amount / 30).round(),
                detail: '${_yuan(amount)} 元 ÷ 30 天',
              )
            : CostLine(
                label,
                amount * cycle,
                detail: '${_yuan(amount)} 元 × $cycle 个月',
              ),
      );
    }
  }

  prepaid('首期租金', lease.monthlyRent);
  prepaid('首期服务费或管理费', lease.serviceFeeMonthly);
  prepaid('首期物业费', lease.propertyFeeMonthly);
  prepaid('首期网费', lease.internetFeeMonthly);
  once('中介费', lease.agentFee);
  if (items == null) {
    iExcluded.add('其他费用（未知）');
  } else {
    prepaid('首期其他每月费用', otherSum(FeeCycle.monthly));
    once('其他一次性费用', otherSum(FeeCycle.once));
  }

  final moveInCost = CostSummary(
    total: iLines.fold(0, (s, l) => s + l.amount),
    lines: iLines,
    excluded: iExcluded,
    missingBasis: [
      if (lease.monthlyRent == null) '月租',
      if (lease.depositAmount == null) '押金',
      if (lease.payCycleMonths == null) '付款周期',
    ],
  );

  return CostBreakdown(monthlyTotal: monthlyTotal, moveInCost: moveInCost);
}
