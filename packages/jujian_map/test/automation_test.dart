import 'package:jujian_core/jujian_core.dart';
import 'package:jujian_map/jujian_map.dart';
import 'package:jujian_store/jujian_store.dart';
import 'package:test/test.dart';

/// 按表给结果的地图服务，并记下每次调用。
class FakeMap implements MapService {
  final addresses = <String, GeoPoint>{};
  final calls = <String>[];
  NearbyStation? station = const NearbyStation(
    name: '陆家嘴',
    point: GeoPoint(121.5, 31.2),
  );
  int routeMinutes = 30;
  bool noRoute = false;
  MapException? failure;

  @override
  Future<GeoPoint?> geocode(String address, {String? city}) async {
    calls.add('geocode $address @$city');
    if (failure != null) throw failure!;
    return addresses[address];
  }

  @override
  Future<RouteResult?> route(
    GeoPoint from,
    GeoPoint to,
    CommuteMode mode, {
    String? city,
    String? destinationCity,
  }) async {
    calls.add('route ${mode.code} $from -> $to');
    if (noRoute) return null;
    return RouteResult(
      minutes: mode == CommuteMode.walking ? 6 : routeMinutes,
      distanceM: 4200,
    );
  }

  final communities = <String, CommunityInfo>{};

  @override
  Future<CommunityInfo?> findCommunity(
    String name, {
    String? city,
    String? districtName,
  }) async {
    calls.add('community $name @$city');
    return communities[name];
  }

  @override
  Future<NearbyStation?> nearestSubway(GeoPoint at) async {
    calls.add('subway $at');
    return station;
  }
}

class Fixture {
  Fixture() {
    var now = DateTime.utc(2026, 12, 29, 8);
    store = Store.memory(
      clock: () => now = now.add(const Duration(seconds: 1)),
    );
    wb = Workbench(store);
    projectId = wb
        .createProject({
          'name': '测试项目',
          'city_code': '310000',
          'city_name': '上海市',
        })
        .$1
        .id;
    map = FakeMap()
      ..addresses['世纪大道100号'] = const GeoPoint(121.506, 31.241)
      ..addresses['张江路1号'] = const GeoPoint(121.6, 31.2)
      ..addresses['甲小区'] = const GeoPoint(121.55, 31.22);
    auto = MapAutomation(wb, map);
  }

  late final Store store;
  late final Workbench wb;
  late final String projectId;
  late final FakeMap map;
  late final MapAutomation auto;

  Resident resident({String? address = '张江路1号', String mode = 'transit'}) =>
      wb.upsertResident(projectId, {
        'name': '小王',
        'destinations': [
          {'name': '公司', 'address': address, 'mode': mode},
        ],
      }).$1;

  String listing({String? address = '世纪大道100号'}) => wb
      .ingest(
        projectId,
        normalizeDraft({
          'title': '甲小区两居',
          'rental_type': 'whole',
          'community': {'name': '甲小区'},
          'address_text': ?address,
          'lease': {'monthly_rent': 650000},
        }),
        origin: SourceOrigin.manual,
        acceptCommunityMatch: true,
      )
      .listingId;

  ListingBundle bundle(String id) => wb.bundle(id)!;
}

