import 'dart:math' as math;

import 'package:jujian_core/jujian_core.dart';
import 'package:jujian_store/jujian_store.dart';

import 'map_service.dart';

/// 一次自动计算做了什么。
class MapRunReport {
  /// 定位了几套房源。
  int located = 0;

  /// 补全了几个小区的信息。
  int communities = 0;

  /// 定位了几个通勤目的地。
  int destinationsLocated = 0;

  /// 补上了几套房源的最近地铁站。
  int subways = 0;

  /// 算出了几条通勤时长。
  int commutes = 0;

  /// 没有算出来的项，每项一句说明。
  final List<String> notes = [];

  /// 让这次计算中断的错误；没有时为空。
  MapException? error;

  bool get changedAnything =>
      located + communities + destinationsLocated + subways + commutes > 0;
}

/// 用地图服务补全小区的信息、房源的位置、最近地铁站和各居住者的通勤时长。
///
/// 只补还没有的内容：小区和房源已有坐标的不再定位，已有地铁站信息的不改，
/// 已有通勤时长的（不论手动填写还是地图算出）不重算。查不到结果的项
/// 记住，不反复查询，每次运行仍在报告里说明。
class MapAutomation {
  MapAutomation(this.workbench, this.service);

  final Workbench workbench;
  final MapService service;

  /// 查过而没有结果的项，以及各自的说明。
  final _missed = <String, String?>{};

  /// 这一项是否查过而没有结果；是的话把说明写进报告。
  bool _skip(String key, MapRunReport report) {
    if (!_missed.containsKey(key)) return false;
    final note = _missed[key];
    if (note != null && !report.notes.contains(note)) report.notes.add(note);
    return true;
  }

  void _miss(String key, String? note, MapRunReport report) {
    _missed[key] = note;
    if (note != null && !report.notes.contains(note)) report.notes.add(note);
  }

  /// 步行速度，米每分钟。地图服务算不出步行路线时按直线距离估算用。
  static const _walkSpeed = 75;

  /// 补全一个项目里的全部房源。
  Future<MapRunReport> refreshProject(String projectId) =>
      _run(projectId, null, false);

  /// 补全一套房源。[force] 为真时重新定位，并重算地铁站和地图算出的通勤时长。
  Future<MapRunReport> refreshListing(String listingId, {bool force = false}) {
    final bundle = workbench.bundle(listingId);
    if (bundle == null) return Future.value(MapRunReport());
    return _run(bundle.listing.projectId, listingId, force);
  }

  Future<MapRunReport> _run(
    String projectId,
    String? onlyListing,
    bool force,
  ) async {
    final report = MapRunReport();
    try {
      await _locateDestinations(projectId, report);
      final ids = onlyListing != null
          ? [onlyListing]
          : [for (final b in workbench.bundles(projectId)) b.listing.id];
      for (final id in ids) {
        await _fillCommunity(id, report);
        await _refresh(id, force, report);
      }
    } on MapException catch (e) {
      report.error = e;
    }
    return report;
  }

  String? _city(Project p) => p.cityCode ?? p.cityName;

  Future<void> _locateDestinations(
    String projectId,
    MapRunReport report,
  ) async {
    final ctx = workbench.context(projectId);
    for (final r in ctx.residents) {
      final updated = [...r.destinations];
      var changed = false;
      for (var i = 0; i < updated.length; i++) {
        final d = updated[i];
        final address = d.address?.trim() ?? '';
        if (d.lng != null && d.lat != null || address.isEmpty) continue;
        final key = 'geo:$address';
        if (_skip(key, report)) continue;
        final point = await service.geocode(address, city: _city(ctx.project));
        if (point == null) {
          _miss(
            key,
            tr(
              '没有找到${r.name}的目的地“${d.name}”的地址：$address',
              'Could not find the address of ${r.name}’s destination '
                  '“${d.name}”: $address',
            ),
            report,
          );
          continue;
        }
        updated[i] = Destination.fromJson({
          ...d.toJson(),
          'lng': point.lng,
          'lat': point.lat,
        });
        changed = true;
        report.destinationsLocated++;
      }
      if (changed) {
        workbench.upsertResident(
          projectId,
          {
            'destinations': [for (final d in updated) d.toJson()],
          },
          residentId: r.id,
          actor: Actor.map,
        );
      }
    }
  }

  /// 房源的小区还没有坐标时，按名称在地图上找到它，补上空着的坐标、地址、
  /// 区县和商圈。
  Future<void> _fillCommunity(String listingId, MapRunReport report) async {
    final bundle = workbench.bundle(listingId);
    final c = bundle?.community;
    if (bundle == null || c == null || (c.lng != null && c.lat != null)) {
      return;
    }
    final name = c.name.trim();
    if (name.isEmpty) return;
    final key = 'community:${c.id}:$name';
    if (_skip(key, report)) return;
    final project = workbench.context(bundle.listing.projectId).project;
    final info = await service.findCommunity(
      name,
      city: _city(project),
      districtName: c.districtName,
    );
    if (info == null) {
      _miss(
        key,
        tr(
          '没有在地图上找到小区“$name”',
          'Could not find the community “$name” on the map',
        ),
        report,
      );
      return;
    }
    workbench.updateCommunity(c.id, {
      'lng': info.point.lng,
      'lat': info.point.lat,
      if (c.address == null && info.address != null) 'address': info.address,
      if (c.districtName == null && info.districtName != null)
        'district_name': info.districtName,
      if (c.districtCode == null &&
          info.districtCode != null &&
          (c.districtName == null || c.districtName == info.districtName))
        'district_code': info.districtCode,
      if (c.businessArea == null && info.businessArea != null)
        'business_area': info.businessArea,
      if (c.cityCode == null && project.cityCode != null)
        'city_code': project.cityCode,
    }, actor: Actor.map);
    report.communities++;
  }

