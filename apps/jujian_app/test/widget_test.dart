import 'dart:io';

import 'package:flutter/widgets.dart';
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
import 'package:jujian_core/jujian_core.dart';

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
    expect(find.text(SLib.hardOk), findsOneWidget);

    await tester.tap(find.text('甲'));
    await tester.pumpAndSettle();
    expect(find.text(SDetail.monthlyTotal), findsOneWidget);
    expect(find.text(SDetail.moveInCost), findsOneWidget);
    expect(find.textContaining(SDetail.excluded), findsWidgets);
    expect(find.text(SDetail.risks), findsOneWidget);
    expect(find.text(S.unknown), findsWidgets);

    await tester.tap(find.text(SDetail.questions));
    await tester.pumpAndSettle();
    expect(find.text(SDetail.copyAll), findsOneWidget);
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

  testWidgets('需求页的修改历史写明改的是哪套房源', (tester) async {
    final project = _seedProject();
    _seedListing(project, '丙', 600000);
    await _start(tester);
    await tester.tap(find.text(S.navNeeds));
    await tester.pumpAndSettle();
    expect(find.text(SDetail.historyListings(['丙'])), findsOneWidget);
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
    expect(find.textContaining('不满足'), findsWidgets);
  });

  testWidgets('设置页可以开启 MCP 并显示连接说明', (tester) async {
    _seedProject();
    await _start(tester);
    await tester.tap(find.text(S.navSettings));
    await tester.pumpAndSettle();
    expect(find.text(SSettings.connectNeedOn), findsOneWidget);
    expect(find.text(SSettings.exportAll), findsOneWidget);
  });
}
