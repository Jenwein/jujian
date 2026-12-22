/// 并排对比：逐字段的表格、分维度结论和加权排名。
library;

import 'language.dart';
import 'cost.dart';
import 'criteria.dart';
import 'entities.dart';
import 'enums.dart';
import 'evaluate.dart';
import 'fields.dart';
import 'format.dart';
import 'risk.dart';

/// 对比最少和最多可以放几套房源。
const compareMin = 2;
const compareMax = 5;

class CompareCell {
  const CompareCell(
    this.text, {
    this.unknown = false,
    this.bad = false,
    this.caution = false,
    this.notApplicable = false,
    this.note,
    this.details = const [],
  });

  CompareCell.unknown({this.note})
    : text = unknownText,
      unknown = true,
      bad = false,
      caution = false,
      notApplicable = false,
      details = const [];

  CompareCell.notApplicable()
    : text = tr('不适用', 'Not applicable'),
      unknown = false,
      bad = false,
      caution = false,
      notApplicable = true,
      note = null,
      details = const [];

  /// 这一格的取值。
  final String text;
  final bool unknown;

  /// 需要标红的单元格：不满足的硬性条件、有问题的风险项。
  final bool bad;

  /// 需要提醒的单元格：按已知信息满足、但还有费用未知的硬性条件。
  final bool caution;

  /// 这一行对这套房源没有意义。
  final bool notApplicable;

  /// 取值旁边的补充说明，例如“不含 9 项”、风险项的备注。
  final String? note;

  /// 点开或悬停时看的明细，例如“不含”清单的每一项。
  final List<String> details;

  /// 取值连同补充说明写成一句话。
  String get fullText =>
      note == null ? text : tr('$text（$note）', '$text ($note)');
}

class CompareRow {
  const CompareRow(this.label, this.cells);

  final String label;
  final List<CompareCell> cells;

  /// 这一行是否有差异：至少两套的取值已知，并且取值不同。未知和不适用的
  /// 单元格不参与比较。
  bool get differs =>
      {
        for (final c in cells)
          if (!c.unknown && !c.notApplicable) c.text,
      }.length >
      1;
}

class CompareSection {
  const CompareSection(this.key, this.title, this.rows);

  final String key;
  final String title;
  final List<CompareRow> rows;
}

class RankEntry {
  const RankEntry(this.listingId, this.title, this.rank, this.detail);

  final String listingId;
  final String title;

  /// 名次，从 1 开始，并列时相同；无法排序时为空。
  final int? rank;
  final String detail;
}

/// 一个维度的结论。通勤和加权排名按居住者各有一份。
class DimensionResult {
  const DimensionResult({
    required this.key,
    required this.title,
    this.residentName,
    required this.ranked,
    required this.basis,
    required this.entries,
  });

  final String key;
  final String title;
  final String? residentName;

  /// 是否给出了排序；没有评分时只列事实。
  final bool ranked;

  /// 排序依据的说明。
  final String basis;
  final List<RankEntry> entries;
}

class Comparison {
  const Comparison({
    required this.listings,
    required this.sections,
    required this.conclusions,
    required this.weighted,
  });

  final List<ListingEval> listings;
  final List<CompareSection> sections;
  final List<DimensionResult> conclusions;

  /// 每位设置了偏好的居住者的加权排名，仅供参考。
  final List<DimensionResult> weighted;
}

/// 按 [score] 从小到大排名；[score] 为空的排在最后且没有名次。
List<RankEntry> _rank(
  List<ListingEval> evals,
  num? Function(ListingEval e) score,
  String Function(ListingEval e) detail,
) {
  final scored = [
    for (final e in evals)
      if (score(e) != null) e,
  ]..sort((a, b) => score(a)!.compareTo(score(b)!));
  final out = <RankEntry>[];
  int? rank;
  num? last;
  for (var i = 0; i < scored.length; i++) {
    final s = score(scored[i])!;
    if (last == null || s != last) rank = i + 1;
    last = s;
    final e = scored[i];
    out.add(RankEntry(e.listing.id, e.listing.title, rank, detail(e)));
  }
  for (final e in evals) {
    if (score(e) == null) {
      out.add(RankEntry(e.listing.id, e.listing.title, null, detail(e)));
    }
  }
  return out;
}

CompareCell _fieldCell(FieldSpec f, ListingEval e) {
  if (!f.appliesTo(e.listing)) return CompareCell.notApplicable();
  final json = f.owner == EntityType.lease
      ? e.bundle.lease.toJson()
      : e.listing.toJson();
  final v = json[f.key];
  return v == null ? CompareCell.unknown() : CompareCell(f.format(v));
}

