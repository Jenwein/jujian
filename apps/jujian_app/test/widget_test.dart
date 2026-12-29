import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jujian_app/src/app.dart';
import 'package:jujian_app/src/services.dart';
import 'package:jujian_app/src/settings.dart';
import 'package:jujian_app/src/strings/common.dart';
import 'package:jujian_app/src/strings/compare.dart';
import 'package:jujian_app/src/strings/detail.dart';
import 'package:jujian_app/src/strings/listings.dart';
import 'package:jujian_app/src/strings/needs.dart';
import 'package:jujian_app/src/strings/settings.dart';
import 'package:jujian_app/src/strings/sources.dart';
import 'package:jujian_core/jujian_core.dart';
import 'package:material_ui/material_ui.dart';

late Directory _root;
late AppServices _services;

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

/// 建一个带一位居住者、一个通勤目的地和一条硬性条件的项目。
String _seedProject() {
  final wb = _services.workbench;
  final (project, _) = wb.createProject({'name': '春天找房', 'city_name': '上海'});
  final (resident, _) = wb.upsertResident(project.id, {
    'name': '小王',
    'destinations': [
      {'name': '公司', 'mode': 'transit', 'max_minutes': 45},
    ],
  });
  wb.setCriteria(resident.id, [
    {
      'kind': 'hard',
      'field_key': 'monthly_total',
      'op': 'lte',
      'value': 800000,
    },
  ]);
  return project.id;
}

String _seedListing(
  String projectId,
  String title,
  int rent, {
  String actor = Actor.user,
}) => _services.workbench
    .ingest(
      projectId,
      normalizeDraft({
        'title': title,
        'rental_type': 'whole',
        'community': {'name': '$title小区', 'district_name': '浦东新区'},
        'lease': {'monthly_rent': rent, 'pay_cycle_months': 3},
      }),
      origin: actor == Actor.user ? SourceOrigin.manual : SourceOrigin.ai,
      actor: actor,
    )
    .listingId;

