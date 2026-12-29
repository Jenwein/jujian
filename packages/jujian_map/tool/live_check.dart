// 用真实密钥走一遍自动补全，检查高德的实际返回。
// 在 packages/jujian_map 目录里运行：dart run tool/live_check.dart <密钥文件>
import 'dart:convert';
import 'dart:io';

import 'package:jujian_core/jujian_core.dart';
import 'package:jujian_map/jujian_map.dart';
import 'package:jujian_store/jujian_store.dart';

Future<void> main(List<String> args) async {
  if (args.length != 1) {
    stderr.writeln('用法：dart run tool/live_check.dart <密钥文件>');
    exit(64);
  }
  final key = File(args.single)
      .readAsStringSync(encoding: utf8)
      .replaceAll('\uFEFF', '')
      .trim();
  final service = AmapService(key);
  final wb = Workbench(Store.memory());
  final projectId = wb
      .createProject({'name': '实测', 'city_code': '310000', 'city_name': '上海市'})
      .$1
      .id;
  wb.upsertResident(projectId, {
    'name': '甲',
    'destinations': [
      {'name': '公司', 'address': '张江高科技园区博云路2号', 'mode': 'transit'},
      {'name': '健身房', 'address': '世纪大道8号', 'mode': 'cycling'},
    ],
  });
  wb.upsertResident(projectId, {
    'name': '乙',
    'destinations': [
      {'name': '公司', 'address': '漕河泾开发区宜山路900号', 'mode': 'driving'},
      {'name': '菜场', 'address': '查无此地qqzzxx', 'mode': 'walking'},
    ],
  });
  for (final draft in [
    {'title': '有地址', 'address_text': '浦东新区潍坊路250弄'},
    {
      'title': '只有小区',
      'community': {'name': '汤臣豪园'},
    },
    {'title': '地址不存在', 'address_text': 'zzqqxx不存在路99999号'},
  ]) {
    wb.ingest(
      projectId,
      normalizeDraft({
        ...draft,
        'rental_type': 'whole',
        'lease': {'monthly_rent': 650000},
      }),
      origin: SourceOrigin.manual,
      acceptCommunityMatch: true,
    );
  }
  final watch = Stopwatch()..start();
  final report = await MapAutomation(wb, service).refreshProject(projectId);
  stdout.writeln(
    '用时 ${watch.elapsed.inSeconds} 秒；定位 ${report.located} 套，'
    '小区 ${report.communities} 个，目的地 ${report.destinationsLocated} 个，地铁站 ${report.subways} 套，'
    '通勤 ${report.commutes} 条；错误：${report.error}',
  );
  for (final n in report.notes) {
    stdout.writeln('  说明：$n');
  }
  for (final c in wb.communities()) {
    stdout.writeln(
      '小区 ${c.name}: ${c.lng},${c.lat} ${c.districtName}（${c.districtCode}）'
      ' 商圈 ${c.businessArea} 地址 ${c.address}',
    );
  }
  final ctx = wb.context(projectId);
  for (final b in wb.bundles(projectId).reversed) {
    final l = b.listing;
    stdout.writeln(
      '${l.title}: ${l.lng},${l.lat} 地铁 ${l.subwayStation} '
      '步行 ${l.subwayWalkMinutes} 分钟',
    );
    for (final r in ctx.residents) {
      for (var i = 0; i < r.destinations.length; i++) {
        final c = b.commuteOf(r.id, i);
        stdout.writeln(
          '  ${r.name}→${r.destinations[i].name}'
          '（${r.destinations[i].mode.label}）：'
          '${c == null ? '无' : '${c.minutes} 分钟 ${c.distanceM} 米'}',
        );
      }
    }
  }
  service.close();
}
