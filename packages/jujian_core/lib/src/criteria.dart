/// 硬性条件和偏好：可以针对哪些字段、怎么判断。
library;

import 'language.dart';
import 'bundle.dart';
import 'cost.dart';
import 'entities.dart';
import 'enums.dart';
import 'format.dart';

/// 条件取值的类型。
enum CriterionValueKind { money, number, coded, yesNo, codedSet }

/// 条件可以针对的一个字段。
class CriterionField {
  const CriterionField(
    this.key,
    this.zhLabel,
    this.kind, {
    this.values,
    String? unit,
  }) : zhUnit = unit;

  final String key;
  final String zhLabel;
  String get label => term(zhLabel);
  final CriterionValueKind kind;
  final List<Coded>? values;
  final String? zhUnit;
  String? get unit => unitTerm(zhUnit);

  /// 这个字段可以用的比较方式。
  List<CriterionOp> get ops => switch (kind) {
    CriterionValueKind.money || CriterionValueKind.number => const [
      CriterionOp.lte,
      CriterionOp.gte,
      CriterionOp.eq,
      CriterionOp.ne,
    ],
    CriterionValueKind.coded => const [
      CriterionOp.eq,
      CriterionOp.ne,
      CriterionOp.inList,
    ],
    CriterionValueKind.yesNo => const [CriterionOp.eq],
    CriterionValueKind.codedSet => const [CriterionOp.contains],
  };

  String formatValue(Object? value) {
    if (value == null) return unknownText;
    if (value is List) return value.map(formatValue).join(tr('、', ', '));
    switch (kind) {
      case CriterionValueKind.money:
        return formatMoney((value as num).round());
      case CriterionValueKind.number:
        final n = formatNumber(value as num);
        return unit == null ? n : '$n $unit';
      case CriterionValueKind.yesNo:
        return formatBool(value as bool);
      case CriterionValueKind.coded:
      case CriterionValueKind.codedSet:
        for (final v in values ?? const <Coded>[]) {
          if (v.code == value) return v.label;
        }
        return '$value';
    }
  }
}

const List<CriterionField> criterionFields = [
  CriterionField('monthly_total', '月均总成本', CriterionValueKind.money),
  CriterionField('move_in_cost', '入住首付', CriterionValueKind.money),
  CriterionField(
    'commute_minutes',
    '通勤时长',
    CriterionValueKind.number,
    unit: '分钟',
  ),
  CriterionField(
    'rental_type',
    '出租方式',
    CriterionValueKind.coded,
    values: RentalType.values,
  ),
  CriterionField('bedrooms', '室', CriterionValueKind.number, unit: '室'),
  CriterionField('area_sqm', '整套面积', CriterionValueKind.number, unit: '平方米'),
  CriterionField(
    'room_area_sqm',
    '出租房间面积',
    CriterionValueKind.number,
    unit: '平方米',
  ),
  CriterionField('private_bathroom', '独立卫生间', CriterionValueKind.yesNo),
  CriterionField('elevator', '电梯', CriterionValueKind.yesNo),
  CriterionField(
    'orientation',
    '朝向',
    CriterionValueKind.coded,
    values: Orientation.values,
  ),
  CriterionField(
    'facilities',
    '设施',
    CriterionValueKind.codedSet,
    values: Facility.values,
  ),
  CriterionField(
    'utility_type',
    '水电性质',
    CriterionValueKind.coded,
    values: UtilityType.values,
  ),
  CriterionField('pets_allowed', '可养宠物', CriterionValueKind.yesNo),
  CriterionField(
    'landlord_type',
    '出租方类型',
    CriterionValueKind.coded,
    values: LandlordType.values,
  ),
  CriterionField(
    'subway_walk_minutes',
    '到地铁站步行',
    CriterionValueKind.number,
    unit: '分钟',
  ),
];

final Map<String, CriterionField> _fieldByKey = {
  for (final f in criterionFields) f.key: f,
};

CriterionField? criterionField(String key) => _fieldByKey[key];

