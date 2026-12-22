import 'dart:io';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jujian_app/src/app.dart';
import 'package:jujian_app/src/services.dart';
import 'package:jujian_app/src/settings.dart';
import 'package:jujian_app/src/strings/common.dart';
import 'package:jujian_app/src/strings/detail.dart';
import 'package:jujian_app/src/strings/listings.dart';
import 'package:jujian_app/src/strings/needs.dart';
import 'package:jujian_app/src/strings/settings.dart';
import 'package:jujian_app/src/theme.dart';
import 'package:jujian_core/jujian_core.dart';
import 'package:material_ui/material_ui.dart';

late Directory _root;
late AppServices _services;

Future<void> _start(WidgetTester tester, {Locale? system}) async {
  tester.view.physicalSize = const Size(1900, 1200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  if (system != null) {
    tester.platformDispatcher.localeTestValue = system;
    tester.platformDispatcher.localesTestValue = [system];
  }
  await tester.pumpWidget(
    ProviderScope(
      overrides: [servicesProvider.overrideWithValue(_services)],
      child: const JujianApp(),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, String text) async {
  final f = find.text(text).first;
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

ThemeData _theme(WidgetTester tester) =>
    Theme.of(tester.element(find.text(S.appName).first));

/// 建两套房源，用户内容全用英文，这样界面上出现的中文都是没翻译到的。
List<String> _seed() {
  final wb = _services.workbench;
  final project = wb.createProject({'name': 'Spring move'}).$1;
  final resident = wb.upsertResident(project.id, {
    'name': 'Ann',
    'destinations': [
      {'name': 'Office', 'mode': 'transit', 'max_minutes': 45},
    ],
  }).$1;
  wb.setCriteria(resident.id, [
    {
      'kind': 'hard',
      'field_key': 'monthly_total',
      'op': 'lte',
      'value': 800000,
    },
    {
      'kind': 'soft',
      'field_key': 'orientation',
      'op': 'eq',
      'value': 'ns',
      'weight': 3,
    },
  ]);
  return [
    for (final (title, rent) in [('Flat A', 650000), ('Flat B', 900000)])
      wb
          .ingest(
            project.id,
            normalizeDraft({
              'title': title,
              'rental_type': 'whole',
              'orientation': 'ns',
              'facilities': ['fridge', 'bed'],
              'community': {'name': '$title Gardens'},
              'lease': {
                'monthly_rent': rent,
                'pay_cycle_months': 3,
                'other_fees': [
                  {'name': 'Parking', 'amount': 30000, 'cycle': 'monthly'},
                ],
              },
            }),
            origin: SourceOrigin.manual,
            actor: Actor.user,
          )
          .listingId,
  ];
}

final _cjk = RegExp('[\u3000-\u303f\u4e00-\u9fff\uff00-\uffef]');

/// 屏幕上带中文或中文标点的文字，不算本来就用中文写的“简体中文”。
Set<String> _chinese(WidgetTester tester) => {
  for (final w in tester.widgetList<RichText>(find.byType(RichText)))
    if (_cjk.hasMatch(w.text.toPlainText())) w.text.toPlainText(),
  for (final w in tester.widgetList<Tooltip>(find.byType(Tooltip)))
    if (_cjk.hasMatch(w.message ?? '')) w.message!,
}..remove(SSettings.languageZh);

double _contrast(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  return (max(x, y) + 0.05) / (min(x, y) + 0.05);
}

void main() {
  setUp(() {
    _root = Directory.systemTemp.createTempSync('jujian_appearance_test');
    _services = AppServices.open(_root, secrets: MemorySecretStore());
    uiLanguage = AppLanguage.zh;
  });

  tearDown(() async {
    uiLanguage = AppLanguage.zh;
    await _services.dispose();
    _root.deleteSync(recursive: true);
  });

  testWidgets('默认跟随系统语言：中文系统用中文，其他用英文，系统改变时跟着变', (tester) async {
    _seed();
    await _start(tester, system: const Locale('zh', 'CN'));
    expect(find.text('房源库'), findsWidgets);

    tester.platformDispatcher.localeTestValue = const Locale('fr');
    tester.platformDispatcher.localesTestValue = const [Locale('fr')];
    await tester.pumpAndSettle();
    expect(find.text('房源库'), findsNothing);
    expect(find.text('Listings'), findsWidgets);
  });

  testWidgets('在设置里换语言立即生效并记住', (tester) async {
    _seed();
    await _start(tester, system: const Locale('zh', 'CN'));
    await _tap(tester, S.navSettings);
    await _tap(tester, SSettings.languageEn);
    expect(find.text('Appearance'), findsOneWidget);
    expect(_chinese(tester), isEmpty);
    expect(AppSettings(File('${_root.path}/settings.json')).language, 'en');
    await _tap(tester, SSettings.languageZh);
    expect(find.text('外观'), findsOneWidget);
  });

  testWidgets('英文界面的各个页面都没有漏翻的文字', (tester) async {
    final ids = _seed();
    _services.settings.language = 'en';
    await _start(tester);
    void check(String where) =>
        expect(_chinese(tester), isEmpty, reason: where);

    check('listings');
    await _tap(tester, S.navNeeds);
    check('needs');
    await _tap(tester, S.edit);
    await _tap(tester, SNeeds.usageGroup);
    check('project form');
    await _tap(tester, S.navHistory);
    check('history');
    await tester.tap(find.byTooltip(S.close));
    await _tap(tester, S.navSettings);
    check('settings');
    await _tap(tester, S.navSearch);
    check('search');
    ProviderScope.containerOf(tester.element(find.byType(JujianApp)))
        .read(compareSelectionProvider.notifier)
        .set(ids);
    await _tap(tester, S.navCompare);
    check('compare');
    await _tap(tester, S.navLibrary);
    await _tap(tester, SLib.list);
    check('table');
    await _tap(tester, 'Flat A');
    check('detail');
    await _tap(tester, SDetail.questions);
    check('questions');
    await _tap(tester, S.close);
    await tester.tap(find.byTooltip(S.back));
    await tester.pumpAndSettle();
    await _tap(tester, SLib.newListing);
    await _tap(tester, SLib.manual);
    await tester.tap(find.byIcon(Icons.expand_more));
    await tester.pumpAndSettle();
    check('form');
  });

  testWidgets('首次启动跟随系统的深浅，系统切换时立即跟着变', (tester) async {
    _seed();
    expect(_services.settings.themeMode, 'system');
    await _start(tester, system: const Locale('zh', 'CN'));
    expect(_theme(tester).brightness, Brightness.light);

    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    await tester.pumpAndSettle();
    expect(_theme(tester).brightness, Brightness.dark);
    await _tap(tester, S.navSettings);
    expect(find.text(SSettings.themeNow(dark: true)), findsOneWidget);
  });

  testWidgets('配色和深浅分开选，互不影响', (tester) async {
    _seed();
    await _start(tester, system: const Locale('zh', 'CN'));
    await _tap(tester, S.navSettings);
    for (final p in palettes) {
      await tester.tap(
        find.widgetWithText(ChoiceChip, SSettings.paletteName(p.code)),
      );
      await tester.pumpAndSettle();
      expect(_services.settings.palette, p.code);
      expect(_services.settings.themeMode, 'system');
      expect(
        _theme(tester).colorScheme.primary,
        schemeOf(p, Brightness.light).primary,
      );
    }
    await _tap(tester, SSettings.themeDark);
    expect(_services.settings.palette, palettes.last.code);
    expect(_theme(tester).brightness, Brightness.dark);
  });

  test('状态色在每套配色的浅色和深色下都看得清、分得开', () {
    for (final p in palettes) {
      for (final b in Brightness.values) {
        final s = schemeOf(p, b);
        final states = [
          okColors(s),
          cautionColors(s),
          (s.errorContainer, s.onErrorContainer),
          (s.tertiaryContainer, s.onTertiaryContainer),
        ];
        for (final (bg, fg) in states) {
          expect(_contrast(bg, fg), greaterThan(4.5), reason: '${p.code} $b');
          expect(
            _contrast(fg, s.surfaceContainerLowest),
            greaterThan(4.5),
            reason: '${p.code} $b',
          );
        }
        expect({for (final (bg, _) in states) bg}, hasLength(4));
        expect(_contrast(s.error, s.surfaceContainerLowest), greaterThan(4.5));
        expect(
          _contrast(s.tertiary, s.surfaceContainerLowest),
          greaterThan(4.5),
        );
      }
    }
  });
}