CompareCell _text(String? v) =>
    v == null || v.isEmpty ? CompareCell.unknown() : CompareCell(v);

CompareCell _costCell(CostSummary s) => s.hasBasis
    ? CompareCell(
        formatMoney(s.total),
        note: s.isComplete
            ? null
            : tr(
                '不含 ${s.excluded.length} 项',
                '${s.excluded.length} not included',
              ),
        details: s.excluded,
      )
    : CompareCell.unknown(note: s.unknownReason);

Comparison compareListings(List<ListingEval> evals) {
  if (evals.length < compareMin || evals.length > compareMax) {
    throw ArgumentError(
      tr(
        '对比需要 $compareMin 到 $compareMax 套房源',
        'Compare needs $compareMin to $compareMax listings',
      ),
    );
  }
  final residents = evals.first.checks.map((c) => c.resident).toList();

  // 硬性条件
  final hardRows = <CompareRow>[];
  for (var ri = 0; ri < residents.length; ri++) {
    final hard = evals.first.checks[ri].hard;
    for (var ci = 0; ci < hard.length; ci++) {
      hardRows.add(
        CompareRow(
          tr(
            '${residents[ri].name}：${describeCriterion(hard[ci].criterion)}',
            '${residents[ri].name}: ${describeCriterion(hard[ci].criterion)}',
          ),
          [
            for (final e in evals)
              () {
                final r = e.checks[ri].hard[ci];
                return CompareCell(
                  r.verdict.label,
                  unknown: r.verdict == Verdict.unknown,
                  bad: r.verdict == Verdict.violated,
                  caution: r.verdict == Verdict.satisfiedSoFar,
                  note: r.actualText,
                );
              }(),
          ],
        ),
      );
    }
  }

  // 成本
  final costRows = <CompareRow>[
    CompareRow(tr('月均总成本', 'Monthly total'), [
      for (final e in evals) _costCell(e.cost.monthlyTotal),
    ]),
    CompareRow(tr('入住首付', 'Move-in cost'), [
      for (final e in evals) _costCell(e.cost.moveInCost),
    ]),
    for (final f in listingFields)
      if (f.group == FieldGroup.fees || f.group == FieldGroup.terms)
        CompareRow(f.label, [for (final e in evals) _fieldCell(f, e)]),
  ];

  // 通勤
  final commuteRows = <CompareRow>[];
  for (final r in residents) {
    for (var i = 0; i < r.destinations.length; i++) {
      commuteRows.add(
        CompareRow('${r.name} → ${r.destinations[i].name}', [
          for (final e in evals)
            () {
              final m = e.bundle.commuteOf(r.id, i)?.minutes;
              return m == null
                  ? CompareCell.unknown()
                  : CompareCell(tr('$m 分钟', '$m min'));
            }(),
        ]),
      );
    }
  }

  // 房屋
  final houseRows = <CompareRow>[
    for (final f in listingFields)
      if (f.key == 'rental_type' ||
          f.key == 'landlord_type' ||
          f.group == FieldGroup.house ||
          f.group == FieldGroup.shared ||
          f.key == 'condition_rating')
        if (evals.any((e) => f.appliesTo(e.listing)))
          CompareRow(f.label, [for (final e in evals) _fieldCell(f, e)]),
  ];

  // 小区
  CompareRow community(String label, String? Function(Community c) get) =>
      CompareRow(label, [
        for (final e in evals)
          e.bundle.community == null
              ? CompareCell.unknown()
              : _text(get(e.bundle.community!)),
      ]);
  final subway = fieldSpec('subway_station')!;
  final walk = fieldSpec('subway_walk_minutes')!;
  final communityRows = <CompareRow>[
    community(tr('小区', 'Community'), (c) => c.name),
    community(tr('区县', 'District'), (c) => c.districtName),
    community(tr('商圈', 'Business area'), (c) => c.businessArea),
    community(tr('建成年份', 'Year built'), (c) => c.buildYear?.toString()),
    community(tr('物业公司', 'Property company'), (c) => c.propertyCompany),
    community(tr('供暖方式', 'Heating'), (c) => c.heating?.label),
    community(
      tr('小区环境评分', 'Neighbourhood rating'),
      (c) => c.userRating == null
          ? null
          : tr('${c.userRating} 分', '${c.userRating} / 5'),
    ),
    CompareRow(subway.label, [for (final e in evals) _fieldCell(subway, e)]),
    CompareRow(walk.label, [for (final e in evals) _fieldCell(walk, e)]),
  ];

  // 风险
  final riskRows = <CompareRow>[
    for (final item in riskItems)
      if (evals.any((e) => item.appliesTo(e.listing)))
        CompareRow(item.label, [
          for (final e in evals)
            () {
              if (!item.appliesTo(e.listing)) {
                return CompareCell.notApplicable();
              }
              final (_, state, note) = e.risks.firstWhere(
                (r) => r.$1.key == item.key,
              );
              return CompareCell(
                state.label,
                unknown: state == RiskState.unknown,
                bad: state == RiskState.problem,
                note: note == null || note.isEmpty ? null : note,
              );
            }(),
        ]),
  ];

  final sections = [
    if (hardRows.isNotEmpty)
      CompareSection('hard', tr('硬性条件', 'Must-haves'), hardRows),
    CompareSection('cost', tr('成本', 'Cost'), costRows),
    if (commuteRows.isNotEmpty)
      CompareSection('commute', tr('通勤', 'Commute'), commuteRows),
    CompareSection('house', tr('房屋', 'Home'), houseRows),
    CompareSection('community', tr('小区', 'Community'), communityRows),
    CompareSection('risk', tr('风险', 'Risks'), riskRows),
  ];

  // 分维度结论
  final conclusions = <DimensionResult>[];
  for (final r in residents) {
    if (r.destinations.isEmpty) continue;
    int? total(ListingEval e) {
      var sum = 0;
      for (var i = 0; i < r.destinations.length; i++) {
        final m = e.bundle.commuteOf(r.id, i)?.minutes;
        if (m == null) return null;
        sum += m;
      }
      return sum;
    }

    conclusions.add(
      DimensionResult(
        key: 'commute',
        title: tr('通勤', 'Commute'),
        residentName: r.name,
        ranked: true,
        basis: r.destinations.length == 1
            ? tr(
                '按到${r.destinations.first.name}的单程时长从短到长排；时长未知的排在最后',
                'Shortest one-way trip to ${r.destinations.first.name} first; unknown last',
              )
            : tr(
                '按到各目的地的单程时长之和从短到长排；有时长未知的排在最后',
                'Shortest combined one-way trips first; any unknown last',
              ),
        entries: _rank(evals, total, (e) {
          return [
            for (var i = 0; i < r.destinations.length; i++)
              tr(
                '${r.destinations[i].name} '
                    '${e.bundle.commuteOf(r.id, i)?.minutes?.toString() ?? unknownText}'
                    '${e.bundle.commuteOf(r.id, i)?.minutes == null ? '' : ' 分钟'}',
                '${r.destinations[i].name} '
                    '${e.bundle.commuteOf(r.id, i)?.minutes?.toString() ?? unknownText}'
                    '${e.bundle.commuteOf(r.id, i)?.minutes == null ? '' : ' min'}',
              ),
          ].join(tr('，', ', '));
        }),
      ),
    );
  }

  conclusions.add(
    DimensionResult(
      key: 'cost',
      title: tr('成本', 'Cost'),
      ranked: true,
      basis: tr(
        '按月均总成本从低到高排；月租未知的排在最后',
        'Lowest monthly total first; unknown rent last',
      ),
      entries: _rank(
        evals,
        (e) => e.cost.monthlyTotal.hasBasis ? e.cost.monthlyTotal.total : null,
        (e) => tr(
          '月均 ${e.cost.monthlyTotal.briefText}；'
              '入住首付 ${e.cost.moveInCost.briefText}',
          'Monthly ${e.cost.monthlyTotal.briefText}; '
              'move-in ${e.cost.moveInCost.briefText}',
        ),
      ),
    ),
  );

  String houseFacts(ListingEval e) {
    final l = e.listing;
    return [
      if (l.bedrooms != null) tr('${l.bedrooms} 室', '${l.bedrooms} bed'),
      if (l.areaSqm != null)
        tr('${formatNumber(l.areaSqm!)} 平方米', '${formatNumber(l.areaSqm!)} m²'),
      if (l.isRoom && l.roomAreaSqm != null)
        tr(
          '房间 ${formatNumber(l.roomAreaSqm!)} 平方米',
          'Room ${formatNumber(l.roomAreaSqm!)} m²',
        ),
      if (l.floor != null) tr('${l.floor} 楼', 'Floor ${l.floor}'),
      if (l.elevator != null)
        l.elevator! ? tr('有电梯', 'Lift') : tr('无电梯', 'No lift'),
      if (l.orientation != null)
        tr('朝向${l.orientation!.label}', 'Faces ${l.orientation!.label}'),
      if (l.decoration != null) l.decoration!.label,
      if (l.conditionRating != null)
        tr('评分 ${l.conditionRating} 分', 'Rated ${l.conditionRating} / 5'),
    ].join(tr('，', ', '));
  }

  final houseRated = evals.any((e) => e.listing.conditionRating != null);
  conclusions.add(
    DimensionResult(
      key: 'house',
      title: tr('房屋条件', 'Home condition'),
      ranked: houseRated,
      basis: houseRated
          ? tr(
              '按房屋条件评分从高到低排；没有评分的排在最后',
              'Highest condition rating first; unrated last',
            )
          : tr('还没有房屋条件评分，只列事实', 'No condition ratings yet, facts only'),
      entries: _rank(
        evals,
        (e) => houseRated && e.listing.conditionRating != null
            ? -e.listing.conditionRating!
            : null,
        (e) => houseFacts(e).isEmpty ? tr('信息未知', 'Unknown') : houseFacts(e),
      ),
    ),
  );

  String communityFacts(ListingEval e) {
    final c = e.bundle.community;
    if (c == null) return tr('小区未知', 'Community unknown');
    return [
      c.name,
      if (c.buildYear != null)
        tr('${c.buildYear} 年建成', 'Built in ${c.buildYear}'),
      if (c.heating != null) c.heating!.label,
      if (e.listing.subwayStation != null)
        tr(
          '近${e.listing.subwayStation}'
              '${e.listing.subwayWalkMinutes == null ? '' : '（步行 ${e.listing.subwayWalkMinutes} 分钟）'}',
          'Near ${e.listing.subwayStation}'
              '${e.listing.subwayWalkMinutes == null ? '' : ' (${e.listing.subwayWalkMinutes} min walk)'}',
        ),
      if (c.userRating != null)
        tr('评分 ${c.userRating} 分', 'Rated ${c.userRating} / 5'),
    ].join(tr('，', ', '));
  }

  final communityRated = evals.any(
    (e) => e.bundle.community?.userRating != null,
  );
  conclusions.add(
    DimensionResult(
      key: 'community',
      title: tr('小区环境', 'Neighbourhood'),
      ranked: communityRated,
      basis: communityRated
          ? tr(
              '按小区环境评分从高到低排；没有评分的排在最后',
              'Highest neighbourhood rating first; unrated last',
            )
          : tr('还没有小区环境评分，只列事实', 'No neighbourhood ratings yet, facts only'),
      entries: _rank(
        evals,
        (e) => communityRated && e.bundle.community?.userRating != null
            ? -e.bundle.community!.userRating!
            : null,
        communityFacts,
      ),
    ),
  );

  conclusions.add(
    DimensionResult(
      key: 'risk',
      title: tr('风险', 'Risks'),
      ranked: true,
      basis: tr(
        '按“有问题”的项数从少到多排，其次按“还不知道”的项数',
        'Fewest problems first, then fewest unknowns',
      ),
      entries: _rank(
        evals,
        (e) => e.riskProblemCount * 1000 + e.riskUnknownCount,
        (e) => tr(
          '有问题 ${e.riskProblemCount} 项，还不知道 ${e.riskUnknownCount} 项',
          '${e.riskProblemCount} with problems, ${e.riskUnknownCount} unknown',
        ),
      ),
    ),
  );

  // 加权排名
  final weighted = <DimensionResult>[];
  for (var ri = 0; ri < residents.length; ri++) {
    if (evals.first.checks[ri].soft.isEmpty) continue;
    weighted.add(
      DimensionResult(
        key: 'weighted',
        title: tr('加权排名（仅供参考）', 'Weighted ranking (for reference)'),
        residentName: residents[ri].name,
        ranked: true,
        basis: tr(
          '按满足的偏好的权重占全部权重的比例从高到低排；无法判断的偏好不得分',
          'Highest share of preference weight met first; preferences that cannot be judged score nothing',
        ),
        entries: _rank(evals, (e) => -(e.checks[ri].softScore ?? 0), (e) {
          final c = e.checks[ri];
          final pct = ((c.softScore ?? 0) * 100).round();
          return c.softUnknownCount == 0
              ? tr('得分 $pct%', 'Score $pct%')
              : tr(
                  '得分 $pct%，有 ${c.softUnknownCount} 条偏好无法判断',
                  'Score $pct%, ${c.softUnknownCount} preferences cannot be judged',
                );
        }),
      ),
    );
  }

  return Comparison(
    listings: evals,
    sections: sections,
    conclusions: conclusions,
    weighted: weighted,
  );
}