/// 检查一条条件的写法是否成立；有问题时返回说明，没问题返回空。
String? validateCriterion(Criterion c) {
  final field = criterionField(c.fieldKey);
  if (field == null) {
    return tr(
      '不支持针对字段 ${c.fieldKey} 设条件',
      'Conditions on ${c.fieldKey} are not supported',
    );
  }
  if (!field.ops.contains(c.op)) {
    return tr(
      '${field.label}不能用“${c.op.label}”来比较',
      '${field.label} cannot be compared with “${c.op.label}”',
    );
  }
  bool okScalar(Object? v) => switch (field.kind) {
    CriterionValueKind.money || CriterionValueKind.number => v is num,
    CriterionValueKind.yesNo => v is bool,
    CriterionValueKind.coded || CriterionValueKind.codedSet =>
      v is String && (field.values ?? const []).any((x) => x.code == v),
  };
  final v = c.value;
  final ok = c.op == CriterionOp.inList
      ? v is List && v.isNotEmpty && v.every(okScalar)
      : okScalar(v);
  return ok
      ? null
      : tr(
          '${field.label}的比较值不合法：$v',
          'Invalid comparison value for ${field.label}: $v',
        );
}

/// 一条条件的写法，例如“月均总成本 不超过 8000 元”。
String describeCriterion(Criterion c) {
  final field = criterionField(c.fieldKey);
  if (field == null) return '${c.fieldKey} ${c.op.label} ${c.value}';
  return '${field.label} ${c.op.label} ${field.formatValue(c.value)}';
}

enum Verdict {
  satisfied('满足'),

  /// 按已经知道的费用算是满足的，但还有费用未知，补齐后可能不满足。
  satisfiedSoFar('按已知信息满足'),
  violated('不满足'),
  unknown('无法判断');

  const Verdict(this.zhLabel);
  final String zhLabel;
  String get label => term(zhLabel);

  /// 按已知信息是否满足，包括还有费用未知的情况。
  bool get isSatisfied => this == satisfied || this == satisfiedSoFar;
}

/// 几条结论合在一起：有一条不满足即不满足，否则有无法判断的即无法判断，
/// 否则有按已知信息满足的即按已知信息满足。
Verdict combineVerdicts(Iterable<Verdict> verdicts) {
  var out = Verdict.satisfied;
  for (final v in verdicts) {
    if (v == Verdict.violated) return v;
    if (v == Verdict.unknown ||
        (v == Verdict.satisfiedSoFar && out == Verdict.satisfied)) {
      out = v;
    }
  }
  return out;
}

class CriterionResult {
  const CriterionResult(this.criterion, this.verdict, this.actualText);

  final Criterion criterion;
  final Verdict verdict;

  /// 房源在这个字段上的实际情况，写成文字。
  final String actualText;
}

Verdict _compare(CriterionOp op, Object actual, Object? expected) {
  bool ok;
  switch (op) {
    case CriterionOp.eq:
      ok = actual == expected;
    case CriterionOp.ne:
      ok = actual != expected;
    case CriterionOp.lte:
      ok = (actual as num) <= (expected as num);
    case CriterionOp.gte:
      ok = (actual as num) >= (expected as num);
    case CriterionOp.inList:
      ok = (expected as List).contains(actual);
    case CriterionOp.contains:
      ok = (actual as List).contains(expected);
  }
  return ok ? Verdict.satisfied : Verdict.violated;
}

