/// 字段出处的规则：当前值怎么选、说法是否一致。
library;

import 'dart:convert';

import 'entities.dart';

/// 从同一字段的各条说法里选出当前值所依据的那一条：
/// 经本人核实的最新一条，其次是最新的一条。没有说法时返回空。
FieldClaim? currentClaim(Iterable<FieldClaim> claims) {
  FieldClaim? best;
  for (final c in claims) {
    if (c.isDeleted) continue;
    if (best == null || _newer(c, best)) best = c;
  }
  return best;
}

bool _newer(FieldClaim a, FieldClaim b) {
  if (a.verified != b.verified) return a.verified;
  final byTime = a.statedAt.compareTo(b.statedAt);
  if (byTime != 0) return byTime > 0;
  return a.id.compareTo(b.id) > 0;
}

/// 同一字段是否存在取值不同的说法。
bool claimsConflict(Iterable<FieldClaim> claims) {
  final seen = <String>{};
  for (final c in claims) {
    if (c.isDeleted) continue;
    seen.add(jsonEncode(c.value));
  }
  return seen.length > 1;
}

/// 把一套房源的说法按字段分组。
Map<String, List<FieldClaim>> claimsByField(Iterable<FieldClaim> claims) {
  final map = <String, List<FieldClaim>>{};
  for (final c in claims) {
    if (c.isDeleted) continue;
    map.putIfAbsent(c.fieldKey, () => []).add(c);
  }
  for (final list in map.values) {
    list.sort((a, b) => b.statedAt.compareTo(a.statedAt));
  }
  return map;
}

/// 说法不一致的字段名。
Set<String> conflictingFields(Iterable<FieldClaim> claims) => {
  for (final e in claimsByField(claims).entries)
    if (claimsConflict(e.value)) e.key,
};
