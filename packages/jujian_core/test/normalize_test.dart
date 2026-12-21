import 'package:jujian_core/jujian_core.dart';
import 'package:test/test.dart';

import 'fixtures.dart';

void main() {
  group('文字说法', () {
    test('户型', () {
      expect(parseLayout('两室一厅一卫'), (
        bedrooms: 2,
        livingRooms: 1,
        bathrooms: 1,
      ));
      expect(parseLayout('3房2厅'), (
        bedrooms: 3,
        livingRooms: 2,
        bathrooms: null,
      ));
      expect(parseLayout('１居'), (
        bedrooms: 1,
        livingRooms: null,
        bathrooms: null,
      ));
      expect(parseLayout('朝南'), isNull);
    });

    test('押几付几', () {
      expect(parseDepositPay('押一付三'), (depositMonths: 1, payCycleMonths: 3));
      expect(parseDepositPay('押2付1'), (depositMonths: 2, payCycleMonths: 1));
      expect(parseDepositPay('付三押一'), (depositMonths: 1, payCycleMonths: 3));
      expect(parseDepositPay('月付'), isNull);
    });

    test('小数字和金额', () {
      expect(parseSmallNumber('十二'), 12);
      expect(parseSmallNumber('二十'), 20);
      expect(parseSmallNumber('两'), 2);
      expect(parseSmallNumber('abc'), isNull);
      expect(parseYuan('6500'), 650000);
      expect(parseYuan('6,500.5'), 650050);
      expect(parseYuan('0.62'), 62);
      expect(parseYuan('六千'), isNull);
      expect(formatMoney(650050), '6500.5 元');
      expect(formatMoney(650000), '6500 元');
      expect(formatYuan(62), '0.62');
    });
  });

  group('认小区', () {
    final existing = [
      community('c1', '阳光花园', {
        'district_name': '浦东新区',
        'aliases': ['阳光苑'],
      }),
      community('c2', '锦绣家园', {
        'district_name': '闵行区',
        'lng': 121.4000,
        'lat': 31.1000,
      }),
    ];
    CommunityMatch? match(
      String name, {
      String? district,
      double? lng,
      double? lat,
    }) => matchCommunity(
      CommunityQuery(name: name, districtName: district, lng: lng, lat: lat),
      existing,
    );

    test('名称规整去掉通用后缀和分区字样', () {
      expect(normalizeCommunityName('阳光花园二期'), '阳光');
      expect(normalizeCommunityName('阳光花园（南区）'), '阳光');
      expect(normalizeCommunityName('ＡＢＣ小区'), 'ABC');
      expect(normalizeCommunityName('花园'), '花园');
    });

    test('名称和区县相同直接对应', () {
      final m = match('阳光花园', district: '浦东新区')!;
      expect(m.community.id, 'c1');
      expect(m.kind, CommunityMatchKind.exact);
      expect(m.kind.needsConfirm, isFalse);
    });

    test('区县不同不对应', () {
      expect(match('阳光花园', district: '徐汇区'), isNull);
    });

    test('别名相同直接对应', () {
      expect(match('阳光苑')!.kind, CommunityMatchKind.alias);
    });

    test('规整后相同需要确认', () {
      final m = match('阳光花园二期')!;
      expect(m.kind, CommunityMatchKind.normalized);
      expect(m.kind.needsConfirm, isTrue);
    });

    test('位置相近且名称相似需要确认，远了不算', () {
      final near = match('锦绣新家园', lng: 121.4005, lat: 31.1005)!;
      expect(near.community.id, 'c2');
      expect(near.kind, CommunityMatchKind.nearby);
      expect(match('锦绣新家园', lng: 121.5, lat: 31.2), isNull);
      expect(match('完全不同', lng: 121.4005, lat: 31.1005), isNull);
    });

    test('距离计算', () {
      expect(distanceMeters(121.4, 31.1, 121.4, 31.101), closeTo(111, 2));
    });
  });

  group('判断是否同一套', () {
    DedupeSubject s(
      String id, {
      RentalType? type = RentalType.whole,
      String? communityId = 'c1',
      String? building,
      String? unit,
      String? roomNo,
      RoomKind? roomKind,
      double? roomArea,
      double? area,
      int? floor,
      int? rent,
      List<(String, String)> platformIds = const [],
    }) => DedupeSubject(
      listingId: id,
      rentalType: type,
      communityId: communityId,
      building: building,
      unit: unit,
      roomNo: roomNo,
      roomKind: roomKind,
      roomAreaSqm: roomArea,
      areaSqm: area,
      floor: floor,
      monthlyRent: rent,
      platformIds: platformIds,
    );

    test('平台和房源编号相同是确定', () {
      final f = compareSubjects(
        s('a', communityId: null, platformIds: [('示例平台', '123')]),
        s('b', communityId: 'c9', platformIds: [('示例平台', '123')]),
      )!;
      expect(f.tier, DuplicateTier.certain);
      expect(f.listingId, 'b');
    });

    test('小区、楼栋、单元、房号全部相同是确定', () {
      final f = compareSubjects(
        s('a', building: '3号楼', unit: '2单元', roomNo: '501'),
        s('b', building: '3', unit: '2', roomNo: '501室'),
      )!;
      expect(f.tier, DuplicateTier.certain);
      expect(
        compareSubjects(
          s('a', building: '3', unit: '2', roomNo: '501'),
          s('b', building: '3', unit: '2', roomNo: '502'),
        ),
        isNull,
      );
    });

    test('同一套房里的不同房间不是同一套', () {
      final base = (building: '3', unit: '2', roomNo: '501');
      DedupeSubject room(String id, RoomKind kind, double area) => s(
        id,
        type: RentalType.sharedRoom,
        building: base.building,
        unit: base.unit,
        roomNo: base.roomNo,
        roomKind: kind,
        roomArea: area,
      );
      expect(
        compareSubjects(
          room('a', RoomKind.master, 20),
          room('b', RoomKind.secondary, 12),
        ),
        isNull,
      );
      expect(
        compareSubjects(
          room('a', RoomKind.master, 20),
          room('b', RoomKind.master, 20),
        )!.tier,
        DuplicateTier.certain,
      );
    });

    test('整租与合租单间不视为同一套', () {
      expect(
        compareSubjects(
          s('a', area: 78, floor: 5, rent: 650000),
          s('b', type: RentalType.sharedRoom, area: 78, floor: 5, rent: 650000),
        ),
        isNull,
      );
    });

    test('同小区、面积相近、楼层相同、月租相近是很可能，并写明依据', () {
      final f = compareSubjects(
        s('a', area: 78, floor: 5, rent: 650000),
        s('b', area: 78, floor: 5, rent: 630000),
      )!;
      expect(f.tier, DuplicateTier.likely);
      expect(f.reasonText, '同小区、面积都是 78 平方米、都在 5 楼、月租相差 3%');
      expect(
        compareSubjects(
          s('a', area: 78, floor: 5, rent: 650000),
          s('b', area: 81, floor: 5, rent: 650000),
        ),
        isNull,
      );
      expect(
        compareSubjects(
          s('a', area: 78, floor: 5, rent: 650000),
          s('b', area: 78, floor: 6, rent: 650000),
        ),
        isNull,
      );
      expect(
        compareSubjects(
          s('a', area: 78, floor: 5, rent: 650000),
          s('b', area: 78, floor: 5, rent: 550000),
        ),
        isNull,
      );
      expect(
        compareSubjects(
          s('a', area: 78, floor: 5, rent: 650000),
          s('b', communityId: 'c2', area: 78, floor: 5, rent: 650000),
        ),
        isNull,
      );
    });

    test('确认过不是同一套的不再提示，确定档排在前面', () {
      final subject = s(
        'a',
        area: 78,
        floor: 5,
        rent: 650000,
        platformIds: [('p', '1')],
      );
      final others = [
        s('b', area: 78, floor: 5, rent: 650000),
        s('c', communityId: 'c7', platformIds: [('p', '1')]),
        s('d', area: 78, floor: 5, rent: 650000),
      ];
      final pair = DistinctPair(
        id: 'x',
        createdAt: t0,
        updatedAt: t0,
        listingAId: 'd',
        listingBId: 'a',
      );
      final found = findDuplicates(subject, others, distinct: [pair]);
      expect(found.map((f) => f.listingId), ['c', 'b']);
    });
  });
}
