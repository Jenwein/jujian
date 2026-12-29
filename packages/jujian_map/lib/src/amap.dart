import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:jujian_core/jujian_core.dart';

import 'map_service.dart';

/// 高德 Web 服务。
///
/// 请求一个接一个地发，相邻两次之间至少隔 [minInterval]，不超过个人密钥的
/// 访问频率限额。
class AmapService implements MapService {
  AmapService(
    this.key, {
    http.Client? client,
    this.minInterval = const Duration(milliseconds: 350),
    this.timeout = const Duration(seconds: 15),
    Uri? base,
  }) : _client = client ?? http.Client(),
       _ownsClient = client == null,
       _base = base ?? Uri.parse('https://restapi.amap.com');

  final String key;
  final Duration minInterval;
  final Duration timeout;
  final http.Client _client;
  final bool _ownsClient;
  final Uri _base;

  Future<void> _queue = Future.value();
  DateTime? _last;

  /// 找地铁站的范围，米。
  static const subwayRadiusM = 3000;

  void close() {
    if (_ownsClient) _client.close();
  }

  Future<Map<String, Object?>> _get(String path, Map<String, String> params) {
    final done = Completer<Map<String, Object?>>();
    _queue = _queue.then((_) async {
      try {
        final last = _last;
        if (last != null) {
          final wait = minInterval - DateTime.now().difference(last);
          if (wait > Duration.zero) await Future<void>.delayed(wait);
        }
        done.complete(await _send(path, params));
      } catch (e, s) {
        done.completeError(e, s);
      } finally {
        _last = DateTime.now();
      }
    });
    return done.future;
  }

  Future<Map<String, Object?>> _send(
    String path,
    Map<String, String> params,
  ) async {
    final uri = _base.replace(
      path: path,
      queryParameters: {...params, 'key': key},
    );
    final http.Response response;
    try {
      response = await _client.get(uri).timeout(timeout);
    } on TimeoutException {
      throw const MapException(MapErrorKind.network, 'timeout');
    } on http.ClientException catch (e) {
      throw MapException(MapErrorKind.network, e.message);
    } on Exception catch (e) {
      // 网络层的其他错误，例如域名解析失败。说明里不带请求地址。
      throw MapException(MapErrorKind.network, e.runtimeType.toString());
    }
    if (response.statusCode != 200) {
      throw MapException(MapErrorKind.service, 'HTTP ${response.statusCode}');
    }
    try {
      final json = jsonDecode(utf8.decode(response.bodyBytes));
      if (json is Map<String, Object?>) return json;
    } on FormatException {
      // 落到下面统一报错。
    }
    throw const MapException(MapErrorKind.service, 'unexpected response');
  }

  /// 检查返回是否成功。查不到结果的错误码返回 false，其余错误抛出。
  bool _ok(Map<String, Object?> json) {
    final String code;
    final String info;
    if (json.containsKey('errcode')) {
      code = '${json['errcode']}';
      info = '${json['errmsg'] ?? ''}';
      if (code == '0') return true;
    } else {
      code = '${json['infocode'] ?? ''}';
      info = '${json['info'] ?? ''}';
      if (json['status'] == '1') return true;
    }
    final n = int.tryParse(code) ?? 0;
    final detail = info.isEmpty ? code : '$info $code';
    if (const {10003, 10004, 10010, 10044, 10045}.contains(n) ||
        (n >= 10014 && n <= 10022)) {
      throw MapException(MapErrorKind.quota, detail);
    }
    if (n >= 10001 && n < 20000) {
      throw MapException(MapErrorKind.invalidKey, detail);
    }
    // 30001、30007 和 208xx：地址认不出，或者两点之间规划不出路线。
    if (n == 30001 || n == 30007 || (n >= 20800 && n < 20900)) return false;
    throw MapException(MapErrorKind.service, detail);
  }

  @override
  Future<GeoPoint?> geocode(String address, {String? city}) async {
    final json = await _get('/v3/geocode/geo', {
      'address': address,
      if (city != null && city.isNotEmpty) 'city': city,
    });
    if (!_ok(json)) return null;
    for (final g in _list(json['geocodes'])) {
      final point = _point(g['location']);
      if (point != null) return point;
    }
    return null;
  }

