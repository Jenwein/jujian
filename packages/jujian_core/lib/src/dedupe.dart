/// 判断是否同一套房源。
library;

import 'language.dart';
import 'normalize.dart';
import 'bundle.dart';
import 'entities.dart';
import 'enums.dart';
import 'format.dart';

enum DuplicateTier {
  certain('确定'),
  likely('很可能'),
  sign('有迹象');

  const DuplicateTier(this.zhLabel);
  final String zhLabel;
  String get label => term(zhLabel);
}

class DuplicateFinding {
  const DuplicateFinding(this.listingId, this.tier, this.reasons);

  /// 被判断为同一套的已有房源。
  final String listingId;
  final DuplicateTier tier;

  /// 判断依据，每项一句话。
  final List<String> reasons;

  String get reasonText => reasons.join(tr('、', ', '));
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
    this.bedrooms,
    this.livingRooms,
    this.bathrooms,
    this.publisherKeys = const {},
    this.imageHashes = const [],
    this.texts = const [],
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
    bedrooms: b.listing.bedrooms,
    livingRooms: b.listing.livingRooms,
    bathrooms: b.listing.bathrooms,
    publisherKeys: {
      for (final s in b.sources)
        if (!s.isDeleted && s.publisherContactId != null)
          for (final c in b.contacts)
            if (c.id == s.publisherContactId)
              ...publisherKeysOf(
                phone: c.phone,
                platform: s.platform,
                platformAccount: c.platformAccount,
              ),
    },
    imageHashes: [
      for (final a in b.attachments)
        if (!a.isDeleted && a.perceptualHash != null) a.perceptualHash!,
    ],
    texts: [
      for (final s in b.sources)
        if (!s.isDeleted && s.rawText != null) s.rawText!,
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

  final int? bedrooms;
  final int? livingRooms;
  final int? bathrooms;

  /// 发布者的电话和平台账号，写法见 [publisherKeysOf]。
  final Set<String> publisherKeys;

  /// 各张图片的感知哈希，见 [perceptualHash]。
  final List<String> imageHashes;

  /// 各条来源的描述原文。
  final List<String> texts;

  bool get _isRoom => rentalType != null && rentalType != RentalType.whole;
}

/// 发布者的电话和平台账号写成可以直接比较的键。电话只留数字；
/// 平台账号带上平台名称，不同平台上的同名账号不算同一个。
Set<String> publisherKeysOf({
  String? phone,
  String? platform,
  String? platformAccount,
}) {
  final digits = phone?.replaceAll(RegExp(r'\D'), '') ?? '';
  final account = platformAccount?.trim() ?? '';
  return {
    if (digits.length >= 7) 'phone:$digits',
    if (account.isNotEmpty) 'account:${platform?.trim() ?? ''}:$account',
  };
}

/// 图片的感知哈希：把图片缩成 9×8 的灰度图，逐行比较相邻两格的明暗，
/// 得到 64 位，写成 16 位十六进制。[gray] 是按行排列的 72 个灰度值。
String perceptualHash(List<int> gray) {
  if (gray.length != 72) {
    throw ArgumentError('需要 9×8 共 72 个灰度值');
  }
  final out = StringBuffer();
  var nibble = 0;
  var bits = 0;
  for (var y = 0; y < 8; y++) {
    for (var x = 0; x < 8; x++) {
      nibble = (nibble << 1) | (gray[y * 9 + x] > gray[y * 9 + x + 1] ? 1 : 0);
      if (++bits == 4) {
        out.write(nibble.toRadixString(16));
        nibble = 0;
        bits = 0;
      }
    }
  }
  return out.toString();
}

/// 两个感知哈希有多少位不同；写法不对时返回空。
int? hashDistance(String a, String b) {
  if (a.length != 16 || b.length != 16) return null;
  var diff = 0;
  for (var i = 0; i < 16; i++) {
    final x = int.tryParse(a[i], radix: 16);
    final y = int.tryParse(b[i], radix: 16);
    if (x == null || y == null) return null;
    var v = x ^ y;
    while (v != 0) {
      diff += v & 1;
      v >>= 1;
    }
  }
  return diff;
}

/// 两张图片算同一张照片时，感知哈希至多相差的位数。
const samePhotoDistance = 4;

/// 明暗几乎没有变化的图片（纯色图、占位图）的哈希不参与比较。
bool _flatHash(String h) {
  var ones = 0;
  for (var i = 0; i < h.length; i++) {
    var v = int.tryParse(h[i], radix: 16) ?? 0;
    while (v != 0) {
      ones += v & 1;
      v >>= 1;
    }
  }
  return ones < 8 || ones > 56;
}

/// 两组图片里相同照片的张数。
int samePhotoCount(List<String> a, List<String> b) {
  final used = <int>{};
  var n = 0;
  for (final x in a) {
    if (_flatHash(x)) continue;
    for (var i = 0; i < b.length; i++) {
      if (used.contains(i) || _flatHash(b[i])) continue;
      final d = hashDistance(x, b[i]);
      if (d != null && d <= samePhotoDistance) {
        used.add(i);
        n++;
        break;
      }
    }
  }
  return n;
}

/// 描述文字比较前去掉空白、标点和符号。
String _plain(String text) =>
    text.replaceAll(RegExp(r'[\s\p{P}\p{S}]', unicode: true), '');

/// 描述文字算高度相似的相似度下限，以及参与比较的文字至少有多少个字。
const similarTextThreshold = 0.8;
const similarTextMinLength = 20;

double _bestTextSimilarity(List<String> a, List<String> b) {
  final ys = [
    for (final y in b)
      if (_plain(y).length >= similarTextMinLength) _plain(y),
  ];
  var best = 0.0;
  for (final raw in a) {
    final x = _plain(raw);
    if (x.length < similarTextMinLength) continue;
    for (final y in ys) {
      final s = textSimilarity(x, y);
      if (s > best) best = s;
    }
  }
  return best;
}

/// “有迹象”一档的依据：发布者相同且户型相同、有相同的照片、描述文字高度相似。
List<String> _signs(DedupeSubject a, DedupeSubject b) {
  final sameLayout =
      a.bedrooms != null &&
      a.bedrooms == b.bedrooms &&
      (a.livingRooms == null ||
          b.livingRooms == null ||
          a.livingRooms == b.livingRooms) &&
      (a.bathrooms == null ||
          b.bathrooms == null ||
          a.bathrooms == b.bathrooms);
  final keys = a.publisherKeys.intersection(b.publisherKeys);
  final photos = samePhotoCount(a.imageHashes, b.imageHashes);
  final similarity = _bestTextSimilarity(a.texts, b.texts);
  return [
    if (sameLayout && keys.any((k) => k.startsWith('phone:')))
      tr('发布者的电话相同，户型相同', 'Same publisher phone and same layout')
    else if (sameLayout && keys.isNotEmpty)
      tr('发布者的平台账号相同，户型相同', 'Same publisher account and same layout'),
    if (photos > 0) tr('有 $photos 张相同的照片', '$photos identical photos'),
    if (similarity >= similarTextThreshold)
      tr(
        '描述文字有 ${(similarity * 100).round()}% 相同',
        'Descriptions are ${(similarity * 100).round()}% alike',
      ),
  ];
}

DuplicateFinding? _signFinding(DedupeSubject a, DedupeSubject b) {
  final signs = _signs(a, b);
  if (signs.isEmpty) return null;
  return DuplicateFinding(b.listingId ?? '', DuplicateTier.sign, [
    tr('同小区', 'Same community'),
    ...signs,
  ]);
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
        tr('${p.$1}上的房源编号相同', 'Same listing number on ${p.$1}'),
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
        tr('小区、楼栋、单元、房号全部相同', 'Same community, building, unit and room number'),
        if (bothRooms) tr('出租的房间相同', 'Same room for rent'),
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
    return _signFinding(a, b);
  }
  final areaDiff = (area - otherArea).abs();
  final base = a.monthlyRent! > b.monthlyRent!
      ? a.monthlyRent!
      : b.monthlyRent!;
  final rentDiff = base == 0
      ? 0.0
      : (a.monthlyRent! - b.monthlyRent!).abs() / base;
  if (areaDiff <= 2 && a.floor == b.floor && rentDiff <= 0.10) {
    final areaLabel = bothRooms ? tr('房间面积', 'Room area') : tr('面积', 'Area');
    return DuplicateFinding(target, DuplicateTier.likely, [
      tr('同小区', 'Same community'),
      areaDiff == 0
          ? tr(
              '$areaLabel都是 ${formatNumber(area)} 平方米',
              '$areaLabel both ${formatNumber(area)} m²',
            )
          : tr(
              '$areaLabel相差 ${formatNumber(areaDiff)} 平方米',
              '$areaLabel differs by ${formatNumber(areaDiff)} m²',
            ),
      tr('都在 ${a.floor} 楼', 'Both on floor ${a.floor}'),
      rentDiff == 0
          ? tr('月租相同', 'Same rent')
          : tr(
              '月租相差 ${(rentDiff * 100).round()}%',
              'Rent differs by ${(rentDiff * 100).round()}%',
            ),
    ]);
  }
  return _signFinding(a, b);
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
