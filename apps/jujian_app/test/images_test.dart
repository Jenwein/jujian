import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jujian_app/src/app.dart';
import 'package:jujian_app/src/image_fetch.dart';
import 'package:jujian_app/src/pages/detail_images.dart';
import 'package:jujian_app/src/pages/history_text.dart';
import 'package:jujian_app/src/services.dart';
import 'package:jujian_app/src/settings.dart';
import 'package:jujian_app/src/strings/common.dart';
import 'package:jujian_app/src/strings/detail.dart';
import 'package:jujian_app/src/strings/images.dart';
import 'package:jujian_app/src/widgets/common.dart';
import 'package:jujian_core/jujian_core.dart';
import 'package:jujian_store/jujian_store.dart';
import 'package:material_ui/material_ui.dart';

/// 一张 1×1 的 PNG。
final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA'
  '60e6kgAAAABJRU5ErkJggg==',
);

late Directory _root;
late AppServices _services;
late String _projectId;
final _fetched = <String>[];

Workbench get _wb => _services.workbench;

/// 网址里带 `ok` 的给出图片，带 `html` 的给出网页，其余取不到。
Future<List<int>?> _fakeFetch(Uri url) async {
  _fetched.add('$url');
  if (url.path.contains('ok')) return _png;
  if (url.path.contains('html')) return utf8.encode('<html>不是图片</html>');
  return null;
}

Future<void> _start(
  WidgetTester tester, {
  Future<Uint8List?> Function()? clipboard,
}) async {
  tester.view.physicalSize = const Size(1600, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        servicesProvider.overrideWithValue(_services),
        if (clipboard != null)
          clipboardImageProvider.overrideWithValue(clipboard),
      ],
      child: const JujianApp(),
    ),
  );
  await tester.pumpAndSettle();
}

const _listing = <String, Object?>{
  'title': '锦绣苑两居',
  'rental_type': 'whole',
  'area_sqm': 78,
  'floor': 5,
  'community': {'name': '锦绣苑', 'district_name': '浦东新区'},
  'lease': {'monthly_rent': 650000, 'pay_cycle_months': 3},
  'source': {'platform': '示例平台', 'captured_at': '2026-12-01T08:00:00Z'},
};

String _seed([Map<String, Object?> extra = const {}]) => _wb
    .ingest(
      _projectId,
      normalizeDraft({..._listing, ...extra}),
      origin: SourceOrigin.fileImport,
    )
    .listingId;

