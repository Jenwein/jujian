import 'dart:convert';
import 'dart:io';

import 'package:file_selector_platform_interface/file_selector_platform_interface.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jujian_app/src/app.dart';
import 'package:jujian_app/src/pages/history_text.dart';
import 'package:jujian_app/src/services.dart';
import 'package:jujian_app/src/settings.dart';
import 'package:jujian_app/src/strings/common.dart';
import 'package:jujian_app/src/strings/detail.dart';
import 'package:jujian_app/src/strings/listings.dart';
import 'package:jujian_app/src/strings/settings.dart';
import 'package:jujian_app/src/widgets/common.dart';
import 'package:jujian_core/jujian_core.dart';
import 'package:jujian_store/jujian_store.dart';
import 'package:material_ui/material_ui.dart';

late Directory _root;
late AppServices _services;
late String _projectId;

Workbench get _wb => _services.workbench;

Future<void> _start(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1600, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [servicesProvider.overrideWithValue(_services)],
      child: const JujianApp(),
    ),
  );
  await tester.pumpAndSettle();
}

const _jinxiu = <String, Object?>{
  'title': '锦绣苑两居',
  'rental_type': 'whole',
  'area_sqm': 78,
  'floor': 5,
  'community': {'name': '锦绣苑', 'district_name': '浦东新区'},
  'lease': {'monthly_rent': 650000, 'pay_cycle_months': 3},
};

String _seed([Map<String, Object?> raw = _jinxiu]) => _wb
    .ingest(_projectId, normalizeDraft(raw), origin: SourceOrigin.manual)
    .listingId;

Finder _field(String label) => find.widgetWithText(TextField, label);

/// 在打开的房源表单里填一套与“锦绣苑两居”相近、小区写作“锦绣苑小区”的房源。
Future<void> _fillSimilar(WidgetTester tester) async {
  Future<void> fill(String label, String text) async {
    await tester.ensureVisible(_field(label));
    await tester.enterText(_field(label), text);
  }

  await fill(fieldSpec('title')!.label, '另一条发布');
  await fill(SLib.communityName, '锦绣苑小区');
  await fill(SLib.communityDistrict, '浦东新区');
  await fill('整套面积（平方米）', '78');
  await fill('所在楼层（层）', '5');
  await fill('月租（元）', '6500');
  await tester.tap(find.text(S.save));
  await tester.pumpAndSettle();
}

class _FakeFileSelector extends FileSelectorPlatform {
  _FakeFileSelector(this.path);

  final String path;

  @override
  Future<XFile?> openFile({
    List<XTypeGroup>? acceptedTypeGroups,
    String? initialDirectory,
    String? confirmButtonText,
  }) async => XFile(path);
}