  /// 用来定位房源的地址：地址原文，没有时用小区的地址或名称。
  String? _addressOf(ListingBundle b) {
    for (final s in [
      b.listing.addressText,
      b.community?.address,
      b.community?.name,
    ]) {
      final t = s?.trim() ?? '';
      if (t.isNotEmpty) return t;
    }
    return null;
  }

  Future<void> _refresh(String id, bool force, MapRunReport report) async {
    var bundle = workbench.bundle(id);
    if (bundle == null) return;
    final ctx = workbench.context(bundle.listing.projectId);
    final city = _city(ctx.project);
    final title = bundle.listing.title;

    // 定位。
    var l = bundle.listing;
    final address = _addressOf(bundle);
    final hasPoint = l.lng != null && l.lat != null;
    if ((!hasPoint || force) && address != null) {
      final key = 'geo:$id:$address';
      if (force) _missed.remove(key);
      GeoPoint? point;
      final c = bundle.community;
      if ((l.addressText ?? '').trim().isEmpty &&
          c?.lng != null &&
          c?.lat != null) {
        point = GeoPoint(c!.lng!, c.lat!);
      } else if (!_skip(key, report)) {
        point = await service.geocode(address, city: city);
        if (point == null) {
          _miss(
            key,
            tr('没有找到“$title”的地址：$address', 'Could not find “$title”: $address'),
            report,
          );
        }
      }
      if (point != null && (point.lng != l.lng || point.lat != l.lat)) {
        workbench.updateListing(id, {
          'lng': point.lng,
          'lat': point.lat,
        }, actor: Actor.map);
        report.located++;
      }
    }
    bundle = workbench.bundle(id)!;
    l = bundle.listing;
    if (l.lng == null || l.lat == null) return;
    final at = GeoPoint(l.lng!, l.lat!);

    // 最近地铁站。
    if (force || (l.subwayStation == null && l.subwayWalkMinutes == null)) {
      final key = 'subway:$at';
      if (force) _missed.remove(key);
      if (!_skip(key, report)) {
        final station = await service.nearestSubway(at);
        if (station == null) {
          _miss(key, null, report);
        } else {
          final walk = await service.route(
            at,
            station.point,
            CommuteMode.walking,
          );
          final minutes = walk?.minutes ?? _estimateWalk(at, station.point);
          if (station.name != l.subwayStation ||
              minutes != l.subwayWalkMinutes) {
            workbench.updateListing(id, {
              'subway_station': station.name,
              'subway_walk_minutes': minutes,
            }, actor: Actor.map);
            report.subways++;
          }
        }
      }
    }

    // 通勤。
    for (final r in ctx.residents) {
      for (var i = 0; i < r.destinations.length; i++) {
        final d = r.destinations[i];
        if (d.lng == null || d.lat == null) continue;
        final existing = bundle.commuteOf(r.id, i);
        if (existing != null &&
            !(force && existing.origin == CommuteOrigin.map)) {
          continue;
        }
        final to = GeoPoint(d.lng!, d.lat!);
        final key = 'route:$id:${r.id}:$i:$at:$to:${d.mode.code}';
        if (force) _missed.remove(key);
        if (_skip(key, report)) continue;
        final route = await service.route(at, to, d.mode, city: city);
        if (route == null) {
          _miss(
            key,
            d.mode == CommuteMode.transit && (city == null || city.isEmpty)
                ? tr(
                    '项目没有设置城市，算不了公交地铁的通勤时长',
                    'The project has no city, so transit commutes cannot '
                        'be calculated',
                  )
                : tr(
                    '没有算出从“$title”到${r.name}的“${d.name}”的路线',
                    'No route found from “$title” to ${r.name}’s “${d.name}”',
                  ),
            report,
          );
          continue;
        }
        workbench.setCommute(
          id,
          r.id,
          i,
          route.minutes,
          distanceM: route.distanceM,
          origin: CommuteOrigin.map,
          actor: Actor.map,
        );
        report.commutes++;
      }
    }
  }

  int _estimateWalk(GeoPoint a, GeoPoint b) {
    // 小范围内把经纬度差按平面换算成米。
    const metersPerDegree = 111320.0;
    final dy = (a.lat - b.lat) * metersPerDegree;
    final dx = (a.lng - b.lng) * metersPerDegree * 0.85;
    final meters = math.sqrt(dx * dx + dy * dy);
    final minutes = (meters * 1.3 / _walkSpeed).round();
    return minutes < 1 ? 1 : minutes;
  }
}
