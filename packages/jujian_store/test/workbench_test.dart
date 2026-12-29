import 'package:jujian_core/jujian_core.dart';
import 'package:jujian_store/jujian_store.dart';
import 'package:test/test.dart';

import 'support.dart';

void main() {
  group('入库', () {
    test('建出房源、租赁条款、小区、关键字段的出处和风险项', () {
      final f = Fixture();
      final r = f.ingest(sampleListing);
      expect(r.merged, isFalse);
      final b = f.wb.bundle(r.listingId)!;
      expect(b.listing.title, '甲小区两居');
      expect(b.listing.areaSqm, 78);
      expect(b.lease.monthlyRent, 650000);
      expect(b.community!.name, '甲小区');
      expect(b.community!.districtName, '浦东新区');
      expect(b.sources, isEmpty, reason: '手动填写且没有原文时不建来源记录');
      expect(b.claims.map((c) => c.fieldKey).toSet(), {
        'landlord_type',
        'area_sqm',
        'floor',
        'monthly_rent',
        'deposit_amount',
        'pay_cycle_months',
      });
      expect(b.claims.every((c) => c.origin == ClaimOrigin.user), isTrue);
      expect(b.claims.every((c) => !c.verified), isTrue);
      expect(b.risks, hasLength(13));
      expect(
        f.store.batch(r.batchId)!.entries.first.entity,
        EntityType.community,
      );
    });

    test('文件导入和 AI 录入都留下来源记录，出处标明来历', () {
      final f = Fixture();
      final file = f.ingest(sampleListing, origin: SourceOrigin.fileImport);
      final fb = f.wb.bundle(file.listingId)!;
      expect(fb.sources.single.origin, SourceOrigin.fileImport);
      expect(fb.sources.single.normalized!['title'], '甲小区两居');
      expect(fb.claims.first.origin, ClaimOrigin.sourceRecord);
      expect(fb.claims.first.sourceRecordId, fb.sources.single.id);

      final ai = f.ingest(
        {
          'title': '另一套',
          'lease': {'monthly_rent': 500000},
        },
        origin: SourceOrigin.ai,
        actor: Actor.ai('c'),
      );
      final ab = f.wb.bundle(ai.listingId)!;
      expect(ab.sources.single.origin, SourceOrigin.ai);
      expect(ab.claims.single.origin, ClaimOrigin.ai);
    });

    test('数据源的房源入库：记下数据源和发布者，再来一条时沿用同一个联系人', () {
      final f = Fixture();
      final draft = normalizeDraft({
        ...sampleListing,
        'source': {'platform': '示例', 'platform_item_id': '1'},
      });
      final r = f.wb.ingest(
        f.projectId,
        draft,
        origin: SourceOrigin.dataSource,
        dataSourceId: 'com.example.demo',
        publisher: {'name': '张先生', 'role': 'agent', 'company': '某门店'},
      );
      var b = f.wb.bundle(r.listingId)!;
      expect(b.sources.single.dataSourceId, 'com.example.demo');
      expect(b.contacts.single.name, '张先生');
      expect(b.sources.single.publisherContactId, b.contacts.single.id);

      f.wb.ingest(
        f.projectId,
        draft,
        origin: SourceOrigin.dataSource,
        dataSourceId: 'com.example.demo',
        publisher: {'name': '张先生'},
      );
      b = f.wb.bundle(r.listingId)!;
      expect(b.sources, hasLength(2));
      expect(b.contacts, hasLength(1));
      expect(b.sources.last.publisherContactId, b.contacts.single.id);
    });

    test('小区叫法相近时，确认是同一个才提示可能是同一套', () {
      final f = Fixture();
      Map<String, Object?> raw(String community) => {
        ...sampleListing,
        'community': {'name': community, 'district_name': '浦东新区'},
      };
      f.ingest(raw('锦绣苑'));
      final draft = normalizeDraft(raw('锦绣苑小区'));
      final plan = f.wb.plan(f.projectId, draft);
      expect(plan.communityMatch!.kind, CommunityMatchKind.normalized);
      expect(plan.duplicates.single.tier, DuplicateTier.likely);
      expect(
        f.wb.plan(f.projectId, draft, acceptCommunityMatch: false).duplicates,
        isEmpty,
      );

      final r = f.ingest(raw('锦绣苑小区'), acceptCommunityMatch: true);
      expect(f.wb.communities().single.aliases, ['锦绣苑小区']);
      expect(f.wb.duplicateHints(f.projectId).keys, contains(r.listingId));
    });

    test('来源记录带收集时间时，说法的时间就是收集时间', () {
      final f = Fixture();
      final r = f.ingest({
        ...sampleListing,
        'source': {'platform': '示例平台', 'captured_at': '2026-12-01T08:00:00Z'},
      }, origin: SourceOrigin.fileImport);
      final b = f.wb.bundle(r.listingId)!;
      expect(b.sources.single.capturedAt, DateTime.utc(2026, 12, 1, 8));
      expect(
        b.claims.every((c) => c.statedAt == DateTime.utc(2026, 12, 1, 8)),
        isTrue,
      );
    });

    test('同名同区的小区直接对应，不重复建', () {
      final f = Fixture();
      f.ingest(sampleListing);
      f.ingest({...sampleListing, 'title': '第二套', 'floor': 9});
      expect(f.wb.communities(), hasLength(1));
    });

    test('需要确认的小区对应：确认后采用并记入别名，否则新建', () {
      final f = Fixture();
      f.ingest(sampleListing);
      final draft = {
        'title': '二期的一套',
        'community': {'name': '甲小区二期', 'district_name': '浦东新区'},
      };
      final plan = f.wb.plan(f.projectId, normalizeDraft(draft));
      expect(plan.communityMatch!.kind, CommunityMatchKind.normalized);

      f.ingest(draft);
      expect(f.wb.communities(), hasLength(2));

      final g = Fixture();
      g.ingest(sampleListing);
      g.ingest(draft, acceptCommunityMatch: true);
      expect(g.wb.communities().single.aliases, ['甲小区二期']);
    });

    test('确定是同一套时并入已有房源，新增来源记录和说法', () {
      final f = Fixture();
      final src = {
        'platform': '示例平台',
        'platform_item_id': '123',
        'raw_text': '第一次',
      };
      final first = f.ingest({...sampleListing, 'source': src});
      final second = f.ingest({
        'title': '同一套的另一条',
        'elevator': false,
        'lease': {'monthly_rent': 630000},
        'source': {...src, 'raw_text': '第二次'},
      }, origin: SourceOrigin.fileImport);
      expect(second.merged, isTrue);
      expect(second.listingId, first.listingId);
      expect(second.reason, '示例平台上的房源编号相同');
      expect(f.wb.bundles(f.projectId), hasLength(1));
      final b = f.wb.bundle(first.listingId)!;
      expect(b.sources, hasLength(2));
      expect(b.listing.title, '甲小区两居', reason: '标题保持原样');
      expect(b.listing.elevator, isFalse, reason: '原来未知的字段补上');
      expect(b.lease.monthlyRent, 630000, reason: '最新的说法成为当前值');
      expect(conflictingFields(b.claims), {'monthly_rent'});
    });

    test('有迹象：同小区、发布者电话相同且户型相同时给出提示；相同的照片也算', () {
      final f = Fixture();
      const publisher = {'name': '王经理', 'phone': '138 0000 1234'};
      final a = f.wb.ingest(
        f.projectId,
        normalizeDraft(sampleListing),
        origin: SourceOrigin.dataSource,
        dataSourceId: 'com.example.demo',
        publisher: publisher,
      );
      final draft = normalizeDraft({
        ...sampleListing,
        'title': '另一条发布',
        'floor': 11,
        'area_sqm': 90,
      });
      expect(f.wb.plan(f.projectId, draft).duplicates, isEmpty);
      final finding = f.wb
          .plan(f.projectId, draft, publisher: {'phone': '13800001234'})
          .duplicates
          .single;
      expect(finding.tier, DuplicateTier.sign);
      expect(finding.reasons, ['同小区', '发布者的电话相同，户型相同']);

      // 没有发布者信息的另一套：图片的感知哈希相同后出现提示。
      final b = f.wb.ingest(f.projectId, draft, origin: SourceOrigin.manual);
      expect(b.merged, isFalse);
      expect(f.wb.duplicateHints(f.projectId), isEmpty);
      final ids = [
        for (final id in [a.listingId, b.listingId])
          f.wb
              .addAttachment({
                'owner_entity': EntityType.listing.code,
                'owner_id': id,
                'path': 'attachments/aa/$id.jpg',
                'media_type': 'image/jpeg',
              })
              .$1
              .id,
      ];
      f.wb.saveImageHashes({
        ids[0]: 'a5a5a5a5a5a5a5a5',
        ids[1]: 'a5a5a5a5a5a5a5a4',
      });
      final hint = f.wb.duplicateHints(f.projectId)[a.listingId]!.single;
      expect(hint.tier, DuplicateTier.sign);
      expect(hint.reasons, ['同小区', '有 1 张相同的照片']);
    });

    test('很可能是同一套时照常新建，并给出提示', () {
      final f = Fixture();
      final a = f.ingest(sampleListing);
      final draft = normalizeDraft({
        ...sampleListing,
        'title': '看着像同一套',
        'lease': {'monthly_rent': 640000},
      });
      expect(
        f.wb.plan(f.projectId, draft).duplicates.single.tier,
        DuplicateTier.likely,
      );
      final b = f.wb.ingest(f.projectId, draft, origin: SourceOrigin.manual);
      expect(b.merged, isFalse);
      final hints = f.wb.duplicateHints(f.projectId);
      expect(hints[a.listingId]!.single.listingId, b.listingId);
      expect(hints[b.listingId]!.single.listingId, a.listingId);

      f.wb.markDistinct(a.listingId, b.listingId);
      expect(f.wb.duplicateHints(f.projectId), isEmpty);
    });
  });

  group('字段出处', () {
    test('修改关键字段记一条说法，当前值按规则选取', () {
      final f = Fixture();
      final id = f.ingest(sampleListing).listingId;
      final (contact, _) = f.wb.upsertContact(id, {
        'name': '王中介',
        'role': 'agent',
      });
      f.wb.updateListing(id, {
        'monthly_rent': 630000,
        'title': '改名',
      }, claim: ClaimInfo(statedBy: contact.id));
      var b = f.wb.bundle(id)!;
      expect(b.lease.monthlyRent, 630000);
      expect(b.listing.title, '改名');
      final rentClaims = claimsByField(b.claims)['monthly_rent']!;
      expect(rentClaims, hasLength(2));
      expect(rentClaims.first.statedBy, contact.id);
      expect(b.claims.where((c) => c.fieldKey == 'title'), isEmpty);

      // 把较早的那条标为本人核实后，它成为当前值。
      f.wb.setClaimVerified(rentClaims.last.id, true);
      b = f.wb.bundle(id)!;
      expect(b.lease.monthlyRent, 650000);
      expect(evaluateListing(b, f.wb.context(f.projectId)).conflicts, {
        'monthly_rent',
      });

      f.wb.deleteClaim(rentClaims.last.id);
      expect(f.wb.bundle(id)!.lease.monthlyRent, 630000);
    });

    test('把关键字段清空会撤回它的全部说法', () {
      final f = Fixture();
      final id = f.ingest(sampleListing).listingId;
      f.wb.updateListing(id, {'monthly_rent': null});
      final b = f.wb.bundle(id)!;
      expect(b.lease.monthlyRent, isNull);
      expect(b.claims.where((c) => c.fieldKey == 'monthly_rent'), isEmpty);
    });

    test('不合法的取值和不存在的字段被拒绝，不留下半截修改', () {
      final f = Fixture();
      final id = f.ingest(sampleListing).listingId;
      expect(
        () => f.wb.updateListing(id, {'title': '改名', 'monthly_rent': '很贵'}),
        throwsFormatException,
      );
      expect(
        () => f.wb.updateListing(id, {'status': 'signed'}),
        throwsA(isA<StoreException>()),
      );
      final b = f.wb.bundle(id)!;
      expect(b.listing.title, '甲小区两居');
      expect(b.claims.where((c) => c.fieldKey == 'monthly_rent'), hasLength(1));
    });
  });

  group('风险项', () {
    test('随出租方式和出租方类型增减，填过内容的保留', () {
      final f = Fixture();
      final id = f.ingest(sampleListing).listingId;
      Set<String> keys() => {for (final r in f.wb.bundle(id)!.risks) r.itemKey};
      expect(keys(), isNot(contains('sublease_consent')));

      f.wb.updateListing(id, {
        'landlord_type': 'sublessor',
        'rental_type': 'shared_room',
      });
      expect(
        keys(),
        containsAll(['sublease_consent', 'roommates', 'bathroom_sharing']),
      );

      f.wb.setRisk(id, 'roommates', RiskState.problem, note: '住了五个人');
      f.wb.updateListing(id, {'rental_type': 'whole'});
      expect(keys(), contains('roommates'));
      expect(keys(), isNot(contains('bathroom_sharing')));
    });

    test('不适用和不存在的项不能设置', () {
      final f = Fixture();
      final id = f.ingest(sampleListing).listingId;
      expect(
        () => f.wb.setRisk(id, 'payment_loan', RiskState.ok),
        throwsA(isA<StoreException>()),
      );
      expect(
        () => f.wb.setRisk(id, 'no_such', RiskState.ok),
        throwsA(isA<StoreException>()),
      );
      f.wb.setRisk(id, 'noise', RiskState.ok, note: ' 很安静 ');
      final r = f.wb.bundle(id)!.risks.firstWhere((r) => r.itemKey == 'noise');
      expect(r.state, RiskState.ok);
      expect(r.note, '很安静');
    });
  });

  group('项目、居住者和条件', () {
    test('条件整体替换，写法不成立时整批不生效', () {
      final f = Fixture();
      final r = f.addResident('小明');
      f.wb.setCriteria(r.id, [
        {'kind': 'hard', 'field_key': 'bedrooms', 'op': 'gte', 'value': 2},
        {
          'kind': 'soft',
          'field_key': 'elevator',
          'op': 'eq',
          'value': true,
          'weight': 4,
        },
      ]);
      expect(f.wb.context(f.projectId).criteria, hasLength(2));
      expect(
        () => f.wb.setCriteria(r.id, [
          {'kind': 'hard', 'field_key': 'elevator', 'op': 'lte', 'value': 3},
        ]),
        throwsA(isA<StoreException>()),
      );
      expect(f.wb.context(f.projectId).criteria, hasLength(2));
      f.wb.setCriteria(r.id, [
        {'kind': 'hard', 'field_key': 'area_sqm', 'op': 'gte', 'value': 60},
      ]);
      final ctx = f.wb.context(f.projectId);
      expect(ctx.criteria.single.fieldKey, 'area_sqm');
      expect(ctx.criteriaOf(r.id), hasLength(1));
    });

    test('通勤时长：填写、修改、清除，并校验居住者和目的地', () {
      final f = Fixture();
      final r = f.addResident('小明');
      final id = f.ingest(sampleListing).listingId;
      f.wb.setCommute(id, r.id, 0, 40);
      f.wb.setCommute(id, r.id, 0, 35);
      final c = f.wb.bundle(id)!.commutes.single;
      expect(c.minutes, 35);
      expect(c.mode, CommuteMode.transit);
      expect(c.origin, CommuteOrigin.manual);
      expect(
        () => f.wb.setCommute(id, r.id, 1, 30),
        throwsA(isA<StoreException>()),
      );
      f.wb.setCommute(id, r.id, 0, null);
      expect(f.wb.bundle(id)!.commutes, isEmpty);
    });

    test('删除居住者时连同条件和通勤结果', () {
      final f = Fixture();
      final r = f.addResident('小明');
      final id = f.ingest(sampleListing).listingId;
      f.wb.setCommute(id, r.id, 0, 40);
      f.wb.setCriteria(r.id, [
        {'kind': 'hard', 'field_key': 'bedrooms', 'op': 'gte', 'value': 2},
      ]);
      final batch = f.wb.deleteResident(r.id);
      expect(f.wb.context(f.projectId).residents, isEmpty);
      expect(f.wb.bundle(id)!.commutes, isEmpty);
      f.store.undo(batch, actor: Actor.user);
      expect(f.wb.context(f.projectId).criteria, hasLength(1));
      expect(f.wb.bundle(id)!.commutes, hasLength(1));
    });

    test('评估结果带上条件检查和费用', () {
      final f = Fixture();
      final r = f.addResident('小明');
      f.wb.setCriteria(r.id, [
        {
          'kind': 'hard',
          'field_key': 'monthly_total',
          'op': 'lte',
          'value': 600000,
        },
      ]);
      f.ingest(sampleListing);
      final e = f.wb.evaluations(f.projectId).single;
      expect(e.hardVerdict, Verdict.violated);
      expect(e.cost.moveInCost.total, 650000 + 650000 * 3);
    });
  });

  group('状态、备注、联系人、看房', () {
    test('淘汰必须带原因，改回其他状态时清掉原因', () {
      final f = Fixture();
      final id = f.ingest(sampleListing).listingId;
      expect(
        () => f.wb.setStatus(id, ListingStatus.rejected, rejectReason: ' '),
        throwsA(isA<StoreException>()),
      );
      f.wb.setStatus(id, ListingStatus.rejected, rejectReason: '太吵');
      expect(f.wb.bundle(id)!.listing.rejectReason, '太吵');
      f.wb.setStatus(id, ListingStatus.interested);
      expect(f.wb.bundle(id)!.listing.rejectReason, isNull);
    });

    test('备注追加在末尾', () {
      final f = Fixture();
      final id = f.ingest(sampleListing).listingId;
      f.wb.addNote(id, '第一条');
      f.wb.addNote(id, '第二条');
      expect(f.wb.bundle(id)!.listing.notes, '第一条\n第二条');
    });

    test('联系人可以关联到多套房源，解除关联不删联系人', () {
      final f = Fixture();
      final a = f.ingest(sampleListing).listingId;
      final b = f.ingest({'title': '另一套'}).listingId;
      final (c, _) = f.wb.upsertContact(a, {'name': '王中介'});
      f.wb.upsertContact(b, {'phone': '13800000000'}, contactId: c.id);
      expect(f.wb.bundle(a)!.contacts.single.phone, '13800000000');
      expect(f.wb.bundle(b)!.contacts.single.id, c.id);
      f.wb.unlinkContact(a, c.id);
      expect(f.wb.bundle(a)!.contacts, isEmpty);
      expect(f.wb.bundle(b)!.contacts, hasLength(1));
    });

    test('看房记录可以添加、修改和删除', () {
      final f = Fixture();
      final id = f.ingest(sampleListing).listingId;
      final (v, _) = f.wb.addViewing(id, {
        'scheduled_at': '2026-12-25T06:00:00Z',
        'mode': 'video',
      });
      f.wb.updateViewing(v.id, {
        'visited_at': '2026-12-25T06:30:00Z',
        'notes': '不错',
      });
      final got = f.wb.bundle(id)!.viewings.single;
      expect(got.mode, ViewingMode.video);
      expect(got.notes, '不错');
      f.wb.deleteViewing(v.id);
      expect(f.wb.bundle(id)!.viewings, isEmpty);
    });
  });

  group('是否在租', () {
    test('标记时记下确认时间，改回还没确认时清掉，可以撤销', () {
      final f = Fixture();
      final id = f.ingest(sampleListing).listingId;
      expect(f.wb.bundle(id)!.listing.availability, Availability.unknown);

      final batch = f.wb.setAvailability(
        id,
        Availability.gone,
        actor: Actor.ai('c'),
      );
      var l = f.wb.bundle(id)!.listing;
      expect(l.availability, Availability.gone);
      expect(l.availabilityCheckedAt, isNotNull);
      expect(f.store.batch(batch)!.actor, Actor.ai('c'));

      f.wb.setAvailability(id, Availability.unknown);
      l = f.wb.bundle(id)!.listing;
      expect(l.availability, Availability.unknown);
      expect(l.availabilityCheckedAt, isNull);

      f.wb.setAvailability(id, Availability.available);
      final undo = f.wb.setAvailability(id, Availability.gone);
      f.store.undo(undo, actor: Actor.user);
      expect(f.wb.bundle(id)!.listing.availability, Availability.available);
    });
  });

  group('图片', () {
    const withImages = <String, Object?>{
      ...sampleListing,
      'images': [
        'https://example.com/img/1.jpg',
        'https://example.com/img/2.jpg',
        'ftp://example.com/3.jpg',
        'https://example.com/img/1.jpg',
      ],
    };

    test('草稿里的图片网址登记在来源记录名下，等待保存到本地', () {
      final f = Fixture();
      final draft = normalizeDraft(withImages);
      expect(draft.images, hasLength(2));
      expect(draft.warnings.single, contains('1 个图片网址'));

      final id = f.ingest(withImages).listingId;
      final b = f.wb.bundle(id)!;
      expect(b.sources, hasLength(1), reason: '有图片时一定留下来源记录');
      expect(b.images, hasLength(2));
      expect(b.images.every((a) => !a.isSaved && a.isImage), isTrue);
      expect(b.images.first.ownerId, b.sources.single.id);
      expect(b.cover, isNull, reason: '没有保存到本地的图不能当封面');
      expect(exportListing(b)['images'], draft.images);

      // 同一套再次入库，已有的网址不重复登记。
      final again = f.wb.ingest(
        f.projectId,
        normalizeDraft({
          ...withImages,
          'images': [
            'https://example.com/img/2.jpg',
            'https://example.com/9.png',
          ],
        }),
        origin: SourceOrigin.fileImport,
        mergeInto: id,
      );
      expect(again.merged, isTrue);
      expect(f.wb.bundle(id)!.images, hasLength(3));
    });

    test('保存文件、设封面、改说明和房间、关联看房记录', () {
      final f = Fixture();
      final id = f.ingest(withImages).listingId;
      final platform = f.wb.bundle(id)!.images;
      f.wb.saveImageFiles({
        platform[1].id: {
          'path': 'attachments/ab/abc.jpg',
          'content_hash': 'abc',
          'media_type': 'image/jpeg',
        },
        'no-such-id': {'path': 'x', 'content_hash': 'x', 'media_type': null},
      });
      expect(f.wb.saveImageFiles({'no-such-id': {}}), isNull);
      var b = f.wb.bundle(id)!;
      expect(b.cover!.id, platform[1].id, reason: '没设封面时取第一张已保存的');

      final own = f.wb.addAttachment({
        'owner_entity': EntityType.listing.code,
        'owner_id': id,
        'path': 'attachments/cd/cde.png',
        'content_hash': 'cde',
        'media_type': 'image/png',
        'original_name': '自己拍的.png',
      }).$1;
      b = f.wb.bundle(id)!;
      expect(b.images.map((a) => a.id).last, own.id, reason: '自己加的排在平台图后面');
      expect(
        f.store.batches(listingId: id, limit: 1).single.entries,
        isNotEmpty,
      );

      f.wb.setCover(own.id);
      f.wb.setCover(platform[1].id);
      b = f.wb.bundle(id)!;
      expect(
        [
          for (final a in b.images)
            if (a.isCover) a.id,
        ],
        [platform[1].id],
      );
      f.wb.setCover(platform[1].id, cover: false);
      expect(f.wb.bundle(id)!.images.any((a) => a.isCover), isFalse);

      f.wb.updateImage(own.id, {'caption': ' 朝南的主卧 ', 'room': 'bedroom'});
      var mine = f.wb.bundle(id)!.images.last;
      expect(mine.caption, '朝南的主卧');
      expect(mine.room, ImageRoom.bedroom);
      expect(
        () => f.wb.updateImage(own.id, {'room': 'garage'}),
        throwsA(isA<StoreException>()),
      );
      expect(
        () => f.wb.updateImage(own.id, {'path': 'x'}),
        throwsA(isA<StoreException>()),
      );

      final viewing = f.wb.addViewing(id, {'notes': '看过了'}).$1;
      f.wb.setImageViewing(own.id, viewing.id);
      mine = f.wb.bundle(id)!.images.last;
      expect(mine.ownerEntity, EntityType.viewing.code);
      expect(mine.ownerId, viewing.id);
      f.wb.setImageViewing(own.id, null);
      mine = f.wb.bundle(id)!.images.last;
      expect((mine.ownerEntity, mine.ownerId), (EntityType.listing.code, id));
      expect(
        () => f.wb.setImageViewing(platform.first.id, viewing.id),
        throwsA(isA<StoreException>()),
      );
      expect(
        () => f.wb.setImageViewing(own.id, 'no-such-viewing'),
        throwsA(isA<StoreException>()),
      );

      f.wb.deleteAttachment(own.id);
      expect(f.wb.bundle(id)!.images, hasLength(2));
    });

    test('合并时双方的图片都保留，封面只留一张', () {
      final f = Fixture();
      Attachment add(String listingId, String hash) => f.wb.addAttachment({
        'owner_entity': EntityType.listing.code,
        'owner_id': listingId,
        'path': 'attachments/$hash.jpg',
        'content_hash': hash,
        'media_type': 'image/jpeg',
      }).$1;

      final keep = f.ingest(withImages).listingId;
      final drop = f.wb
          .ingest(
            f.projectId,
            normalizeDraft({
              ...sampleListing,
              'title': '另一条发布',
              'images': ['https://example.com/other.jpg'],
            }),
            origin: SourceOrigin.fileImport,
            allowAutoMerge: false,
          )
          .listingId;
      final mine = add(keep, 'k1');
      final theirs = add(drop, 'd1');
      f.wb.setCover(mine.id);
      f.wb.setCover(theirs.id);

      final batch = f.wb.mergeListings(keep, drop);
      final b = f.wb.bundle(keep)!;
      expect(b.images, hasLength(5));
      expect(b.cover!.id, mine.id);
      expect(b.images.where((a) => a.isCover), hasLength(1));

      f.store.undo(batch, actor: Actor.user);
      expect(f.wb.bundle(keep)!.images, hasLength(3));
      expect(f.wb.bundle(drop)!.cover!.id, theirs.id);
    });
  });

  group('合并', () {
    test('保留双方的记录，风险取更严重的，并可以整体撤销', () {
      final f = Fixture();
      final r = f.addResident('小明');
      final a = f.ingest({
        ...sampleListing,
        'tags': ['近地铁'],
        'source': {'platform': '甲平台', 'raw_text': 'A'},
      }).listingId;
      final b = f.ingest({
        'title': '另一条',
        'community': {'name': '甲小区', 'district_name': '浦东新区'},
        'elevator': true,
        'tags': ['安静'],
        'notes': 'B 的备注',
        'lease': {'monthly_rent': 630000, 'agent_fee': 300000},
        'source': {'platform': '乙平台', 'raw_text': 'B'},
      }).listingId;
      f.wb.setRisk(a, 'noise', RiskState.ok, note: '中介说安静');
      f.wb.setRisk(b, 'noise', RiskState.problem, note: '临街');
      f.wb.setRisk(b, 'damp', RiskState.ok);
      f.wb.addViewing(b, {'notes': '看过 B'});
      final (contact, _) = f.wb.upsertContact(a, {'name': '王中介'});
      f.wb.upsertContact(b, {}, contactId: contact.id);
      f.wb.setCommute(b, r.id, 0, 40);

      final batch = f.wb.mergeListings(a, b);
      expect(f.wb.bundle(b), isNull);
      final m = f.wb.bundle(a)!;
      expect(m.sources.map((s) => s.platform).toSet(), {'甲平台', '乙平台'});
      expect(m.viewings, hasLength(1));
      expect(m.contacts, hasLength(1));
      expect(m.commutes.single.minutes, 40);
      expect(m.listing.title, '甲小区两居');
      expect(m.listing.elevator, isTrue);
      expect(m.listing.tags, ['近地铁', '安静']);
      expect(m.listing.notes, 'B 的备注');
      expect(m.lease.monthlyRent, 630000, reason: '最新的说法');
      expect(m.lease.agentFee, 300000);
      expect(m.lease.depositAmount, 650000);
      expect(conflictingFields(m.claims), {'monthly_rent'});
      final noise = m.risks.firstWhere((x) => x.itemKey == 'noise');
      expect(noise.state, RiskState.problem);
      expect(noise.note, '中介说安静\n临街');
      expect(
        m.risks.firstWhere((x) => x.itemKey == 'damp').state,
        RiskState.ok,
      );
      expect(m.risks.map((x) => x.itemKey).toSet(), hasLength(m.risks.length));

      final undo = f.store.undo(batch, actor: Actor.user);
      expect(undo.skipped, 0);
      final a2 = f.wb.bundle(a)!;
      final b2 = f.wb.bundle(b)!;
      expect(a2.sources.single.platform, '甲平台');
      expect(a2.lease.monthlyRent, 650000);
      expect(a2.listing.elevator, isNull);
      expect(
        a2.risks.firstWhere((x) => x.itemKey == 'noise').state,
        RiskState.ok,
      );
      expect(b2.sources.single.platform, '乙平台');
      expect(b2.viewings, hasLength(1));
      expect(b2.contacts, hasLength(1));
      expect(b2.risks.firstWhere((x) => x.itemKey == 'noise').note, '临街');
      expect(b2.lease.monthlyRent, 630000);
    });

    test('不能并入自己，也不能跨项目合并', () {
      final f = Fixture();
      final a = f.ingest(sampleListing).listingId;
      expect(() => f.wb.mergeListings(a, a), throwsA(isA<StoreException>()));
      final other = f.wb.createProject({'name': '另一个项目'}).$1.id;
      final b = f.wb
          .ingest(
            other,
            normalizeDraft({'title': 'x'}),
            origin: SourceOrigin.manual,
          )
          .listingId;
      expect(() => f.wb.mergeListings(a, b), throwsA(isA<StoreException>()));
    });
  });
}
