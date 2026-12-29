import 'package:jujian_core/jujian_core.dart';

/// 一个位置，GCJ-02 坐标系。
class GeoPoint {
  const GeoPoint(this.lng, this.lat);
  final double lng;
  final double lat;

  @override
  bool operator ==(Object other) =>
      other is GeoPoint && other.lng == lng && other.lat == lat;

  @override
  int get hashCode => Object.hash(lng, lat);

  @override
  String toString() => '$lng,$lat';
}

/// 一条路线的时长和距离。
class RouteResult {
  const RouteResult({required this.minutes, this.distanceM});
  final int minutes;
  final int? distanceM;
}

/// 附近的一个地铁站。[point] 是离得最近的出入口。
class NearbyStation {
  const NearbyStation({required this.name, required this.point});
  final String name;
  final GeoPoint point;
}

/// 地图上查到的一个小区。
class CommunityInfo {
  const CommunityInfo({
    required this.point,
    this.address,
    this.districtCode,
    this.districtName,
    this.businessArea,
  });

  final GeoPoint point;
  final String? address;

  /// 区县的六位行政区划代码和名称。
  final String? districtCode;
  final String? districtName;

  /// 商圈。
  final String? businessArea;
}

enum MapErrorKind {
  /// 密钥无效，或者密钥的类型、权限不对。
  invalidKey,

  /// 当天的用量或者访问频率超过限额。
  quota,

  /// 连不上地图服务。
  network,

  /// 地图服务返回了别的错误。
  service,
}

class MapException implements Exception {
  const MapException(this.kind, this.detail);
  final MapErrorKind kind;

  /// 地图服务给出的原始说明，用于排查。
  final String detail;

  /// 给用户看的说明。
  String get message => switch (kind) {
    MapErrorKind.invalidKey => tr(
      '地图密钥不可用（$detail）',
      'The map key cannot be used ($detail)',
    ),
    MapErrorKind.quota => tr(
      '地图服务的用量超过限额（$detail）',
      'The map service quota is used up ($detail)',
    ),
    MapErrorKind.network => tr(
      '连不上地图服务（$detail）',
      'Could not reach the map service ($detail)',
    ),
    MapErrorKind.service => tr(
      '地图服务返回了错误（$detail）',
      'The map service returned an error ($detail)',
    ),
  };

  @override
  String toString() => message;
}

/// 地图服务。查不到结果时返回空；服务本身出错时抛出 [MapException]。
abstract interface class MapService {
  /// 把地址解析为坐标。[city] 是城市的行政区划代码或名称，用来限定范围。
  Future<GeoPoint?> geocode(String address, {String? city});

  /// 按出行方式计算从 [from] 到 [to] 的路线。公交地铁需要出发地所在的
  /// 城市 [city]；目的地在别的城市时另给 [destinationCity]。
  Future<RouteResult?> route(
    GeoPoint from,
    GeoPoint to,
    CommuteMode mode, {
    String? city,
    String? destinationCity,
  });

  /// [at] 附近最近的地铁站。
  Future<NearbyStation?> nearestSubway(GeoPoint at);

  /// 按名称在 [city] 里找一个小区。[districtName] 是已知的区县，有同名小区时
  /// 优先取这个区县里的。
  Future<CommunityInfo?> findCommunity(
    String name, {
    String? city,
    String? districtName,
  });
}
