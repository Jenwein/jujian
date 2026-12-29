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

  group('判断是否同一套：有迹象', () {
    DedupeSubject subject(
      String? id, {
      Set<String> publisherKeys = const {},
      int? bedrooms = 2,
      List<String> imageHashes = const [],
      List<String> texts = const [],
      String communityId = 'c1',
    }) => DedupeSubject(
      listingId: id,
      rentalType: RentalType.whole,
      communityId: communityId,
      bedrooms: bedrooms,
      publisherKeys: publisherKeys,
      imageHashes: imageHashes,
      texts: texts,
    );

    test('发布者的电话相同且户型相同', () {
      final keys = publisherKeysOf(phone: '138-0000 1234');
      expect(keys, {'phone:13800001234'});
      final f = compareSubjects(
        subject(null, publisherKeys: keys),
        subject('b', publisherKeys: publisherKeysOf(phone: '13800001234')),
      );
      expect(f?.tier, DuplicateTier.sign);
      expect(f?.reasons, ['同小区', '发布者的电话相同，户型相同']);
      // 户型不同，或者不在同一个小区，不算。
      expect(
        compareSubjects(
          subject(null, publisherKeys: keys),
          subject('b', publisherKeys: keys, bedrooms: 3),
        ),
        isNull,
      );
      expect(
        compareSubjects(
          subject(null, publisherKeys: keys),
          subject('b', publisherKeys: keys, communityId: 'c2'),
        ),
        isNull,
      );
    });

    test('平台账号要在同一个平台上才算相同', () {
      final a = publisherKeysOf(platform: '甲平台', platformAccount: 'u1');
      final b = publisherKeysOf(platform: '乙平台', platformAccount: 'u1');
      expect(
        compareSubjects(
          subject(null, publisherKeys: a),
          subject('b', publisherKeys: a),
        )?.reasons.last,
        '发布者的平台账号相同，户型相同',
      );
      expect(
        compareSubjects(
          subject(null, publisherKeys: a),
          subject('b', publisherKeys: b),
        ),
        isNull,
      );
    });

    test('感知哈希：明暗关系相同的图片哈希相同，相差几位以内算同一张', () {
      final gray = [for (var i = 0; i < 72; i++) (i * 37) % 251];
      final brighter = [for (final g in gray) g + 3];
      final hash = perceptualHash(gray);
      expect(hash, hasLength(16));
      expect(perceptualHash(brighter), hash);
      expect(hashDistance(hash, hash), 0);
      expect(hashDistance('0000000000000000', '000000000000000f'), 4);
      expect(hashDistance('zz', hash), isNull);

      expect(samePhotoCount(['a5a5a5a5a5a5a5a5'], ['a5a5a5a5a5a5a5a4']), 1);
      expect(samePhotoCount(['a5a5a5a5a5a5a5a5'], ['5a5a5a5a5a5a5a5a']), 0);
      // 纯色图的哈希不参与比较。
      expect(samePhotoCount(['0000000000000000'], ['0000000000000000']), 0);

      final f = compareSubjects(
        subject(null, imageHashes: ['a5a5a5a5a5a5a5a5', '0123456789abcdef']),
        subject('b', imageHashes: ['0123456789abcdee', 'a5a5a5a5a5a5a5a5']),
      );
      expect(f?.reasons, ['同小区', '有 2 张相同的照片']);
    });

    test('描述文字高度相似', () {
      const a = '明月新村南北通透两室一厅，近地铁九号线，拎包入住，家电齐全，随时看房。';
      const b = '明月新村 南北通透两室一厅,近地铁九号线,拎包入住,家电齐全,随时可看房!';
      const c = '望春园精装一居室，朝南带阳台，楼下就是菜场和公交站，押一付三可谈。';
      expect(textSimilarity(a, a), 1);
      expect(textSimilarity(a, b), greaterThan(0.8));
      expect(textSimilarity(a, c), lessThan(0.2));
      final f = compareSubjects(
        subject(null, texts: [a]),
        subject('b', texts: [c, b]),
      );
      expect(f?.tier, DuplicateTier.sign);
      expect(f?.reasons.last, startsWith('描述文字有'));
      // 太短的文字不比。
      expect(
        compareSubjects(
          subject(null, texts: ['两室一厅']),
          subject('b', texts: ['两室一厅']),
        ),
        isNull,
      );
    });

    test('证据更强的一档优先', () {
      final keys = publisherKeysOf(phone: '13800001234');
      final f = compareSubjects(
        DedupeSubject(
          rentalType: RentalType.whole,
          communityId: 'c1',
          areaSqm: 78,
          floor: 5,
          monthlyRent: 650000,
          bedrooms: 2,
          publisherKeys: keys,
        ),
        DedupeSubject(
          listingId: 'b',
          rentalType: RentalType.whole,
          communityId: 'c1',
          areaSqm: 78,
          floor: 5,
          monthlyRent: 660000,
          bedrooms: 2,
          publisherKeys: keys,
        ),
      );
      expect(f?.tier, DuplicateTier.likely);
    });
  });
}
