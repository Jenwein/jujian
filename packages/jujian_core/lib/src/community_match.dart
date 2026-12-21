/// 认小区：把一个小区叫法对应到已有的小区记录。
library;

import 'dart:math';

import 'entities.dart';
import 'normalize.dart';

final _zone = RegExp(r'([0-9一二三四五六七八九十]+期|[东南西北中]区|[东南西北]里|[东南西北]苑)$');
const _suffixes = ['小区', '花园', '家园', '公寓', '新村', '苑', '园'];

/// 规整小区名称：统一全角半角，去掉分区字样和通用后缀。
String normalizeCommunityName(String name) {
  var t = toHalfWidth(name).replaceAll(RegExp(r'[\s·\-—()（）]'), '');
  for (var changed = true; changed;) {
    changed = false;
    final z = t.replaceFirst(_zone, '');
    if (z != t && z.length >= 2) {
      t = z;
      changed = true;
    }
    for (final s in _suffixes) {
      if (t.endsWith(s) && t.length - s.length >= 2) {
        t = t.substring(0, t.length - s.length);
        changed = true;
        break;
      }
    }
  }
  return t;
}

/// 两个 GCJ-02 坐标之间的距离，单位米。
double distanceMeters(double lng1, double lat1, double lng2, double lat2) {
  const r = 6371000.0;
  double rad(double d) => d * pi / 180;
  final dLat = rad(lat2 - lat1);
  final dLng = rad(lng2 - lng1);
  final a =
      sin(dLat / 2) * sin(dLat / 2) +
      cos(rad(lat1)) * cos(rad(lat2)) * sin(dLng / 2) * sin(dLng / 2);
  return 2 * r * asin(sqrt(a));
}

enum CommunityMatchKind {
  exact('名称和区县完全相同'),
  normalized('名称规整后相同'),
  alias('与别名相同'),
  nearby('位置相近且名称相似');

  const CommunityMatchKind(this.label);
  final String label;

  /// 是否需要用户确认后才对应。
  bool get needsConfirm => this == normalized || this == nearby;
}

class CommunityMatch {
  const CommunityMatch(this.community, this.kind);

  final Community community;
  final CommunityMatchKind kind;
}

/// 草稿里对小区的描述。
class CommunityQuery {
  const CommunityQuery({
    required this.name,
    this.cityCode,
    this.districtName,
    this.lng,
    this.lat,
  });

  final String name;
  final String? cityCode;
  final String? districtName;
  final double? lng;
  final double? lat;
}

bool _sameOrUnknown(String? a, String? b) => a == null || b == null || a == b;

/// 在已有小区里找 [query] 对应的那一个；都不符合时返回空。
CommunityMatch? matchCommunity(CommunityQuery query, List<Community> existing) {
  final name = query.name.trim();
  final candidates = [
    for (final c in existing)
      if (!c.isDeleted &&
          _sameOrUnknown(c.cityCode, query.cityCode) &&
          _sameOrUnknown(c.districtName, query.districtName))
        c,
  ];
  for (final c in candidates) {
    if (c.name == name) return CommunityMatch(c, CommunityMatchKind.exact);
  }
  for (final c in candidates) {
    if (c.aliases.contains(name)) {
      return CommunityMatch(c, CommunityMatchKind.alias);
    }
  }
  final normalized = normalizeCommunityName(name);
  for (final c in candidates) {
    if (normalizeCommunityName(c.name) == normalized ||
        c.aliases.any((a) => normalizeCommunityName(a) == normalized)) {
      return CommunityMatch(c, CommunityMatchKind.normalized);
    }
  }
  if (query.lng != null && query.lat != null) {
    for (final c in candidates) {
      if (c.lng == null || c.lat == null) continue;
      final d = distanceMeters(query.lng!, query.lat!, c.lng!, c.lat!);
      if (d <= 200 &&
          textSimilarity(normalized, normalizeCommunityName(c.name)) >= 0.5) {
        return CommunityMatch(c, CommunityMatchKind.nearby);
      }
    }
  }
  return null;
}
