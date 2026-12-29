import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:jujian_app/src/services.dart';
import 'package:jujian_app/src/settings.dart';
import 'package:jujian_core/jujian_core.dart';
import 'package:jujian_map/jujian_map.dart';

class _FakeMap implements MapService {
  MapException? failure;
  int requests = 0;

  @override
  Future<GeoPoint?> geocode(String address, {String? city}) async {
    requests++;
    if (failure != null) throw failure!;
    return const GeoPoint(121.5, 31.2);
  }

  @override
  Future<RouteResult?> route(
    GeoPoint from,
    GeoPoint to,
    CommuteMode mode, {
    String? city,
    String? destinationCity,
  }) async {
    requests++;
    return const RouteResult(minutes: 30, distanceM: 4000);
  }

  @override
  Future<CommunityInfo?> findCommunity(
    String name, {
    String? city,
    String? districtName,
  }) async {
    requests++;
    return null;
  }

  @override
  Future<NearbyStation?> nearestSubway(GeoPoint at) async {
    requests++;
    return const NearbyStation(name: '陆家嘴', point: GeoPoint(121.51, 31.21));
  }
}

class _NoSecretStore implements SecretStore {
  @override
  Future<String?> read(String key) => throw const SecretStoreUnavailable();

  @override
  Future<void> write(String key, String value) =>
      throw const SecretStoreUnavailable();
}

void main() {
  late Directory root;
  late AppServices services;
  late _FakeMap map;
  late String projectId;
  late String residentId;

  AppServices open(SecretStore secrets) =>
      AppServices.open(root, secrets: secrets, mapService: (_) => map);

  String addListing(String address) => services.workbench
      .ingest(
        projectId,
        normalizeDraft({
          'title': '甲小区两居',
          'rental_type': 'whole',
          'address_text': address,
          'lease': {'monthly_rent': 650000},
        }),
        origin: SourceOrigin.manual,
      )
      .listingId;

  void seed() {
    final wb = services.workbench;
    projectId = wb
        .createProject({
          'name': '测试项目',
          'city_code': '310000',
          'city_name': '上海市',
        })
        .$1
        .id;
    residentId = wb
        .upsertResident(projectId, {
          'name': '小王',
          'destinations': [
            {'name': '公司', 'address': '张江路1号', 'mode': 'transit'},
          ],
        })
        .$1
        .id;
  }

  setUp(() {
    root = Directory.systemTemp.createTempSync('jujian_map_test');
    map = _FakeMap();
  });

  tearDown(() async {
    await services.dispose();
    root.deleteSync(recursive: true);
  });

  test('没有密钥时不计算', () async {
    services = open(MemorySecretStore());
    seed();
    await services.map.init();
    final id = addListing('世纪大道100号');
    await services.map.retry();
    expect(services.map.state.configured, isFalse);
    expect(map.requests, 0);
    expect(services.workbench.bundle(id)!.commutes, isEmpty);
  });

  test('填了密钥之后，已有的房源补上通勤时长', () async {
    services = open(MemorySecretStore());
    seed();
    await services.map.init();
    final id = addListing('世纪大道100号');
    expect(await services.map.setKey(' abc '), isTrue);

    final b = services.workbench.bundle(id)!;
    expect(services.map.state.configured, isTrue);
    expect(b.commuteOf(residentId, 0)!.minutes, 30);
    expect(b.commuteOf(residentId, 0)!.origin, CommuteOrigin.map);
    expect(b.listing.subwayStation, '陆家嘴');
  });

  test('新增房源之后自动算出通勤时长', () async {
    final secrets = MemorySecretStore();
    await secrets.write('amap_key', 'abc');
    services = open(secrets);
    seed();
    await services.map.init();
    final id = addListing('世纪大道100号');
    await Future<void>.delayed(const Duration(milliseconds: 1200));
    while (services.map.state.running) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    expect(
      services.workbench.bundle(id)!.commuteOf(residentId, 0)!.minutes,
      30,
    );
  });

  test('密钥无效时说明原因并停下，换密钥后恢复', () async {
    services = open(MemorySecretStore());
    seed();
    await services.map.init();
    final id = addListing('世纪大道100号');
    map.failure = const MapException(
      MapErrorKind.invalidKey,
      'INVALID_USER_KEY 10001',
    );
    await services.map.setKey('bad');
    expect(services.map.state.error, contains('10001'));
    final after = map.requests;

    // 停下之后，数据再变化也不再请求。
    addListing('别处');
    await Future<void>.delayed(const Duration(milliseconds: 1200));
    expect(map.requests, after);

    map.failure = null;
    await services.map.setKey('good');
    expect(services.map.state.error, isNull);
    expect(
      services.workbench.bundle(id)!.commuteOf(residentId, 0)!.minutes,
      30,
    );
  });

  test('清除密钥之后不再计算', () async {
    services = open(MemorySecretStore());
    seed();
    await services.map.init();
    await services.map.setKey('abc');
    await services.map.setKey(null);
    expect(services.map.state.configured, isFalse);
    final before = map.requests;
    addListing('世纪大道100号');
    await services.map.retry();
    expect(map.requests, before);
  });

  test('密钥没有地方保存时说明原因', () async {
    services = open(_NoSecretStore());
    await services.map.init();
    expect(await services.map.setKey('abc'), isFalse);
    expect(services.map.state.noSecretStore, isTrue);
    expect(services.map.state.configured, isFalse);
  });

  test('重新计算一套房源', () async {
    services = open(MemorySecretStore());
    seed();
    await services.map.init();
    final id = addListing('世纪大道100号');
    await services.map.setKey('abc');
    final report = await services.map.recompute(id);
    expect(report!.error, isNull);
    expect(report.commutes, 1);
  });
}
