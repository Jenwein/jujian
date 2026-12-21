import 'package:jujian_core/jujian_core.dart';
import 'package:jujian_store/jujian_store.dart';

/// 每次取时间前进一秒的时钟，让先后顺序可以预期。
class TestClock {
  DateTime _now = DateTime.utc(2026, 12, 21, 8);
  DateTime call() => _now = _now.add(const Duration(seconds: 1));
}

class Fixture {
  Fixture() {
    final clock = TestClock();
    store = Store.memory(clock: clock.call);
    wb = Workbench(store);
    projectId = wb.createProject({'name': '测试项目', 'city_name': '上海'}).$1.id;
  }

  late final Store store;
  late final Workbench wb;
  late final String projectId;

  Resident addResident(String name) => wb.upsertResident(projectId, {
    'name': name,
    'destinations': [
      {'name': '公司', 'mode': 'transit'},
    ],
  }).$1;

  IngestResult ingest(
    Map<String, Object?> raw, {
    SourceOrigin origin = SourceOrigin.manual,
    String actor = Actor.user,
    bool acceptCommunityMatch = false,
  }) => wb.ingest(
    projectId,
    normalizeDraft(raw),
    origin: origin,
    actor: actor,
    acceptCommunityMatch: acceptCommunityMatch,
  );
}

const sampleListing = <String, Object?>{
  'title': '甲小区两居',
  'rental_type': 'whole',
  'landlord_type': 'agent',
  'community': {'name': '甲小区', 'district_name': '浦东新区'},
  'bedrooms': 2,
  'area_sqm': 78,
  'floor': 5,
  'lease': {
    'monthly_rent': 650000,
    'deposit_amount': 650000,
    'pay_cycle_months': 3,
  },
};
