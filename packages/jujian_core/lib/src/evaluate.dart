/// 对一套房源的整体评估：费用、条件、未知项、说法不一致的字段。
library;

import 'language.dart';
import 'bundle.dart';
import 'claims.dart';
import 'cost.dart';
import 'criteria.dart';
import 'entities.dart';
import 'enums.dart';
import 'fields.dart';
import 'risk.dart';

enum UnknownKind { field, risk, commute }

/// 一处还不知道的信息。
class UnknownItem {
  UnknownItem(this.kind, this.key, this.label, [this.question]);

  final UnknownKind kind;
  final String key;
  final String label;

  /// 该问对方的话；通勤时长由自己查，没有提问。
  final String? question;
}

class ListingEval {
  const ListingEval({
    required this.bundle,
    required this.cost,
    required this.checks,
    required this.unknowns,
    required this.conflicts,
  });

  final ListingBundle bundle;
  final CostBreakdown cost;

  /// 每位居住者的条件检查结果，顺序与项目里的居住者一致。
  final List<ResidentCheck> checks;
  final List<UnknownItem> unknowns;

  /// 说法不一致的字段名。
  final Set<String> conflicts;

  Listing get listing => bundle.listing;

  /// 所有居住者的硬性条件合在一起的结论。
  Verdict get hardVerdict => combineVerdicts(checks.map((c) => c.hardVerdict));

  bool get hasHardCriteria => checks.any((c) => c.hard.isNotEmpty);

  /// 还不知道的关键信息（要记录出处的关键字段）有几项。
  int get keyUnknownCount => unknowns
      .where((u) => u.kind == UnknownKind.field && keyFieldKeys.contains(u.key))
      .length;

  int get riskProblemCount =>
      risks.where((r) => r.$2 == RiskState.problem).length;
  int get riskUnknownCount =>
      risks.where((r) => r.$2 == RiskState.unknown).length;

  /// 适用的风险项及其状态和备注，按清单顺序。
  List<(RiskItem, RiskState, String?)> get risks => riskStates(bundle);

  /// “要问的问题”清单：未知字段和风险项对应的提问，去掉重复。
  List<String> get questions {
    final seen = <String>{};
    return [
      for (final u in unknowns)
        if (u.question != null && seen.add(u.question!)) u.question!,
    ];
  }
}

/// 适用的风险项及其状态和备注；没有记录的项按“还不知道”算。
List<(RiskItem, RiskState, String?)> riskStates(ListingBundle bundle) {
  final byKey = {
    for (final r in bundle.risks)
      if (!r.isDeleted) r.itemKey: r,
  };
  return [
    for (final item in applicableRiskItems(bundle.listing))
      (
        item,
        byKey[item.key]?.state ?? RiskState.unknown,
        byKey[item.key]?.note,
      ),
  ];
}

/// 列出一套房源还不知道的信息。
List<UnknownItem> listUnknowns(ListingBundle bundle, ProjectContext ctx) {
  final listing = bundle.listing.toJson();
  final lease = bundle.lease.toJson();
  final out = <UnknownItem>[];
  for (final f in listingFields) {
    if (!f.tracked || !f.appliesTo(bundle.listing)) continue;
    final value = f.owner == EntityType.lease ? lease[f.key] : listing[f.key];
    if (value == null) {
      out.add(
        UnknownItem(UnknownKind.field, f.key, f.label, f.defaultQuestion),
      );
    }
  }
  if (bundle.listing.communityId == null) {
    out.add(
      UnknownItem(
        UnknownKind.field,
        'community_id',
        tr('小区', 'Community'),
        tr('是哪个小区？', 'Which community is it in?'),
      ),
    );
  }
  for (final (item, state, _) in riskStates(bundle)) {
    if (state == RiskState.unknown) {
      out.add(
        UnknownItem(UnknownKind.risk, item.key, item.label, item.question),
      );
    }
  }
  for (final r in ctx.residents) {
    for (var i = 0; i < r.destinations.length; i++) {
      if (bundle.commuteOf(r.id, i)?.minutes == null) {
        out.add(
          UnknownItem(
            UnknownKind.commute,
            '${r.id}:$i',
            tr(
              '${r.name}到${r.destinations[i].name}的通勤时长',
              'Commute time from here to ${r.destinations[i].name} for ${r.name}',
            ),
          ),
        );
      }
    }
  }
  return out;
}

ListingEval evaluateListing(ListingBundle bundle, ProjectContext ctx) {
  final cost = computeCost(
    lease: bundle.lease,
    project: ctx.project,
    residentCount: ctx.residents.length,
  );
  return ListingEval(
    bundle: bundle,
    cost: cost,
    checks: [
      for (final r in ctx.residents)
        checkResident(r, ctx.criteria, bundle, cost),
    ],
    unknowns: listUnknowns(bundle, ctx),
    conflicts: conflictingFields(bundle.claims),
  );
}
