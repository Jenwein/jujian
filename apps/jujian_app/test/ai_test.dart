import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jujian_ai/jujian_ai.dart';
import 'package:jujian_app/src/app.dart';
import 'package:jujian_app/src/services.dart';
import 'package:jujian_app/src/settings.dart';
import 'package:jujian_app/src/strings/common.dart';
import 'package:jujian_app/src/strings/compare.dart';
import 'package:jujian_app/src/strings/detail.dart';
import 'package:jujian_app/src/strings/listings.dart';
import 'package:jujian_app/src/strings/settings.dart';
import 'package:jujian_core/jujian_core.dart';
import 'package:material_ui/material_ui.dart';

/// 回固定内容的服务商。
class _FakeProvider implements AiProvider {
  String reply = '';
  AiException? failure;
  final requests = <AiRequest>[];

  @override
  Future<String> complete(AiRequest request) async {
    requests.add(request);
    if (failure != null) throw failure!;
    return reply;
  }
}

class _NoSecretStore implements SecretStore {
  @override
  Future<String?> read(String key) => throw const SecretStoreUnavailable();

  @override
  Future<void> write(String key, String value) =>
      throw const SecretStoreUnavailable();
}

late Directory _root;
late AppServices _services;
late _FakeProvider _fake;
String? _createdWith;

AppServices _open(SecretStore secrets) => AppServices.open(
  _root,
  secrets: secrets,
  aiProvider: (baseUrl, model, key) {
    _createdWith = '$baseUrl|$model|$key';
    return _fake;
  },
);

Future<void> _configure() async {
  await _services.ai.init();
  await _services.ai.save(
    baseUrl: 'https://api.example.com',
    model: 'test-model',
    key: 'sk-test',
  );
}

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

String _seedProject() => _services.workbench
    .createProject({'name': '春天找房', 'city_name': '上海'})
    .$1
    .id;

String _seedListing(String projectId, String title, int rent) => _services
    .workbench
    .ingest(
      projectId,
      normalizeDraft({
        'title': title,
        'rental_type': 'whole',
        'lease': {'monthly_rent': rent},
      }),
      origin: SourceOrigin.manual,
    )
    .listingId;