void main() {
  setUp(() {
    _fetched.clear();
    _root = Directory.systemTemp.createTempSync('jujian_images_test');
    _services = AppServices.open(
      _root,
      secrets: MemorySecretStore(),
      fetchImage: _fakeFetch,
    );
    _services.settings.language = 'zh';
    uiLanguage = AppLanguage.zh;
    _projectId = _wb.createProject({'name': '春天找房', 'city_name': '上海'}).$1.id;
  });

  tearDown(() async {
    await _services.dispose();
    _root.deleteSync(recursive: true);
  });

  test('按文件开头判断是不是图片', () {
    expect(sniffImage(_png), '.png');
    expect(sniffImage([0xFF, 0xD8, 0xFF, 0xE0]), '.jpg');
    expect(sniffImage(ascii.encode('GIF89a')), '.gif');
    expect(sniffImage(ascii.encode('RIFF....WEBPVP8 ')), '.webp');
    expect(sniffImage(ascii.encode('BM....')), '.bmp');
    expect(sniffImage(utf8.encode('<html>')), isNull);
    expect(sniffImage(ascii.encode('RIFF....WAVE')), isNull);
    expect(sniffImage(const []), isNull);
  });

  test('本机和内网地址不算公网地址', () {
    bool public(String ip) => isPublicAddress(InternetAddress(ip));
    for (final ip in [
      '127.0.0.1',
      '10.1.2.3',
      '172.16.0.1',
      '172.31.255.255',
      '192.168.1.1',
      '169.254.1.1',
      '100.64.0.1',
      '0.0.0.0',
      '224.0.0.1',
      '::1',
      '::',
      'fe80::1',
      'fd00::1',
      '::ffff:192.168.1.1',
    ]) {
      expect(public(ip), isFalse, reason: ip);
    }
    for (final ip in ['8.8.8.8', '172.32.0.1', '2001:4860:4860::8888']) {
      expect(public(ip), isTrue, reason: ip);
    }
  });

  test('不是 http 和 https 的网址、本机地址都不去取', () async {
    expect(await fetchImageOverHttp(Uri.parse('file:///c:/x.png')), isNull);
    expect(
      await fetchImageOverHttp(Uri.parse('http://127.0.0.1/x.png')),
      isNull,
    );
    expect(
      await fetchImageOverHttp(Uri.parse('http://localhost/x.png')),
      isNull,
    );
  });

  test('平台图片保存到本地：是图片的保存，取不到和不是图片的保留网址', () async {
    final id = _seed({
      'images': [
        'https://example.com/ok-1.jpg',
        'https://example.com/gone.jpg',
        'https://example.com/html.jpg',
        'https://example.com/ok-2.jpg',
      ],
    });
    expect(await _services.images.saveMissing(id), 2);
    final images = _wb.bundle(id)!.images;
    expect([for (final a in images) a.isSaved], [true, false, false, true]);
    expect(
      [for (final a in images) a.perceptualHash?.length],
      [16, null, null, 16],
      reason: '保存到本地的图片有感知哈希',
    );
    expect(images.first.mediaType, 'image/png', reason: '类型按内容定，不按网址的后缀');
    expect(_services.data.fileOf(images.first)!.readAsBytesSync(), _png);
    expect(images.first.path, images.last.path, reason: '内容相同的图只存一份');
    expect(_wb.bundle(id)!.cover!.id, images.first.id);

    // 再来一轮只取还没保存的。
    _fetched.clear();
    expect(await _services.images.saveMissing(id), 0);
    expect(_fetched, hasLength(2));

    // 这一轮保存记成一个批次。
    final lines = describeBatch(
      _services.store.batches(listingId: id, limit: 5).first,
      storeLookup(_services.store),
    );
    expect(lines, ['把平台上的图片保存到本地 ×2']);
  });

  testWidgets('详情页标记是否在租，房源库跟着显示', (tester) async {
    final id = _seed();
    await _start(tester);
    await tester.tap(find.text('锦绣苑两居'));
    await tester.pumpAndSettle();

    await tester.tap(find.byType(DropdownButton<Availability>));
    await tester.pumpAndSettle();
    await tester.tap(find.text(Availability.gone.label).last);
    await tester.pumpAndSettle();

    final l = _wb.bundle(id)!.listing;
    expect(l.availability, Availability.gone);
    expect(l.availabilityCheckedAt, isNotNull);
    final date = formatLocalDate(l.availabilityCheckedAt!);
    expect(find.text(SDetail.availabilityCheckedOn(date)), findsOneWidget);
    expect(
      describeBatch(
        _services.store.batches(listingId: id, limit: 1).single,
        storeLookup(_services.store),
      ),
      ['是否在租：还没确认是否在租 → 已下架'],
    );

    await tester.tap(find.byTooltip(S.back));
    await tester.pumpAndSettle();
    expect(find.text(Availability.gone.label), findsOneWidget);
    expect(find.byIcon(Icons.block), findsOneWidget);
  });

  testWidgets('图片区块：粘贴截图、标注、设封面、删除；卡片和对比页显示封面', (tester) async {
    final id = _seed({
      'images': [
        'https://example.com/ok-1.jpg',
        'https://example.com/gone.jpg',
      ],
    });
    final other = _seed({
      'title': '望春园一居',
      'floor': 9,
      'community': {'name': '望春园', 'district_name': '徐汇区'},
    });
    await tester.runAsync(() => _services.images.saveMissing(id));

    Uint8List? clip;
    await _start(tester, clipboard: () async => clip);
    expect(find.byType(StoredImage), findsOneWidget, reason: '只有有图的那张卡片显示封面');

    await tester.tap(find.text('锦绣苑两居'));
    await tester.pumpAndSettle();
    expect(find.text(SImages.counts(2, 0)), findsOneWidget);
    expect(find.text(SImages.notSaved), findsOneWidget);
    expect(find.text(SImages.cover), findsOneWidget);
    expect(find.textContaining('示例平台 上的图片 · 2026-12-01'), findsNWidgets(2));

    // 剪贴板里没有图片时提示，有图片时加为自己的图片。
    await tester.tap(find.text(SImages.paste));
    await tester.pumpAndSettle();
    expect(find.text(SImages.clipboardEmpty), findsOneWidget);
    clip = Uint8List.fromList(_png);
    await tester.tap(find.text(SImages.paste));
    await tester.pumpAndSettle();
    var images = _wb.bundle(id)!.images;
    expect(images, hasLength(3));
    final mine = images.last;
    expect(mine.ownerEntity, EntityType.listing.code);
    expect(mine.originalName, '${SImages.pastedName}.png');
    expect(find.text(SImages.counts(2, 1)), findsOneWidget);

    // 放大查看自己加的那张，标注房间并设为封面。
    await tester.tap(find.textContaining('${SImages.fromOwn} · '));
    await tester.pumpAndSettle();
    expect(find.textContaining(SImages.position(3, 3)), findsOneWidget);
    await tester.tap(find.text(SImages.roomNone));
    await tester.pumpAndSettle();
    await tester.tap(find.text(ImageRoom.bedroom.label).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text(SImages.setCover));
    await tester.pumpAndSettle();
    images = _wb.bundle(id)!.images;
    expect(images.last.room, ImageRoom.bedroom);
    expect(_wb.bundle(id)!.cover!.id, mine.id);
    expect(find.text(SImages.unsetCover), findsOneWidget);

    // 翻到下一张（回到第一张平台图），删掉它。
    await tester.tap(find.byTooltip(SImages.next));
    await tester.pumpAndSettle();
    expect(find.textContaining(SImages.position(1, 3)), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, S.delete));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, S.delete));
    await tester.pumpAndSettle();
    expect(_wb.bundle(id)!.images, hasLength(2));
    await tester.tap(find.byTooltip(S.close));
    await tester.pumpAndSettle();

    // 对比页有一行封面图，没有图的那套留空。
    await tester.tap(find.byTooltip(S.back));
    await tester.pumpAndSettle();
    for (final box in tester.widgetList<Checkbox>(find.byType(Checkbox))) {
      box.onChanged!(true);
    }
    await tester.pumpAndSettle();
    await tester.tap(find.text(S.navCompare));
    await tester.pumpAndSettle();
    expect(find.text(SImages.compareRow), findsOneWidget);
    expect(find.byType(StoredImage), findsOneWidget);
    expect(_wb.bundle(other)!.cover, isNull);
  });

  testWidgets('没有图片时卡片和对比页不多出东西', (tester) async {
    _seed();
    _seed({
      'title': '望春园一居',
      'floor': 9,
      'community': {'name': '望春园', 'district_name': '徐汇区'},
    });
    await _start(tester);
    expect(find.byType(StoredImage), findsNothing);
    for (final box in tester.widgetList<Checkbox>(find.byType(Checkbox))) {
      box.onChanged!(true);
    }
    await tester.pumpAndSettle();
    await tester.tap(find.text(S.navCompare));
    await tester.pumpAndSettle();
    expect(find.text(SImages.compareRow), findsNothing);
  });

  testWidgets('把文件加为图片：不是图片的跳过并提示', (tester) async {
    final id = _seed();
    final photo = File('${_root.path}/客厅.PNG')..writeAsBytesSync(_png);
    final text = File('${_root.path}/说明.jpg')..writeAsStringSync('不是图片');
    await _start(tester);
    await tester.tap(find.text('锦绣苑两居'));
    await tester.pumpAndSettle();
    expect(find.text(SImages.empty), findsOneWidget);

    final context = tester.element(find.byType(ImagesSection));
    final ref = ProviderScope.containerOf(context);
    await tester.runAsync(() async {
      final services = ref.read(servicesProvider);
      for (final f in [photo, text]) {
        final bytes = f.readAsBytesSync();
        final ext = sniffImage(bytes);
        if (ext == null) continue;
        services.data.addBytes(
          services.workbench,
          bytes,
          name: '客厅$ext',
          ownerEntity: EntityType.listing,
          ownerId: id,
        );
      }
    });
    await tester.pumpAndSettle();
    final image = _wb.bundle(id)!.images.single;
    expect(image.originalName, '客厅.png');
    expect(image.mediaType, 'image/png');
    expect(find.text(SImages.counts(0, 1)), findsOneWidget);
    expect(
      describeBatch(
        _services.store.batches(listingId: id, limit: 1).single,
        storeLookup(_services.store),
      ),
      ['添加图片“客厅.png”'],
    );
  });
}