  @override
  Future<RouteResult?> route(
    GeoPoint from,
    GeoPoint to,
    CommuteMode mode, {
    String? city,
    String? destinationCity,
  }) async {
    final ends = {'origin': '$from', 'destination': '$to'};
    switch (mode) {
      case CommuteMode.transit:
        if (city == null || city.isEmpty) return null;
        final json = await _get('/v3/direction/transit/integrated', {
          ...ends,
          'city': city,
          if (destinationCity != null && destinationCity.isNotEmpty)
            'cityd': destinationCity,
        });
        if (!_ok(json)) return null;
        final route = json['route'];
        final transits = _list(route is Map ? route['transits'] : null);
        // 两点很近时没有公交方案，按步行算。
        if (transits.isEmpty) return this.route(from, to, CommuteMode.walking);
        return _result(transits.first);
      case CommuteMode.driving:
      case CommuteMode.walking:
        final json = await _get(
          mode == CommuteMode.driving
              ? '/v3/direction/driving'
              : '/v3/direction/walking',
          ends,
        );
        if (!_ok(json)) return null;
        final route = json['route'];
        return _first(route is Map ? route['paths'] : null);
      case CommuteMode.cycling:
        final json = await _get('/v4/direction/bicycling', ends);
        if (!_ok(json)) return null;
        final data = json['data'];
        return _first(data is Map ? data['paths'] : null);
    }
  }

  @override
  Future<NearbyStation?> nearestSubway(GeoPoint at) async {
    final json = await _get('/v3/place/around', {
      'location': '$at',
      'types': '150500',
      'radius': '$subwayRadiusM',
      'sortrule': 'distance',
      'offset': '5',
    });
    if (!_ok(json)) return null;
    for (final poi in _list(json['pois'])) {
      final point = _point(poi['location']);
      final name = poi['name'];
      if (point == null || name is! String) continue;
      final station = stationName(name);
      if (station.isNotEmpty) return NearbyStation(name: station, point: point);
    }
    return null;
  }

  @override
  Future<CommunityInfo?> findCommunity(
    String name, {
    String? city,
    String? districtName,
  }) async {
    final wanted = _plain(name);
    if (wanted.isEmpty) return null;
    final json = await _get('/v3/place/text', {
      'keywords': name,
      'types': '120300',
      if (city != null && city.isNotEmpty) ...{
        'city': city,
        'citylimit': 'true',
      },
      'offset': '10',
    });
    GeoPoint? point;
    String? address;
    String? district;
    if (_ok(json)) {
      // 只采用名称对得上的住宅小区，同名时优先已知的区县。
      Map<Object?, Object?>? best;
      for (final poi in _list(json['pois'])) {
        final poiName = poi['name'];
        if (poiName is! String || _point(poi['location']) == null) continue;
        final plain = _plain(poiName);
        if (!plain.contains(wanted) && !wanted.contains(plain)) continue;
        if (districtName != null && poi['adname'] == districtName) {
          best = poi;
          break;
        }
        best ??= poi;
      }
      if (best != null) {
        point = _point(best['location']);
        address = _text(best['address']);
        district = _text(best['adname']);
      }
    }
    if (point == null) {
      point = await geocode(name, city: city);
      if (point == null) return null;
    }
    // 区县代码和商圈从坐标反查。
    String? districtCode;
    String? businessArea;
    final around = await _get('/v3/geocode/regeo', {'location': '$point'});
    if (_ok(around)) {
      final regeo = around['regeocode'];
      final component = regeo is Map ? regeo['addressComponent'] : null;
      if (component is Map) {
        districtCode = _text(component['adcode']);
        district ??= _text(component['district']);
        for (final area in _list(component['businessAreas'])) {
          businessArea = _text(area['name']);
          if (businessArea != null) break;
        }
      }
    }
    return CommunityInfo(
      point: point,
      address: address,
      districtCode: districtCode,
      districtName: district,
      businessArea: businessArea,
    );
  }

  static String _plain(String s) => s.replaceAll(RegExp(r'\s+'), '');

  static String? _text(Object? value) =>
      value is String && value.trim().isNotEmpty ? value.trim() : null;

  /// 从地点名称里取出站名：“陆家嘴地铁站8号口”“陆家嘴(地铁站)”都得到“陆家嘴”。
  static String stationName(String poiName) =>
      poiName.replaceFirst(RegExp(r'[(（]?地铁站.*$'), '').trim();

  RouteResult? _first(Object? paths) {
    final list = _list(paths);
    return list.isEmpty ? null : _result(list.first);
  }

  RouteResult? _result(Map<Object?, Object?> path) {
    final seconds = num.tryParse('${path['duration']}');
    if (seconds == null) return null;
    final minutes = (seconds / 60).round();
    return RouteResult(
      minutes: minutes < 1 ? 1 : minutes,
      distanceM: num.tryParse('${path['distance']}')?.round(),
    );
  }

  // 高德把没有内容的项写成空数组，取值前都要先看类型。
  static List<Map<Object?, Object?>> _list(Object? value) => [
    if (value is List)
      for (final v in value)
        if (v is Map) v,
  ];

  static GeoPoint? _point(Object? location) {
    if (location is! String) return null;
    final parts = location.split(',');
    if (parts.length != 2) return null;
    final lng = double.tryParse(parts[0]);
    final lat = double.tryParse(parts[1]);
    return lng == null || lat == null ? null : GeoPoint(lng, lat);
  }
}