void main() {
  setUp(() {
    _root = Directory.systemTemp.createTempSync('jujian_closing_test');
    _services = AppServices.open(_root, secrets: MemorySecretStore());
    _services.settings.language = 'zh';
    uiLanguage = AppLanguage.zh;
    final (project, _) = _wb.createProject({'name': '春天找房', 'city_name': '上海'});
    _projectId = project.id;
    _wb.upsertResident(_projectId, {
      'name': '小王',
      'destinations': [
        {'name': '公司', 'mode': 'transit', 'max_minutes': 45},
      ],
    });
  });

  tearDown(() async {
    await _services.dispose();
    _root.deleteSync(recursive: true);
  });

  group('小区叫法相近时三种新建入口都会问是不是同一个小区', () {
    testWidgets('手动填写：确认后提示可能是同一套', (tester) async {
      final first = _seed();
      await _start(tester);
      await tester.tap(find.text(SLib.newListing));
      await tester.pumpAndSettle();
      await tester.tap(find.text(SLib.manual).last);
      await tester.pumpAndSettle();
      await _fillSimilar(tester);

      expect(find.text(SLib.communityConfirmTitle), findsOneWidget);
      await tester.tap(find.text(SLib.sameCommunity));
      await tester.pumpAndSettle();
      expect(find.text(SLib.duplicateTitle), findsOneWidget);
      await tester.tap(find.text(SLib.createAnyway));
      await tester.pumpAndSettle();

      expect(_wb.communities().single.aliases, ['锦绣苑小区']);
      expect(_wb.duplicateHints(_projectId).keys, contains(first));
      expect(find.textContaining('可能与“锦绣苑两居”是同一套'), findsOneWidget);
    });

    testWidgets('粘贴文字：原文在表单旁边，选“不是”就各建各的小区', (tester) async {
      _seed();
      await _start(tester);
      await tester.tap(find.text(SLib.newListing));
      await tester.pumpAndSettle();
      await tester.tap(find.text(SLib.paste).last);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, '锦绣苑小区 两居 6500 押一付三');
      await tester.tap(find.text(SLib.next));
      await tester.pumpAndSettle();
      expect(find.text(SLib.sourceSide), findsOneWidget);
      await _fillSimilar(tester);

      expect(find.text(SLib.communityConfirmTitle), findsOneWidget);
      await tester.tap(find.text(SLib.differentCommunity));
      await tester.pumpAndSettle();
      expect(find.text(SLib.duplicateTitle), findsNothing);
      expect(_wb.communities(), hasLength(2));
      expect(_wb.duplicateHints(_projectId), isEmpty);
      final created = _wb.bundles(_projectId).first;
      expect(created.sources.single.rawText, contains('押一付三'));
    });

    testWidgets('导入文件：预览里说明，导入时逐个小区问，同一种叫法只问一次', (tester) async {
      _seed();
      Map<String, Object?> item(String title, String community) => {
        ..._jinxiu,
        'title': title,
        'community': {'name': community, 'district_name': '浦东新区'},
      };
      final file = File('${_root.path}/import.json')
        ..writeAsStringSync(
          jsonEncode({
            'jujian_format': 1,
            'listings': [
              item('导入一', '锦绣苑小区'),
              item('导入二', '锦绣苑小区'),
              {...item('导入三', '望春园'), 'floor': 9},
              {...item('导入四', '望春园小区'), 'floor': 9},
            ],
          }),
        );
      final real = FileSelectorPlatform.instance;
      FileSelectorPlatform.instance = _FakeFileSelector(file.path);
      addTearDown(() => FileSelectorPlatform.instance = real);

      await _start(tester);
      await tester.tap(find.text(SLib.newListing));
      await tester.pumpAndSettle();
      await tester.tap(find.text(SLib.importFile).last);
      await tester.pumpAndSettle();
      expect(find.text(SLib.importCommunityAsk('锦绣苑')), findsNWidgets(2));
      await tester.tap(find.text(SLib.importDo));
      await tester.pumpAndSettle();

      // 第一问：锦绣苑小区 与 已有的锦绣苑。
      expect(find.text(SLib.communityConfirmTitle), findsOneWidget);
      expect(find.textContaining('“锦绣苑小区”'), findsOneWidget);
      await tester.tap(find.text(SLib.sameCommunity));
      await tester.pumpAndSettle();
      // 第二问：望春园小区 与 这次导入时刚建的望春园。
      expect(find.text(SLib.communityConfirmTitle), findsOneWidget);
      expect(find.textContaining('“望春园小区”'), findsOneWidget);
      await tester.tap(find.text(SLib.sameCommunity));
      await tester.pumpAndSettle();
      expect(find.text(SLib.communityConfirmTitle), findsNothing);

      expect(_wb.communities(), hasLength(2));
      expect(_wb.bundles(_projectId), hasLength(5));
      expect(_wb.duplicateHints(_projectId), hasLength(5));
      expect(find.text(SLib.maybeDuplicate), findsWidgets);
    });
  });

  testWidgets('表单带单位，默认只展开常用字段，按出租方式显示合租信息', (tester) async {
    await _start(tester);
    await tester.tap(find.text(SLib.newListing));
    await tester.pumpAndSettle();
    await tester.tap(find.text(SLib.manual).last);
    await tester.pumpAndSettle();

    expect(find.text('月租（元）'), findsOneWidget);
    expect(find.text('整套面积（平方米）'), findsOneWidget);
    expect(find.text('到地铁站步行（分钟）'), findsOneWidget);
    expect(find.text('押金（元）'), findsOneWidget);
    expect(find.text('电价（元/度）', skipOffstage: false), findsNothing);
    expect(find.text(FieldGroup.shared.label), findsNothing);

    // 选了合租才出现合租信息，改回整租又收起来。
    Future<void> pickRental(RentalType type) async {
      await tester.tap(find.byType(DropdownButton<String?>).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text(type.label).last);
      await tester.pumpAndSettle();
    }

    await pickRental(RentalType.sharedRoom);
    expect(find.text(FieldGroup.shared.label), findsOneWidget);
    expect(find.text('出租房间面积（平方米）'), findsOneWidget);
    await pickRental(RentalType.whole);
    expect(find.text(FieldGroup.shared.label), findsNothing);

    final formScroll = find
        .descendant(
          of: find.byType(ListView).last,
          matching: find.byType(Scrollable),
        )
        .first;
    final more = find.textContaining('更多字段');
    await tester.scrollUntilVisible(more, 200, scrollable: formScroll);
    await tester.tap(more);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('电价（元/度）'),
      200,
      scrollable: formScroll,
    );
    expect(find.text('水价（元/吨）'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text(SLib.fewerFields),
      200,
      scrollable: formScroll,
    );
    expect(find.text(SLib.fewerFields), findsOneWidget);
  });

  testWidgets('付款周期显示叫法；出处弹窗写明平台和来源的收集时间', (tester) async {
    final captured = DateTime.utc(2026, 12, 1, 8);
    final id = _wb
        .ingest(
          _projectId,
          normalizeDraft({
            ..._jinxiu,
            'source': {
              'platform': '示例平台',
              'captured_at': captured.toIso8601String(),
            },
          }),
          origin: SourceOrigin.fileImport,
        )
        .listingId;
    await _start(tester);
    await tester.tap(find.text('锦绣苑两居'));
    await tester.pumpAndSettle();
    expect(find.text(payCycleLabel(3)), findsOneWidget);
    expect(find.textContaining('个月一付'), findsNothing);

    final mark = find.text(SDetail.markStated).first;
    await tester.ensureVisible(mark);
    await tester.pumpAndSettle();
    await tester.tap(mark);
    await tester.pumpAndSettle();
    expect(
      find.text(
        [
          ClaimOrigin.sourceRecord.label,
          '示例平台',
          formatLocalTime(captured),
        ].join(' · '),
      ),
      findsOneWidget,
    );
    expect(_wb.bundle(id)!.claims.first.statedAt, captured);
  });

  test('修改历史写明改的是哪一项、改成了什么', () {
    final id = _seed();
    final store = _services.store;
    final resident = _wb.context(_projectId).residents.single;
    List<String> lines(String batchId) =>
        describeBatch(store.batch(batchId)!, storeLookup(store));

    expect(
      lines(_wb.setRisk(id, 'partition', RiskState.problem, keepNote: true)),
      ['风险项“是否隔断房”：还不知道 → 有问题'],
    );
    expect(
      lines(_wb.setRisk(id, 'partition', RiskState.problem, note: '有隔墙')),
      ['风险项“是否隔断房”的备注：无 → 有隔墙'],
    );
    expect(lines(_wb.setCommute(id, resident.id, 0, 35)), ['通勤 小王 → 公司：35 分钟']);
    expect(lines(_wb.setCommute(id, resident.id, 0, 40)), [
      '通勤 小王 → 公司：35 分钟 → 40 分钟',
    ]);
    expect(lines(_wb.setCommute(id, resident.id, 0, null)), ['清除通勤 小王 → 公司']);

    final (contact, batch) = _wb.upsertContact(id, {
      'name': '王先生',
      'role': 'agent',
    });
    expect(lines(batch), ['新建联系人“王先生”']);
    expect(
      lines(
        _wb.upsertContact(id, {
          'phone': '13800000000',
        }, contactId: contact.id).$2,
      ),
      ['联系人“王先生”的电话：无 → 13800000000'],
    );

    expect(lines(_wb.updateListing(id, {'monthly_rent': 680000})), [
      '月租：6500 元 → 6800 元',
    ]);
    final claim = _wb
        .bundle(id)!
        .claims
        .firstWhere((c) => c.fieldKey == 'monthly_rent' && c.value == 650000);
    expect(lines(_wb.setClaimVerified(claim.id, true)), [
      '标为本人核实：月租 6500 元',
      '月租：6800 元 → 6500 元',
    ]);
    expect(lines(_wb.updateListing(id, {'pay_cycle_months': 1})), [
      '付款周期：季付 → 月付',
    ]);

    // 新建房源那一批不逐条罗列风险项和说法。
    final created = lines(store.batches(listingId: id, limit: 50).last.batchId);
    expect(created, contains('新建小区“锦绣苑”'));
    expect(created, contains('新建房源'));
    expect(created.where((l) => l.contains('风险项')), isEmpty);
  });

  testWidgets('设置页可以切换主题和文字大小', (tester) async {
    await _start(tester);
    await tester.tap(find.text(S.navSettings));
    await tester.pumpAndSettle();
    expect(find.text(SSettings.appearance), findsOneWidget);
    expect(find.text(SSettings.fontSystem), findsWidgets);

    await tester.tap(find.text(SSettings.themeDark));
    await tester.pumpAndSettle();
    expect(_services.settings.themeMode, 'dark');
    expect(
      Theme.of(tester.element(find.text(SSettings.appearance))).brightness,
      Brightness.dark,
    );

    await tester.tap(find.text('大'));
    await tester.pumpAndSettle();
    expect(_services.settings.textScale, 1.15);
    expect(
      MediaQuery.textScalerOf(tester.element(find.text(SSettings.appearance)))
          .scale(100),
      closeTo(115, 0.01),
    );

    // 设置写进了文件，下次启动沿用。
    final reopened = AppSettings(File('${_root.path}/settings.json'));
    expect(reopened.themeMode, 'dark');
    expect(reopened.textScale, 1.15);
  });
}