void main() {
  test('新房源：定位、补地铁站、算出通勤时长', () async {
    final f = Fixture();
    final r = f.resident();
    final id = f.listing();
    final report = await f.auto.refreshListing(id);

    expect(report.error, isNull);
    expect(report.located, 1);
    expect(report.destinationsLocated, 1);
    expect(report.subways, 1);
    expect(report.commutes, 1);

    final b = f.bundle(id);
    expect(b.listing.lng, 121.506);
    expect(b.listing.lat, 31.241);
    expect(b.listing.subwayStation, '陆家嘴');
    expect(b.listing.subwayWalkMinutes, 6);
    final c = b.commuteOf(r.id, 0)!;
    expect(c.minutes, 30);
    expect(c.distanceM, 4200);
    expect(c.origin, CommuteOrigin.map);
    expect(c.mode, CommuteMode.transit);

    final d = f.wb.context(f.projectId).residents.single.destinations.single;
    expect(d.lng, 121.6);
    expect(f.map.calls, contains('geocode 世纪大道100号 @310000'));
  });

  test('修改记在地图名下，可以撤销', () async {
    final f = Fixture();
    f.resident();
    final id = f.listing();
    await f.auto.refreshListing(id);
    final batches = f.store.batches(listingId: id);
    expect(batches.where((b) => b.actor == Actor.map), isNotEmpty);
  });

  test('已经补全的不再请求', () async {
    final f = Fixture();
    f.resident();
    final id = f.listing();
    await f.auto.refreshListing(id);
    f.map.calls.clear();
    final again = await f.auto.refreshProject(f.projectId);
    expect(again.changedAnything, isFalse);
    expect(f.map.calls, isEmpty);
  });

  test('手动填写的通勤时长和地铁站不被覆盖', () async {
    final f = Fixture();
    final r = f.resident();
    final id = f.listing();
    f.wb.setCommute(id, r.id, 0, 45);
    f.wb.updateListing(id, {'subway_station': '世纪大道'});
    await f.auto.refreshListing(id);
    final b = f.bundle(id);
    expect(b.commuteOf(r.id, 0)!.minutes, 45);
    expect(b.commuteOf(r.id, 0)!.origin, CommuteOrigin.manual);
    expect(b.listing.subwayStation, '世纪大道');
    expect(b.listing.subwayWalkMinutes, isNull);

    // 强制重算也不动手动填写的通勤时长。
    await f.auto.refreshListing(id, force: true);
    expect(f.bundle(id).commuteOf(r.id, 0)!.minutes, 45);
  });

  test('没有地址原文时用小区定位', () async {
    final f = Fixture();
    f.resident();
    final id = f.listing(address: null);
    await f.auto.refreshListing(id);
    expect(f.bundle(id).listing.lng, 121.55);
    expect(f.map.calls, contains('geocode 甲小区 @310000'));
  });

  test('小区有坐标时直接用，不请求', () async {
    final f = Fixture();
    final id = f.listing(address: null);
    f.wb.updateCommunity(f.bundle(id).community!.id, {
      'lng': 121.7,
      'lat': 31.3,
    });
    await f.auto.refreshListing(id);
    expect(f.bundle(id).listing.lng, 121.7);
    expect(f.map.calls.where((c) => c.startsWith('geocode')), isEmpty);
  });

  test('地址找不到：说明原因，不反复查询，之后每次仍然说明', () async {
    final f = Fixture();
    final id = f.listing(address: '查无此地');
    final report = await f.auto.refreshListing(id);
    expect(report.located, 0);
    expect(report.notes, contains(contains('查无此地')));
    f.map.calls.clear();
    final again = await f.auto.refreshProject(f.projectId);
    expect(f.map.calls, isEmpty);
    expect(again.notes, contains(contains('查无此地')));
    // 强制重算会再查一次。
    await f.auto.refreshListing(id, force: true);
    expect(f.map.calls, contains('geocode 查无此地 @310000'));
  });

  test('算不出路线：说明原因，不写通勤时长', () async {
    final f = Fixture();
    final r = f.resident();
    final id = f.listing();
    f.map.noRoute = true;
    final report = await f.auto.refreshListing(id);
    expect(f.bundle(id).commuteOf(r.id, 0), isNull);
    expect(report.notes, isNotEmpty);
  });

  test('服务出错时中断并带回错误，已完成的保留', () async {
    final f = Fixture();
    f.resident();
    final id = f.listing();
    f.map.failure = const MapException(MapErrorKind.invalidKey, 'x 10001');
    final report = await f.auto.refreshListing(id);
    expect(report.error!.kind, MapErrorKind.invalidKey);
    expect(f.bundle(id).listing.lng, isNull);
  });

  test('改了房源地址：坐标清空、地图算出的通勤作废，再补全时按新地址算', () async {
    final f = Fixture();
    final r = f.resident();
    final id = f.listing();
    await f.auto.refreshListing(id);
    f.map.addresses['新地址'] = const GeoPoint(121.9, 31.4);
    f.wb.updateListing(id, {'address_text': '新地址'});
    var b = f.bundle(id);
    expect(b.listing.lng, isNull);
    expect(b.commuteOf(r.id, 0), isNull);

    f.map.routeMinutes = 50;
    await f.auto.refreshListing(id);
    b = f.bundle(id);
    expect(b.listing.lng, 121.9);
    expect(b.commuteOf(r.id, 0)!.minutes, 50);
  });

  test('改了目的地的地址或出行方式：地图算出的通勤作废后重算', () async {
    final f = Fixture();
    final r = f.resident();
    final id = f.listing();
    await f.auto.refreshListing(id);
    final d = f.wb.context(f.projectId).residents.single.destinations.single;
    f.wb.upsertResident(f.projectId, {
      'destinations': [
        {...d.toJson(), 'mode': 'driving'},
      ],
    }, residentId: r.id);
    expect(f.bundle(id).commuteOf(r.id, 0), isNull);
    await f.auto.refreshListing(id);
    expect(f.bundle(id).commuteOf(r.id, 0)!.mode, CommuteMode.driving);
  });

  test('改目的地时手动填写的通勤时长保留', () async {
    final f = Fixture();
    final r = f.resident();
    final id = f.listing();
    f.wb.setCommute(id, r.id, 0, 45);
    f.wb.upsertResident(f.projectId, {
      'destinations': [
        {'name': '公司', 'address': '别处', 'mode': 'transit'},
      ],
    }, residentId: r.id);
    expect(f.bundle(id).commuteOf(r.id, 0)!.minutes, 45);
  });

  test('强制重算：重新定位并重算地图算出的通勤', () async {
    final f = Fixture();
    final r = f.resident();
    final id = f.listing();
    await f.auto.refreshListing(id);
    f.map.routeMinutes = 20;
    f.map.station = const NearbyStation(
      name: '东昌路',
      point: GeoPoint(121.51, 31.23),
    );
    final report = await f.auto.refreshListing(id, force: true);
    expect(report.commutes, 1);
    final b = f.bundle(id);
    expect(b.commuteOf(r.id, 0)!.minutes, 20);
    expect(b.listing.subwayStation, '东昌路');
  });

  test('小区：按名称找到后补上坐标、地址、区县和商圈，房源随小区定位', () async {
    final f = Fixture();
    f.map.communities['甲小区'] = const CommunityInfo(
      point: GeoPoint(121.58, 31.21),
      address: '龙东大道666弄',
      districtCode: '310115',
      districtName: '浦东新区',
      businessArea: '张江',
    );
    final id = f.listing(address: null);
    final report = await f.auto.refreshListing(id);
    expect(report.communities, 1);
    final b = f.bundle(id);
    final c = b.community!;
    expect(c.lng, 121.58);
    expect(c.address, '龙东大道666弄');
    expect(c.districtCode, '310115');
    expect(c.districtName, '浦东新区');
    expect(c.businessArea, '张江');
    expect(c.cityCode, '310000');
    expect(b.listing.lng, 121.58);
    expect(f.map.calls, contains('community 甲小区 @310000'));
    expect(f.map.calls.where((c) => c.startsWith('geocode')), isEmpty);

    // 小区有了坐标之后不再查。
    f.map.calls.clear();
    await f.auto.refreshProject(f.projectId);
    expect(f.map.calls.where((c) => c.startsWith('community')), isEmpty);
  });

  test('小区：已经填过的内容不被覆盖', () async {
    final f = Fixture();
    f.map.communities['甲小区'] = const CommunityInfo(
      point: GeoPoint(121.58, 31.21),
      address: '地图上的地址',
      districtCode: '310115',
      districtName: '浦东新区',
      businessArea: '张江',
    );
    final id = f.listing(address: null);
    final communityId = f.bundle(id).community!.id;
    f.wb.updateCommunity(communityId, {
      'address': '我填的地址',
      'district_name': '闵行区',
      'business_area': '我填的商圈',
    });
    await f.auto.refreshListing(id);
    final c = f.bundle(id).community!;
    expect(c.address, '我填的地址');
    expect(c.districtName, '闵行区');
    expect(c.districtCode, isNull, reason: '区县名称对不上时不填代码');
    expect(c.businessArea, '我填的商圈');
    expect(c.lng, 121.58);
  });

  test('小区：地图上找不到时说明，不反复查询', () async {
    final f = Fixture();
    final id = f.listing();
    final report = await f.auto.refreshListing(id);
    expect(report.communities, 0);
    expect(report.notes, contains(contains('甲小区')));
    f.map.calls.clear();
    await f.auto.refreshListing(id);
    expect(f.map.calls.where((c) => c.startsWith('community')), isEmpty);
  });

  test('附近没有地铁站时不填', () async {
    final f = Fixture();
    final id = f.listing();
    f.map.station = null;
    await f.auto.refreshListing(id);
    expect(f.bundle(id).listing.subwayStation, isNull);
  });
}