void main() {
  setUp(() {
    _root = Directory.systemTemp.createTempSync('jujian_ai_test');
    _fake = _FakeProvider();
    _createdWith = null;
    _services = _open(MemorySecretStore());
    _services.settings.language = 'zh';
    uiLanguage = AppLanguage.zh;
  });

  tearDown(() async {
    await _services.dispose();
    _root.deleteSync(recursive: true);
  });

  group('配置', () {
    test('地址、模型和密钥都有才算配置好；地址和模型记在设置里', () async {
      await _services.ai.init();
      expect(_services.ai.state.configured, isFalse);
      expect(_services.ai.features, isNull);

      expect(
        await _services.ai.save(
          baseUrl: ' https://api.example.com ',
          model: ' test-model ',
          key: ' sk-test ',
        ),
        isNull,
      );
      expect(_services.ai.state.configured, isTrue);
      expect(_createdWith, 'https://api.example.com|test-model|sk-test');
      expect(_services.settings.aiBaseUrl, 'https://api.example.com');
      expect(
        File('${_root.path}/settings.json').readAsStringSync(),
        isNot(contains('sk-test')),
      );
    });

    test('只改模型时沿用已保存的密钥', () async {
      await _configure();
      await _services.ai.save(
        baseUrl: 'https://api.example.com',
        model: 'other-model',
      );
      expect(_createdWith, 'https://api.example.com|other-model|sk-test');
    });

    test('地址写得不对时不保存并说明', () async {
      await _services.ai.init();
      final problem = await _services.ai.save(
        baseUrl: '不是地址',
        model: 'm',
        key: 'k',
      );
      expect(problem, isNotNull);
      expect(_services.ai.state.configured, isFalse);
    });

    test('清除密钥后回到未配置', () async {
      await _configure();
      await _services.ai.clearKey();
      expect(_services.ai.state.configured, isFalse);
      expect(_services.ai.state.model, 'test-model');
    });

    test('测试连接：成功为空，失败带回原因', () async {
      await _configure();
      _fake.reply = '收到';
      expect(await _services.ai.test(), isNull);
      _fake.failure = const AiException(AiErrorKind.invalidKey, 'HTTP 401');
      expect(await _services.ai.test(), contains('401'));
    });

    test('密钥没有地方保存时说明原因', () async {
      await _services.dispose();
      _services = _open(_NoSecretStore());
      await _services.ai.init();
      await _services.ai.save(
        baseUrl: 'https://api.example.com',
        model: 'm',
        key: 'k',
      );
      expect(_services.ai.state.noSecretStore, isTrue);
      expect(_services.ai.state.configured, isFalse);
    });
  });

  group('界面', () {
    testWidgets('没有配置时不显示 AI 的入口，设置页说明配置后可用的功能', (tester) async {
      final project = _seedProject();
      final a = _seedListing(project, '甲', 650000);
      final b = _seedListing(project, '乙', 900000);
      await tester.runAsync(_services.ai.init);
      await _start(tester);

      await tester.tap(find.text(SLib.newListing).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text(SLib.paste).last);
      await tester.pumpAndSettle();
      expect(find.text(SLib.pasteImage), findsNothing);
      await tester.tap(find.text(S.cancel));
      await tester.pumpAndSettle();

      final container = ProviderScope.containerOf(
        tester.element(find.byType(JujianApp)),
      );
      container.read(compareSelectionProvider.notifier).set([a, b]);
      await tester.tap(find.text(S.navCompare));
      await tester.pumpAndSettle();
      expect(find.text(SCompare.aiSummary), findsNothing);

      await tester.tap(find.text(S.navSettings));
      await tester.pumpAndSettle();
      expect(find.text(SSettings.aiHint), findsOneWidget);
      expect(find.textContaining(SSettings.aiOff), findsWidgets);
    });

    testWidgets('设置页：改了输入后旧的结果提示消失，测试用的是现在填的内容', (tester) async {
      await tester.runAsync(_services.ai.init);
      await tester.runAsync(
        () => _services.ai.save(
          baseUrl: 'https://api.example.com',
          model: 'ds',
          key: 'sk-test',
        ),
      );
      _fake.failure = const AiException(AiErrorKind.service, 'HTTP 400 ds');
      await _start(tester);
      await tester.tap(find.text(S.navSettings));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text(SSettings.aiTest));
      await tester.tap(find.text(SSettings.aiTest));
      await tester.pumpAndSettle();
      expect(find.textContaining('HTTP 400 ds'), findsOneWidget);

      await tester.enterText(
        find.widgetWithText(TextField, SSettings.aiModel),
        'good-model',
      );
      await tester.pump();
      expect(find.textContaining('HTTP 400 ds'), findsNothing);

      _fake.failure = null;
      _fake.reply = '收到';
      await tester.tap(find.text(SSettings.aiTest));
      await tester.pumpAndSettle();
      expect(_createdWith, 'https://api.example.com|good-model|sk-test');
      expect(_services.settings.aiModel, 'good-model');
      expect(find.text(SSettings.aiTestOk), findsOneWidget);
    });

    testWidgets('粘贴文字：AI 整理成草稿，核对保存后记为 AI 录入', (tester) async {
      final project = _seedProject();
      await tester.runAsync(_configure);
      _fake.reply = jsonEncode({
        'title': '汤臣豪园两居',
        'rental_type': 'whole',
        'bedrooms': 2,
        'community': {'name': '汤臣豪园'},
        'lease': {'monthly_rent': 650000},
        'publisher': {'name': '王先生', 'phone': '13800001234'},
      });
      await _start(tester);

      await tester.tap(find.text(SLib.newListing).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text(SLib.paste).last);
      await tester.pumpAndSettle();
      expect(find.text(SLib.pasteImage), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextField, SLib.pasteLabel),
        '汤臣豪园 两室 月租 6500',
      );
      await tester.tap(find.text(SLib.next));
      await tester.pumpAndSettle();

      // 表单按草稿填好，原文在旁边。
      expect(find.text(SLib.aiDraftNotice(0)), findsOneWidget);
      expect(find.text('汤臣豪园两居'), findsOneWidget);
      expect(find.text('汤臣豪园'), findsOneWidget);
      expect(find.text('汤臣豪园 两室 月租 6500'), findsOneWidget);
      expect(_services.workbench.bundles(project), isEmpty);

      await tester.tap(find.text(S.save));
      await tester.pumpAndSettle();

      final bundle = _services.workbench.bundles(project).single;
      expect(bundle.listing.title, '汤臣豪园两居');
      expect(bundle.listing.bedrooms, 2);
      expect(bundle.lease.monthlyRent, 650000);
      expect(bundle.community!.name, '汤臣豪园');
      expect(bundle.sources.single.origin, SourceOrigin.ai);
      expect(bundle.sources.single.rawText, '汤臣豪园 两室 月租 6500');
      expect(bundle.contacts.single.phone, '13800001234');
      final batch = _services.store.batches(listingId: bundle.listing.id).last;
      expect(batch.actor, Actor.builtinAi);
    });

    testWidgets('粘贴文字：AI 失败时改为手动填写，原文保留', (tester) async {
      final project = _seedProject();
      await tester.runAsync(_configure);
      _fake.failure = const AiException(AiErrorKind.quota, 'HTTP 402');
      await _start(tester);

      await tester.tap(find.text(SLib.newListing).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text(SLib.paste).last);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, SLib.pasteLabel),
        '一段原文',
      );
      await tester.tap(find.text(SLib.next));
      await tester.pumpAndSettle();

      expect(find.textContaining('HTTP 402'), findsOneWidget);
      expect(find.text(SLib.aiDraftNotice(0)), findsNothing);
      expect(find.text('一段原文'), findsOneWidget);
      await tester.enterText(find.byType(EditableText).first, '手填的');
      await tester.tap(find.text(S.save));
      await tester.pumpAndSettle();
      final bundle = _services.workbench.bundles(project).single;
      expect(bundle.sources.single.origin, SourceOrigin.manual);
      expect(bundle.sources.single.rawText, '一段原文');
    });

    testWidgets('要问的问题可以让 AI 整理', (tester) async {
      final project = _seedProject();
      _seedListing(project, '甲房', 650000);
      await tester.runAsync(_configure);
      _fake.reply = jsonEncode({
        'groups': [
          {
            'title': '费用',
            'questions': ['押金是几个月的租金？'],
          },
        ],
        'check_on_site': ['白天的采光'],
      });
      await _start(tester);
      await tester.tap(find.text('甲房').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text(SDetail.questions));
      await tester.pumpAndSettle();
      await tester.tap(find.text(SDetail.questionsOrganize));
      await tester.pumpAndSettle();
      expect(find.text(SDetail.questionsByAi), findsOneWidget);
      expect(find.textContaining('押金是几个月的租金？'), findsOneWidget);
      expect(find.textContaining('白天的采光'), findsOneWidget);
    });

    testWidgets('对比页可以生成 AI 小结', (tester) async {
      final project = _seedProject();
      final a = _seedListing(project, '甲', 650000);
      final b = _seedListing(project, '乙', 900000);
      await tester.runAsync(_configure);
      _fake.reply = '甲更便宜，乙信息更少。';
      await _start(tester);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(JujianApp)),
      );
      container.read(compareSelectionProvider.notifier).set([a, b]);
      await tester.tap(find.text(S.navCompare));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text(SCompare.aiSummaryMake));
      await tester.tap(find.text(SCompare.aiSummaryMake));
      await tester.pumpAndSettle();
      expect(find.text('甲更便宜，乙信息更少。'), findsOneWidget);
      expect(find.text(SCompare.aiSummaryRedo), findsOneWidget);
    });
  });
}