void main() {
  setUp(() {
    _root = Directory.systemTemp.createTempSync('jujian_app_test');
    _services = AppServices.open(_root, secrets: MemorySecretStore());
    _services.settings.language = 'zh';
    uiLanguage = AppLanguage.zh;
  });

  tearDown(() async {
    await _services.dispose();
    _root.deleteSync(recursive: true);
  });

  testWidgets('没有项目时引导新建，建好后进入空的房源库', (tester) async {
    await _start(tester);
    expect(find.text(SNeeds.welcomeTitle), findsOneWidget);

    await tester.tap(find.text(SNeeds.createProject));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(EditableText).first, '春天找房');
    await tester.tap(find.text(SNeeds.create));
    await tester.pumpAndSettle();

    expect(_services.workbench.projects().single.name, '春天找房');
    expect(find.text(SLib.emptyTitle), findsOneWidget);
  });

  testWidgets('需求页显示居住者、目的地和条件', (tester) async {
    _seedProject();
    await _start(tester);
    await tester.tap(find.text(S.navNeeds));
    await tester.pumpAndSettle();

    expect(find.text('小王'), findsOneWidget);
    expect(find.textContaining('公司'), findsWidgets);
    expect(find.textContaining('月均总成本'), findsWidgets);
  });

  testWidgets('房源库显示成本和条件，点开看到详情', (tester) async {
    final project = _seedProject();
    _seedListing(project, '甲', 650000);
    await _start(tester);

    expect(find.text('甲'), findsOneWidget);
    expect(find.text('甲小区'), findsOneWidget);
    expect(find.text(SLib.hardOk), findsNothing, reason: '还有费用未知，不能写成满足');
    expect(find.text(SLib.hardSoFar), findsOneWidget);
    expect(find.text(SLib.keyUnknownCount(19)), findsOneWidget);
    expect(find.text(SLib.riskUnknownCount(13)), findsOneWidget);
    expect(find.text(Availability.unknown.label), findsOneWidget);

    await tester.tap(find.text('甲'));
    await tester.pumpAndSettle();
    // 顶部摘要和租赁条款区块里各有一份。
    expect(find.text(SDetail.monthlyTotal), findsNWidgets(2));
    expect(find.text(SDetail.moveInCost), findsNWidgets(2));
    expect(find.text('还不知道押金，无法计算'), findsNWidgets(2));
    expect(find.text(SDetail.summaryUnknownCounts(19, 13)), findsOneWidget);
    expect(find.text(Verdict.satisfiedSoFar.label), findsOneWidget);
    expect(find.textContaining(SDetail.excluded), findsWidgets);
    expect(find.text(SDetail.risks), findsOneWidget);
    expect(find.text(S.unknown), findsWidgets);

    await tester.tap(find.text(SDetail.questions));
    await tester.pumpAndSettle();
    expect(find.text(SDetail.copyAll), findsOneWidget);
  });

  testWidgets('不满足硬性条件时卡片写明是哪位居住者', (tester) async {
    final project = _seedProject();
    _seedListing(project, '贵', 900000);
    await _start(tester);
    expect(find.text(SLib.hardViolatedBy(['小王'])), findsOneWidget);
  });

  testWidgets('列表视图的月均总成本带“不含”提示', (tester) async {
    final project = _seedProject();
    _seedListing(project, '甲', 650000);
    _services.settings.libraryAsBoard = false;
    await _start(tester);
    expect(
      find.textContaining(SLib.excludedCount(9), findRichText: true),
      findsOneWidget,
    );
    expect(find.text(SLib.unknownBrief(19, 13)), findsOneWidget);
  });

  testWidgets('通勤填过以后按钮叫“修改”', (tester) async {
    final project = _seedProject();
    final id = _seedListing(project, '甲', 650000);
    await _start(tester);
    await tester.tap(find.text('甲'));
    await tester.pumpAndSettle();
    expect(find.text(SDetail.fill), findsOneWidget);
    expect(find.text(SDetail.modify), findsNothing);

    final resident = _services.workbench.context(project).residents.single;
    _services.workbench.setCommute(id, resident.id, 0, 35);
    await tester.pumpAndSettle();
    expect(find.text(SDetail.fill), findsNothing);
    expect(find.text(SDetail.modify), findsOneWidget);
  });

  testWidgets('手动填写新建一套房源', (tester) async {
    _seedProject();
    await _start(tester);
    await tester.tap(find.text(SLib.newListing));
    await tester.pumpAndSettle();
    await tester.tap(find.text(SLib.manual).last);
    await tester.pumpAndSettle();
    expect(find.text(SLib.communityName), findsOneWidget);

    await tester.enterText(find.byType(EditableText).first, '新填的房子');
    await tester.tap(find.text(S.save));
    await tester.pumpAndSettle();

    final project = _services.workbench.projects().single;
    final listing = _services.workbench.bundles(project.id).single.listing;
    expect(listing.title, '新填的房子');
    expect(find.text(SDetail.overview), findsOneWidget);
  });

  testWidgets('可以撤销 AI 的修改', (tester) async {
    final project = _seedProject();
    final id = _seedListing(project, '乙', 700000);
    _services.workbench.updateListing(id, {
      'monthly_rent': 500000,
    }, actor: Actor.ai('测试客户端'));
    await _start(tester);
    await tester.tap(find.text('乙'));
    await tester.pumpAndSettle();
    expect(find.text(SDetail.markAi), findsWidgets);

    final undo = find.text(S.undo).first;
    await tester.ensureVisible(undo);
    await tester.pumpAndSettle();
    await tester.tap(undo);
    await tester.pumpAndSettle();

    expect(_services.workbench.bundle(id)!.lease.monthlyRent, 700000);
    expect(find.text(SDetail.undone), findsWidgets);
  });

  testWidgets('修改历史面板在各页面都能打开，写明改的是哪套房源', (tester) async {
    final project = _seedProject();
    _seedListing(project, '丙', 600000);
    await _start(tester);
    final line = find.text(SDetail.historyListings(['丙']));
    await tester.tap(find.text(S.navNeeds));
    await tester.pumpAndSettle();
    expect(line, findsNothing, reason: '需求页本身不列修改历史');

    await tester.tap(find.text(S.navHistory));
    await tester.pumpAndSettle();
    expect(line, findsOneWidget);
    for (final page in [S.navLibrary, S.navSettings]) {
      await tester.tap(find.text(page).first);
      await tester.pumpAndSettle();
      expect(line, findsOneWidget, reason: '切换到$page后面板仍然打开');
    }

    await tester.tap(find.widgetWithText(TextButton, S.undo).first);
    await tester.pumpAndSettle();
    expect(_services.workbench.bundles(project), isEmpty);

    await tester.tap(find.byTooltip(S.close));
    await tester.pumpAndSettle();
    expect(line, findsNothing);
  });

  testWidgets('两套房源并排对比并给出结论', (tester) async {
    final project = _seedProject();
    final a = _seedListing(project, '甲', 650000);
    final b = _seedListing(project, '乙', 900000);
    await _start(tester);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(JujianApp)),
    );
    container.read(compareSelectionProvider.notifier).set([a, b]);
    await tester.pumpAndSettle();
    await tester.tap(find.text(S.navCompare));
    await tester.pumpAndSettle();

    expect(find.text(SCompare.conclusions), findsOneWidget);
    expect(find.text(SCompare.onlyDiff), findsOneWidget);
    expect(find.text(Verdict.violated.label), findsOneWidget);
    expect(find.text(Verdict.satisfiedSoFar.label), findsOneWidget);
    expect(find.text('0 元'), findsNothing, reason: '入住首付算不出来时写未知');
    expect(find.text('还不知道押金，无法计算'), findsNWidgets(2));
    expect(find.text(SLib.excludedCount(9)), findsNWidgets(2));
    expect(find.textContaining('电价未知'), findsNothing, reason: '明细收在点开的窗口里');

    await tester.tap(find.text(SLib.excludedCount(9)).first);
    await tester.pumpAndSettle();
    expect(find.text('· 电费（电价未知）'), findsOneWidget);
    await tester.tap(find.text(S.close));
    await tester.pumpAndSettle();

    // 表头不在滚动区域里，向下滚动后仍然看得到。
    await tester.drag(
      find.byType(SingleChildScrollView).last,
      const Offset(0, -600),
    );
    await tester.pumpAndSettle();
    expect(find.text('甲').hitTestable(), findsWidgets);
  });

  testWidgets('设置页可以开启 MCP 并显示连接说明', (tester) async {
    _seedProject();
    await _start(tester);
    await tester.tap(find.text(S.navSettings));
    await tester.pumpAndSettle();
    expect(find.text(SSettings.connectNeedOn), findsOneWidget);
    expect(find.text(SSettings.exportAll), findsOneWidget);
  });

  testWidgets('新建项目时可以按拼音搜索城市，也可以直接输入', (tester) async {
    await _start(tester);
    Future<void> create(String name, String keyword, {String? pick}) async {
      await tester.enterText(find.byType(EditableText).first, name);
      await tester.enterText(find.byType(EditableText).last, keyword);
      await tester.pumpAndSettle();
      if (pick != null) {
        await tester.tap(find.widgetWithText(ListTile, pick).last);
        await tester.pumpAndSettle();
      }
      await tester.tap(find.text(SNeeds.create));
      await tester.pumpAndSettle();
    }

    await tester.tap(find.text(SNeeds.createProject));
    await tester.pumpAndSettle();
    await create('一', 'hangz', pick: '杭州');
    final first = _services.workbench.projects().single;
    expect((first.cityName, first.cityCode), ('杭州', '330100'));

    await tester.tap(find.byIcon(Icons.unfold_more));
    await tester.pumpAndSettle();
    await tester.tap(find.text(S.newProject).last);
    await tester.pumpAndSettle();
    await create('二', '某个小镇');
    final second = _services.workbench.projects().firstWhere(
      (p) => p.name == '二',
    );
    expect((second.cityName, second.cityCode), ('某个小镇', null));
  });

  testWidgets('新建房源的区县从项目所在城市里选', (tester) async {
    _seedProject();
    await _start(tester);
    await tester.tap(find.text(SLib.newListing));
    await tester.pumpAndSettle();
    await tester.tap(find.text(SLib.manual).last);
    await tester.pumpAndSettle();
    final field = find.widgetWithText(TextField, SLib.communityDistrict);
    await tester.ensureVisible(field);
    await tester.enterText(field, '徐');
    await tester.pumpAndSettle();
    expect(find.widgetWithText(ListTile, '浦东新区'), findsNothing);
    await tester.tap(find.widgetWithText(ListTile, '徐汇区'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(field).controller!.text, '徐汇区');
  });

  testWidgets('项目信息平时是摘要，点编辑才展开表单', (tester) async {
    final id = _seedProject();
    await _start(tester);
    await tester.tap(find.text(S.navNeeds));
    await tester.pumpAndSettle();
    expect(find.text('12 个月'), findsOneWidget);
    expect(find.text(SNeeds.groupBudget), findsNothing);

    await tester.tap(find.text(S.edit));
    await tester.pumpAndSettle();
    for (final g in [
      SNeeds.groupBasic,
      SNeeds.groupTime,
      SNeeds.groupBudget,
      SNeeds.usageGroup,
    ]) {
      expect(find.text(g), findsOneWidget);
    }
    expect(find.text(SNeeds.gas).hitTestable(), findsNothing);
    await tester.tap(find.text(SNeeds.usageGroup));
    await tester.pumpAndSettle();
    expect(find.text(SNeeds.gas).hitTestable(), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextField, SNeeds.budgetMax),
      '7000',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text(S.save));
    await tester.pumpAndSettle();
    expect(find.text(SNeeds.groupBudget), findsNothing);
    expect(_services.workbench.context(id).project.budgetMax, 700000);
    expect(_services.workbench.context(id).project.cityCode, '310000');
  });

  testWidgets('搜索页：没有数据源时说明怎么导入；导入后搜索并收藏候选', (tester) async {
    final id = _seedProject();
    await _start(tester);
    await tester.tap(find.text(S.navSearch).first);
    await tester.pumpAndSettle();
    expect(find.text(SSearch.title), findsOneWidget);
    expect(find.text(SSearch.goSettings), findsOneWidget);

    final hub = _services.sources;
    final script = File(
      Directory.current.uri.resolve('../../sdk/examples/demo.js').toFilePath(),
    ).readAsStringSync();
    hub.install(hub.preview(script));
    Future<void> settle() async {
      for (var i = 0; i < 20; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump(const Duration(seconds: 2));
      }
    }

    await settle();
    expect(find.text(SSearch.title), findsNothing);
    expect(find.text(SSrc.search), findsWidgets);
    await tester.tap(find.widgetWithText(FilledButton, SSrc.search));
    await settle();
    expect(find.text(SSrc.from('示例数据源')), findsWidgets);
    expect(find.text(SSrc.saved), findsNothing);

    await tester.tap(find.widgetWithText(FilledButton, SSrc.save).first);
    await settle();
    final bundles = _services.workbench.bundles(id);
    expect(bundles, hasLength(1));
    final source = bundles.single.sources.single;
    expect(source.origin, SourceOrigin.dataSource);
    expect(source.dataSourceId, 'com.example.demo');
    expect(find.text(SSrc.saved), findsOneWidget);

    // 在详情页向数据源检查是否还在出租。
    await tester.tap(find.text(SSrc.saved));
    await settle();
    await tester.tap(find.text(SSrc.checkWith('示例数据源')));
    await settle();
    final listing = _services.workbench.bundles(id).single.listing;
    expect(listing.availability, Availability.available);
    expect(listing.availabilityCheckedAt, isNotNull);
  });

  testWidgets('调试面板列出每次调用，展开看参数和请求', (tester) async {
    _seedProject();
    final hub = _services.sources;
    hub.install(
      hub.preview(
        File(
          Directory.current.uri
              .resolve('../../sdk/examples/demo.js')
              .toFilePath(),
        ).readAsStringSync(),
      ),
    );
    await tester.runAsync(
      () => hub.search('com.example.demo', cityCode: '310000'),
    );
    await _start(tester);
    await tester.tap(find.text(S.navSettings));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text(SSrc.debugOpen));
    await tester.tap(find.text(SSrc.debugOpen));
    await tester.pumpAndSettle();
    expect(find.text(SSrc.debugTitle), findsOneWidget);
    expect(find.text('示例数据源 · search'), findsOneWidget);
    await tester.tap(find.text('示例数据源 · search'));
    await tester.pumpAndSettle();
    expect(find.text(SSrc.debugArgs), findsOneWidget);
    expect(find.textContaining('"city": "310000"'), findsOneWidget);

    await tester.tap(find.text(SSrc.debugClear));
    await tester.pumpAndSettle();
    expect(find.text(SSrc.debugEmpty), findsOneWidget);
  });

  testWidgets('粘贴链接：有数据源能解析时直接入库', (tester) async {
    final id = _seedProject();
    final hub = _services.sources;
    hub.install(
      hub.preview(
        File(
          Directory.current.uri
              .resolve('../../sdk/examples/demo.js')
              .toFilePath(),
        ).readAsStringSync(),
      ),
    );
    await _start(tester);
    Future<void> settle() async {
      for (var i = 0; i < 20; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump(const Duration(seconds: 2));
      }
    }

    await tester.tap(find.text(SLib.newListing).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text(SLib.paste).last);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, SLib.pasteLabel),
      'https://example.com/listing/1003',
    );
    await tester.tap(find.text(SLib.next));
    await settle();
    final bundle = _services.workbench.bundles(id).single;
    expect(bundle.sources.single.origin, SourceOrigin.dataSource);
    expect(bundle.sources.single.platformItemId, '1003');
    expect(bundle.listing.floor, isNotNull);
  });

  testWidgets('窗口宽时需求页和设置页分栏，窄时排成一列', (tester) async {
    _seedProject();
    await _start(tester);
    for (final (page, a, b) in [
      (S.navNeeds, SNeeds.projectInfo, SNeeds.residents),
      (S.navSettings, SSettings.appearance, SSettings.mcp),
    ]) {
      double top(String title) => tester
          .getTopLeft(
            find
                .ancestor(of: find.text(title), matching: find.byType(Card))
                .first,
          )
          .dy;
      tester.view.physicalSize = const Size(2200, 1200);
      await tester.tap(find.text(page).first);
      await tester.pumpAndSettle();
      expect(top(a), top(b));
      expect(tester.getTopRight(find.byType(Card).last).dx, greaterThan(2000));
      tester.view.physicalSize = const Size(1100, 1200);
      await tester.pumpAndSettle();
      expect(top(b), greaterThan(top(a)));
    }
  });
}
