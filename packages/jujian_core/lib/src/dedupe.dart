/// 判断是否同一套房源。
library;

import 'bundle.dart';
import 'entities.dart';
import 'enums.dart';
import 'format.dart';

enum DuplicateTier {
  certain('确定'),
  likely('很可能');

  const DuplicateTier(this.label);
  final String label;
}

class DuplicateFinding {
  const DuplicateFinding(this.listingId, this.tier, this.reasons);

  /// 被判断为同一套的已有房源。
  final String listingId;
  final DuplicateTier tier;

  /// 判断依据，每项一句话。
  final List<String> reasons;

  String get reasonText => reasons.join('、');
}

/// 用来判断是否同一套的信息，可以来自草稿，也可以来自已有房源。
class DedupeSubject {
  const DedupeSubject({
    this.listingId,
    this.rentalType,
    this.communityId,
    this.building,
    this.unit,
    this.roomNo,
    this.roomKind,
    this.roomAreaSqm,
    this.areaSqm,
    this.floor,
    this.monthlyRent,
    this.platformIds = const [],
  });

  factory DedupeSubject.fromBundle(ListingBundle b) => DedupeSubject(
    listingId: b.listing.id,
    rentalType: b.listing.rentalType,
    communityId: b.listing.communityId,
    building: b.listing.building,
    unit: b.listing.unit,
    roomNo: b.listing.roomNo,
    roomKind: b.listing.roomKind,
    roomAreaSqm: b.listing.roomAreaSqm,
    areaSqm: b.listing.areaSqm,
    floor: b.listing.floor,
    monthlyRent: b.lease.monthlyRent,
    platformIds: [
      for (final s in b.sources)
        if (!s.isDeleted && s.platform != null && s.platformItemId != null)
          (s.platform!, s.platformItemId!),
    ],
  );

  final String? listingId;
  final RentalType? rentalType;
  final String? communityId;
  final String? building;
  final String? unit;
  final String? roomNo;
  final RoomKind? roomKind;
  final double? roomAreaSqm;
  final double? areaSqm;
  final int? floor;
  final int? monthlyRent;

  /// 各条来源的平台名称和平台房源编号。
  final List<(String, String)> platformIds;

  bool get _isRoom => rentalType != null && rentalType != RentalType.whole;
}

String _norm(String s) =>
    s.replaceAll(RegExp(r'[\s号栋幢座楼单元室\-#]'), '').toUpperCase();

bool _sameText(String? a, String? b) =>
    a != null && b != null && _norm(a).isNotEmpty && _norm(a) == _norm(b);

/// 比较两套房源，返回证据最强的一档；没有证据时返回空。
DuplicateFinding? compareSubjects(DedupeSubject a, DedupeSubject b) {
  final target = b.listingId ?? '';
  for (final p in a.platformIds) {
    if (b.platformIds.contains(p)) {
      return DuplicateFinding(target, DuplicateTier.certain, [
        '${p.$1}上的房源编号相同',
      ]);
    }
  }
  // 整租与按间出租不视为同一套。
  if (a.rentalType != null && b.rentalType != null && a._isRoom != b._isRoom) {
    return null;
  }
  if (a.communityId == null || a.communityId != b.communityId) return null;

  final bothRooms = a._isRoom && b._isRoom;
  final roomDiffers =
      bothRooms &&
      ((a.roomKind != null && b.roomKind != null && a.roomKind != b.roomKind) ||
          (a.roomAreaSqm != null &&
              b.roomAreaSqm != null &&
              (a.roomAreaSqm! - b.roomAreaSqm!).abs() > 2));
  if (roomDiffers) return null;

  if (_sameText(a.building, b.building) &&
      _sameText(a.unit, b.unit) &&
      _sameText(a.roomNo, b.roomNo)) {
    final sameRoom =
        !bothRooms ||
        (a.roomKind != null &&
            a.roomKind == b.roomKind &&
            a.roomAreaSqm != null &&
            b.roomAreaSqm != null &&
            (a.roomAreaSqm! - b.roomAreaSqm!).abs() <= 0.5);
    if (sameRoom) {
      return DuplicateFinding(target, DuplicateTier.certain, [
        '小区、楼栋、单元、房号全部相同',
        if (bothRooms) '出租的房间相同',
      ]);
    }
  }

  final area = bothRooms ? a.roomAreaSqm : a.areaSqm;
  final otherArea = bothRooms ? b.roomAreaSqm : b.areaSqm;
  if (area == null ||
      otherArea == null ||
      a.floor == null ||
      b.floor == null ||
      a.monthlyRent == null ||
      b.monthlyRent == null) {
    return null;
  }
  final areaDiff = (area - otherArea).abs();
  final base = a.monthlyRent! > b.monthlyRent!
      ? a.monthlyRent!
      : b.monthlyRent!;
  final rentDiff = base == 0
      ? 0.0
      : (a.monthlyRent! - b.monthlyRent!).abs() / base;
  if (areaDiff <= 2 && a.floor == b.floor && rentDiff <= 0.10) {
    final areaLabel = bothRooms ? '房间面积' : '面积';
    return DuplicateFinding(target, DuplicateTier.likely, [
      '同小区',
      areaDiff == 0
          ? '$areaLabel都是 ${formatNumber(area)} 平方米'
          : '$areaLabel相差 ${formatNumber(areaDiff)} 平方米',
      '都在 ${a.floor} 楼',
      rentDiff == 0 ? '月租相同' : '月租相差 ${(rentDiff * 100).round()}%',
    ]);
  }
  return null;
}

/// 在 [existing] 里找出可能与 [subject] 是同一套的房源。
/// [distinct] 里的房源对已被用户确认“不是同一套”，不再提示。
List<DuplicateFinding> findDuplicates(
  DedupeSubject subject,
  Iterable<DedupeSubject> existing, {
  Iterable<DistinctPair> distinct = const [],
}) {
  final out = <DuplicateFinding>[];
  for (final other in existing) {
    if (other.listingId == null || other.listingId == subject.listingId) {
      continue;
    }
    if (subject.listingId != null &&
        distinct.any(
          (d) =>
              !d.isDeleted && d.matches(subject.listingId!, other.listingId!),
        )) {
      continue;
    }
    final f = compareSubjects(subject, other);
    if (f != null) out.add(f);
  }
  out.sort((a, b) => a.tier.index.compareTo(b.tier.index));
  return out;
}