/// 判断一位居住者的一条条件对一套房源是否成立。
CriterionResult evaluateCriterion(
  Criterion c,
  Resident resident,
  ListingBundle bundle,
  CostBreakdown cost,
) {
  final field = criterionField(c.fieldKey);
  if (field == null || validateCriterion(c) != null) {
    return CriterionResult(c, Verdict.unknown, unknownText);
  }
  CriterionResult result(Verdict v, Object? actual) =>
      CriterionResult(c, v, field.formatValue(actual));

  switch (c.fieldKey) {
    case 'monthly_total':
    case 'move_in_cost':
      final s = c.fieldKey == 'monthly_total'
          ? cost.monthlyTotal
          : cost.moveInCost;
      if (!s.hasBasis) {
        // 主要部分未知时，只有已知部分就已超出上限才能下结论。
        if (c.op == CriterionOp.lte && s.total > (c.value as num)) {
          return result(Verdict.violated, s.total);
        }
        return CriterionResult(c, Verdict.unknown, unknownText);
      }
      if (s.isComplete) {
        return result(_compare(c.op, s.total, c.value), s.total);
      }
      // 还有费用未知：已知的合计只是下限，按下限能下什么结论就下什么结论。
      final limit = c.value as num;
      final verdict = switch (c.op) {
        CriterionOp.lte =>
          s.total > limit ? Verdict.violated : Verdict.satisfiedSoFar,
        CriterionOp.gte =>
          s.total >= limit ? Verdict.satisfied : Verdict.unknown,
        CriterionOp.eq => s.total > limit ? Verdict.violated : Verdict.unknown,
        CriterionOp.ne => s.total > limit ? Verdict.satisfied : Verdict.unknown,
        _ => Verdict.unknown,
      };
      return CriterionResult(c, verdict, s.briefText);
    case 'commute_minutes':
      if (resident.destinations.isEmpty) {
        return CriterionResult(
          c,
          Verdict.unknown,
          tr('还没有通勤目的地', 'No commute destinations yet'),
        );
      }
      final parts = <String>[];
      var anyUnknown = false;
      var anyViolated = false;
      for (var i = 0; i < resident.destinations.length; i++) {
        final minutes = bundle.commuteOf(resident.id, i)?.minutes;
        final name = resident.destinations[i].name;
        if (minutes == null) {
          anyUnknown = true;
          parts.add('$name $unknownText');
        } else {
          parts.add(tr('$name $minutes 分钟', '$name $minutes min'));
          if (_compare(c.op, minutes, c.value) == Verdict.violated) {
            anyViolated = true;
          }
        }
      }
      final verdict = anyViolated
          ? Verdict.violated
          : anyUnknown
          ? Verdict.unknown
          : Verdict.satisfied;
      return CriterionResult(c, verdict, parts.join(tr('，', ', ')));
    default:
      final listing = bundle.listing.toJson();
      final lease = bundle.lease.toJson();
      final actual = listing.containsKey(c.fieldKey)
          ? listing[c.fieldKey]
          : lease[c.fieldKey];
      if (actual == null) return result(Verdict.unknown, null);
      return result(_compare(c.op, actual, c.value), actual);
  }
}

/// 一位居住者的全部条件对一套房源的判断结果。
class ResidentCheck {
  const ResidentCheck({
    required this.resident,
    required this.hard,
    required this.soft,
  });

  final Resident resident;
  final List<CriterionResult> hard;
  final List<CriterionResult> soft;

  /// 硬性条件的总体结论，合并方式见 [combineVerdicts]。
  Verdict get hardVerdict => combineVerdicts(hard.map((r) => r.verdict));

  int get _weightSum => soft.fold(0, (s, r) => s + (r.criterion.weight ?? 0));

  /// 偏好的加权得分，0 到 1；没有偏好时为空。按已知信息满足的偏好得分，
  /// 无法判断的偏好不得分。
  double? get softScore {
    final sum = _weightSum;
    if (sum == 0) return null;
    final got = soft
        .where((r) => r.verdict.isSatisfied)
        .fold(0, (s, r) => s + (r.criterion.weight ?? 0));
    return got / sum;
  }

  int get softUnknownCount =>
      soft.where((r) => r.verdict == Verdict.unknown).length;
}

ResidentCheck checkResident(
  Resident resident,
  List<Criterion> criteria,
  ListingBundle bundle,
  CostBreakdown cost,
) {
  final hard = <CriterionResult>[];
  final soft = <CriterionResult>[];
  for (final c in criteria) {
    if (c.isDeleted || c.residentId != resident.id) continue;
    final r = evaluateCriterion(c, resident, bundle, cost);
    (c.kind == CriterionKind.hard ? hard : soft).add(r);
  }
  return ResidentCheck(resident: resident, hard: hard, soft: soft);
}
