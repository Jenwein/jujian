import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:jujian_core/jujian_core.dart';
import 'package:jujian_map/jujian_map.dart';
import 'package:test/test.dart';

/// 按路径给出固定返回的高德服务，并记下收到的请求。
class FakeAmap {
  FakeAmap(this.responses);
  final Map<String, Object?> responses;
  final requests = <Uri>[];

  AmapService service() => AmapService(
    'test-key',
    minInterval: Duration.zero,
    client: MockClient((request) async {
      requests.add(request.url);
      final body = responses[request.url.path];
      if (body == null) return http.Response('not found', 404);
      return http.Response.bytes(
        utf8.encode(jsonEncode(body)),
        200,
        headers: {'content-type': 'application/json'},
      );
    }),
  );
}

const _a = GeoPoint(121.505, 31.2352);
const _b = GeoPoint(121.4737, 31.2304);

void main() {
  group('地址解析', () {
    test('取第一个结果的坐标，请求带上密钥和城市', () async {
      final amap = FakeAmap({
        '/v3/geocode/geo': {
          'status': '1',
          'infocode': '10000',
          'geocodes': [
            {'location': '121.506616,31.241159'},
            {'location': '121.507572,31.234583'},
          ],
        },
      });
      final point = await amap.service().geocode('世纪大道100号', city: '310000');
      expect(point, const GeoPoint(121.506616, 31.241159));
      final q = amap.requests.single.queryParameters;
      expect(q['key'], 'test-key');
      expect(q['address'], '世纪大道100号');
      expect(q['city'], '310000');
    });

    test('认不出的地址返回空', () async {
      final amap = FakeAmap({
        '/v3/geocode/geo': {
          'status': '0',
          'info': 'ENGINE_RESPONSE_DATA_ERROR',
          'infocode': '30001',
        },
      });
      expect(await amap.service().geocode('不存在的地方'), isNull);
    });

    test('没有结果时返回空', () async {
      final amap = FakeAmap({
        '/v3/geocode/geo': {'status': '1', 'infocode': '10000', 'geocodes': []},
      });
      expect(await amap.service().geocode('某处'), isNull);
    });
  });

  group('错误', () {
    Future<MapErrorKind> kindOf(Map<String, Object?> body) async {
      final amap = FakeAmap({'/v3/geocode/geo': body});
      try {
        await amap.service().geocode('某处');
      } on MapException catch (e) {
        return e.kind;
      }
      fail('应当报错');
    }

    test('密钥无效', () async {
      expect(
        await kindOf({
          'status': '0',
          'info': 'INVALID_USER_KEY',
          'infocode': '10001',
        }),
        MapErrorKind.invalidKey,
      );
    });

    test('密钥类型不对', () async {
      expect(
        await kindOf({
          'status': '0',
          'info': 'USERKEY_PLAT_NOMATCH',
          'infocode': '10009',
        }),
        MapErrorKind.invalidKey,
      );
    });

    test('超过限额', () async {
      expect(
        await kindOf({
          'status': '0',
          'info': 'DAILY_QUERY_OVER_LIMIT',
          'infocode': '10003',
        }),
        MapErrorKind.quota,
      );
      expect(
        await kindOf({
          'status': '0',
          'info': 'CUQPS_HAS_EXCEEDED_THE_LIMIT',
          'infocode': '10021',
        }),
        MapErrorKind.quota,
      );
    });

    test('其他错误', () async {
      expect(
        await kindOf({
          'status': '0',
          'info': 'INVALID_PARAMS',
          'infocode': '20000',
        }),
        MapErrorKind.service,
      );
    });

    test('服务不是 200', () async {
      final service = FakeAmap({}).service();
      expect(
        () => service.geocode('某处'),
        throwsA(
          isA<MapException>().having(
            (e) => e.kind,
            'kind',
            MapErrorKind.service,
          ),
        ),
      );
    });

    test('连不上', () async {
      final service = AmapService(
        'k',
        minInterval: Duration.zero,
        client: MockClient((_) async => throw http.ClientException('断了')),
      );
      expect(
        () => service.geocode('某处'),
        throwsA(
          isA<MapException>().having(
            (e) => e.kind,
            'kind',
            MapErrorKind.network,
          ),
        ),
      );
    });
  });

  group('路线', () {
    test('公交地铁取第一个方案，秒换算成分钟', () async {
      final amap = FakeAmap({
        '/v3/direction/transit/integrated': {
          'status': '1',
          'infocode': '10000',
          'route': {
            'distance': '3509',
            'transits': [
              {'duration': '2076', 'distance': '4598'},
              {'duration': '2154', 'distance': '4173'},
            ],
          },
        },
      });
      final r = await amap.service().route(
        _a,
        _b,
        CommuteMode.transit,
        city: '310000',
      );
      expect(r!.minutes, 35);
      expect(r.distanceM, 4598);
      final q = amap.requests.single.queryParameters;
      expect(q['origin'], '121.505,31.2352');
      expect(q['destination'], '121.4737,31.2304');
      expect(q['city'], '310000');
    });

    test('公交地铁没有方案时按步行算', () async {
      final amap = FakeAmap({
        '/v3/direction/transit/integrated': {
          'status': '1',
          'infocode': '10000',
          'route': {'distance': '128', 'transits': []},
        },
        '/v3/direction/walking': {
          'status': '1',
          'infocode': '10000',
          'route': {
            'paths': [
              {'distance': '150', 'duration': '120'},
            ],
          },
        },
      });
      final r = await amap.service().route(
        _a,
        _b,
        CommuteMode.transit,
        city: '上海',
      );
      expect(r!.minutes, 2);
      expect(r.distanceM, 150);
    });

    test('公交地铁没有城市时不请求', () async {
      final amap = FakeAmap({});
      expect(await amap.service().route(_a, _b, CommuteMode.transit), isNull);
      expect(amap.requests, isEmpty);
    });

    test('驾车和步行', () async {
      final amap = FakeAmap({
        '/v3/direction/driving': {
          'status': '1',
          'infocode': '10000',
          'route': {
            'paths': [
              {'distance': '4878', 'duration': '902'},
            ],
          },
        },
        '/v3/direction/walking': {
          'status': '1',
          'infocode': '10000',
          'route': {
            'paths': [
              {'distance': '4030', 'duration': '3224'},
            ],
          },
        },
      });
      final s = amap.service();
      expect((await s.route(_a, _b, CommuteMode.driving))!.minutes, 15);
      expect((await s.route(_a, _b, CommuteMode.walking))!.minutes, 54);
    });

    test('骑行', () async {
      final amap = FakeAmap({
        '/v4/direction/bicycling': {
          'errcode': 0,
          'errmsg': 'OK',
          'data': {
            'paths': [
              {'distance': 6654, 'duration': 1597},
            ],
          },
        },
      });
      final r = await amap.service().route(_a, _b, CommuteMode.cycling);
      expect(r!.minutes, 27);
      expect(r.distanceM, 6654);
    });

    test('骑行超出范围返回空', () async {
      final amap = FakeAmap({
        '/v4/direction/bicycling': {
          'errcode': 30007,
          'errmsg': 'RESULTS_ARE_EMPTY',
        },
      });
      expect(await amap.service().route(_a, _b, CommuteMode.cycling), isNull);
    });

    test('不到一分钟的记一分钟', () async {
      final amap = FakeAmap({
        '/v3/direction/walking': {
          'status': '1',
          'infocode': '10000',
          'route': {
            'paths': [
              {'distance': '10', 'duration': '8'},
            ],
          },
        },
      });
      final r = await amap.service().route(_a, _b, CommuteMode.walking);
      expect(r!.minutes, 1);
    });
  });

  group('找小区', () {
    const regeo = {
      'status': '1',
      'infocode': '10000',
      'regeocode': {
        'addressComponent': {
          'district': '浦东新区',
          'adcode': '310115',
          'businessAreas': [
            {'name': '张江', 'location': '121.61,31.20'},
          ],
        },
      },
    };

    test('取名称对得上的住宅小区，再反查区县代码和商圈', () async {
      final amap = FakeAmap({
        '/v3/place/text': {
          'status': '1',
          'infocode': '10000',
          'pois': [
            {
              'name': '别的花园',
              'location': '121.1,31.1',
              'address': '甲路1号',
              'adname': '闵行区',
            },
            {
              'name': '汤臣豪园',
              'location': '121.584512,31.209484',
              'address': '龙东大道666弄1-72号',
              'adname': '浦东新区',
            },
          ],
        },
        '/v3/geocode/regeo': regeo,
      });
      final c = await amap.service().findCommunity('汤臣豪园', city: '310000');
      expect(c!.point, const GeoPoint(121.584512, 31.209484));
      expect(c.address, '龙东大道666弄1-72号');
      expect(c.districtName, '浦东新区');
      expect(c.districtCode, '310115');
      expect(c.businessArea, '张江');
      final q = amap.requests.first.queryParameters;
      expect(q['types'], '120300');
      expect(q['city'], '310000');
      expect(q['citylimit'], 'true');
    });

    test('同名小区优先取已知区县里的', () async {
      final amap = FakeAmap({
        '/v3/place/text': {
          'status': '1',
          'infocode': '10000',
          'pois': [
            {'name': '阳光花园', 'location': '121.1,31.1', 'adname': '闵行区'},
            {'name': '阳光花园', 'location': '121.2,31.2', 'adname': '宝山区'},
          ],
        },
        '/v3/geocode/regeo': regeo,
      });
      final c = await amap.service().findCommunity('阳光花园', districtName: '宝山区');
      expect(c!.point, const GeoPoint(121.2, 31.2));
    });

    test('没有名称对得上的小区时改用地址解析，都没有时返回空', () async {
      final amap = FakeAmap({
        '/v3/place/text': {
          'status': '1',
          'infocode': '10000',
          'pois': [
            {'name': '完全不相干', 'location': '121.1,31.1'},
          ],
        },
        '/v3/geocode/geo': {
          'status': '1',
          'infocode': '10000',
          'geocodes': [
            {'location': '121.3,31.3'},
          ],
        },
        '/v3/geocode/regeo': {
          'status': '1',
          'infocode': '10000',
          'regeocode': {
            'addressComponent': {
              'district': '达拉特旗',
              'adcode': '150621',
              'businessAreas': [[]],
            },
          },
        },
      });
      final c = await amap.service().findCommunity('某小区', city: '上海');
      expect(c!.point, const GeoPoint(121.3, 31.3));
      expect(c.address, isNull);
      expect(c.businessArea, isNull);
      expect(c.districtCode, '150621');

      final none = FakeAmap({
        '/v3/place/text': {'status': '1', 'infocode': '10000', 'pois': []},
        '/v3/geocode/geo': {
          'status': '0',
          'info': 'ENGINE_RESPONSE_DATA_ERROR',
          'infocode': '30001',
        },
      });
      expect(await none.service().findCommunity('某小区'), isNull);
    });
  });

  group('最近地铁站', () {
    test('取最近的出入口，站名去掉出入口字样', () async {
      final amap = FakeAmap({
        '/v3/place/around': {
          'status': '1',
          'infocode': '10000',
          'pois': [
            {
              'name': '陆家嘴地铁站8号口',
              'location': '121.503475,31.235077',
              'distance': '145',
              'address': '14号线',
            },
            {'name': '陆家嘴地铁站7号口', 'location': '121.503222,31.236307'},
          ],
        },
      });
      final s = await amap.service().nearestSubway(_a);
      expect(s!.name, '陆家嘴');
      expect(s.point, const GeoPoint(121.503475, 31.235077));
      final q = amap.requests.single.queryParameters;
      expect(q['types'], '150500');
      expect(q['sortrule'], 'distance');
    });

    test('附近没有地铁站', () async {
      final amap = FakeAmap({
        '/v3/place/around': {'status': '1', 'infocode': '10000', 'pois': []},
      });
      expect(await amap.service().nearestSubway(_a), isNull);
    });

    test('站名的几种写法', () {
      expect(AmapService.stationName('陆家嘴(地铁站)'), '陆家嘴');
      expect(AmapService.stationName('陆家嘴地铁站出入口'), '陆家嘴');
      expect(AmapService.stationName('人民广场（地铁站）'), '人民广场');
    });
  });
}
