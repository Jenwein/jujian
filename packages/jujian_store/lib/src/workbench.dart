/// 工作台的全部业务操作。界面和 MCP 都通过这里读写数据。
library;

import 'package:jujian_core/jujian_core.dart';

import 'store.dart';

/// 一套草稿入库前的判断结果。
class IngestPlan {
  const IngestPlan({this.communityMatch, this.duplicates = const []});

  /// 草稿里的小区对应到的已有小区；没有对应或草稿没写小区时为空。
  final CommunityMatch? communityMatch;

  /// 项目里可能与草稿是同一套的房源，证据强的在前。
  final List<DuplicateFinding> duplicates;

  DuplicateFinding? get certain {
    for (final d in duplicates) {
      if (d.tier == DuplicateTier.certain) return d;
    }
    return null;
  }
}

/// 一套草稿入库的结果。
class IngestResult {
  const IngestResult({
    required this.listingId,
    required this.merged,
    required this.batchId,
    this.reason,
  });

  final String listingId;

  /// 是否并入了已有房源。
  final bool merged;
  final String batchId;

  /// 并入已有房源时的判断依据。
  final String? reason;
}

/// 修改关键字段时附带的出处信息。
class ClaimInfo {
  const ClaimInfo({
    this.origin = ClaimOrigin.user,
    this.statedBy,
    this.statedAt,
    this.verified = false,
    this.sourceRecordId,
    this.viewingId,
  });

  final ClaimOrigin origin;

  /// 说这话的联系人的标识。
  final String? statedBy;
  final DateTime? statedAt;
  final bool verified;
  final String? sourceRecordId;
  final String? viewingId;
}

const _extraListingKeys = {'lng', 'lat'};

class Workbench {
  Workbench(this.store);

  final Store store;

  // ---------------------------------------------------------------- 项目

  List<Project> projects() =>
      store.query<Project>(EntityType.project, orderBy: 'id DESC');

  Project? project(String id) => store.get<Project>(EntityType.project, id);

  Project _needProject(String id) =>
      project(id) ??
      (throw StoreException(tr('找不到找房项目：$id', 'Could not find project $id')));

  (Project, String) createProject(
    Map<String, Object?> fields, {
    String actor = Actor.user,
  }) =>
      store.write(actor, (b) => b.create<Project>(EntityType.project, fields));

  (Project, String) updateProject(
    String id,
    Map<String, Object?> patch, {
    String actor = Actor.user,
  }) {
    _needProject(id);
    return store.write(
      actor,
      (b) => b.update<Project>(EntityType.project, id, patch),
    );
  }

  String deleteProject(String id, {String actor = Actor.user}) {
    _needProject(id);
    return store.write(actor, (b) => b.delete(EntityType.project, id)).$2;
  }

  /// 项目连同居住者和条件。
  ProjectContext context(String projectId) {
    final residents = store.query<Resident>(
      EntityType.resident,
      where: {'project_id': projectId},
    );
    return ProjectContext(
      project: _needProject(projectId),
      residents: residents,
      criteria: store.query<Criterion>(
        EntityType.criterion,
        where: {
          'resident_id': [for (final r in residents) r.id],
        },
      ),
    );
  }

  Resident _needResident(String id) =>
      store.get<Resident>(EntityType.resident, id) ??
      (throw StoreException(tr('找不到居住者：$id', 'Could not find resident $id')));

  /// 新建或修改居住者。[fields] 可含 `name` 和 `destinations`。
  /// 目的地的地址、坐标或出行方式改了，地图算出的通勤结果随之作废。
  (Resident, String) upsertResident(
    String projectId,
    Map<String, Object?> fields, {
    String? residentId,
    String actor = Actor.user,
  }) {
    _needProject(projectId);
    if (residentId != null &&
        _needResident(residentId).projectId != projectId) {
      throw StoreException(
        tr('这位居住者不属于这个项目', 'This resident does not belong to this project'),
      );
    }
    return store.write(actor, (b) {
      if (residentId == null) {
        return b.create<Resident>(EntityType.resident, {
          ...fields,
          'project_id': projectId,
        });
      }
      final before = _needResident(residentId).destinations;
      final after = b.update<Resident>(EntityType.resident, residentId, fields);
      for (var i = 0; i < before.length; i++) {
        final old = before[i];
        final now = i < after.destinations.length
            ? after.destinations[i]
            : null;
        if (now == null ||
            now.address != old.address ||
            now.lng != old.lng ||
            now.lat != old.lat ||
            now.mode != old.mode) {
          _dropMapCommutes(b, residentId: residentId, destinationIndex: i);
        }
      }
      return after;
    });
  }

  /// 删除地图算出的通勤结果；手动填写的保留。
  void _dropMapCommutes(
    WriteBatch b, {
    String? listingId,
    String? residentId,
    int? destinationIndex,
  }) {
    for (final c in store.query<CommuteResult>(
      EntityType.commuteResult,
      where: {
        'listing_id': ?listingId,
        'resident_id': ?residentId,
        'destination_index': ?destinationIndex,
        'origin': CommuteOrigin.map.code,
      },
    )) {
      b.delete(EntityType.commuteResult, c.id);
    }
  }

  /// 房源的位置变了之后的处理：地址改了而没有同时给出新坐标的，坐标清空；
  /// 坐标变了的，地图算出的通勤结果作废。
  void _afterLocationChange(WriteBatch b, Listing before, Listing after) {
    var now = after;
    final addressChanged =
        before.addressText != after.addressText ||
        ((after.addressText ?? '').isEmpty &&
            before.communityId != after.communityId);
    if (addressChanged &&
        before.lng == after.lng &&
        before.lat == after.lat &&
        after.lng != null) {
      now = b.update<Listing>(EntityType.listing, after.id, {
        'lng': null,
        'lat': null,
      });
    }
    if (before.lng != now.lng || before.lat != now.lat) {
      _dropMapCommutes(b, listingId: after.id);
    }
  }

  /// 删除居住者，连同他的条件和通勤结果。
  String deleteResident(String id, {String actor = Actor.user}) {
    _needResident(id);
    return store.write(actor, (b) {
      for (final c in store.query<Criterion>(
        EntityType.criterion,
        where: {'resident_id': id},
      )) {
        b.delete(EntityType.criterion, c.id);
      }
      for (final c in store.query<CommuteResult>(
        EntityType.commuteResult,
        where: {'resident_id': id},
      )) {
        b.delete(EntityType.commuteResult, c.id);
      }
      b.delete(EntityType.resident, id);
    }).$2;
  }

  /// 把一位居住者的条件整体换成 [criteria]。每项含 `kind`、`field_key`、
  /// `op`、`value`，偏好另有 `weight`。
  (List<Criterion>, String) setCriteria(
    String residentId,
    List<Map<String, Object?>> criteria, {
    String actor = Actor.user,
  }) {
    _needResident(residentId);
    return store.write(actor, (b) {
      for (final c in store.query<Criterion>(
        EntityType.criterion,
        where: {'resident_id': residentId},
      )) {
        b.delete(EntityType.criterion, c.id);
      }
      return [
        for (final c in criteria)
          () {
            final created = b.create<Criterion>(EntityType.criterion, {
              ...c,
              'resident_id': residentId,
            });
            final problem = validateCriterion(created);
            if (problem != null) throw StoreException(problem);
            return created;
          }(),
      ];
    });
  }

  // ---------------------------------------------------------------- 小区

  List<Community> communities() => store.query<Community>(EntityType.community);

  (Community, String) createCommunity(
    Map<String, Object?> fields, {
    String actor = Actor.user,
  }) => store.write(
    actor,
    (b) => b.create<Community>(EntityType.community, fields),
  );

  (Community, String) updateCommunity(
    String id,
    Map<String, Object?> patch, {
    String actor = Actor.user,
  }) => store.write(
    actor,
    (b) => b.update<Community>(EntityType.community, id, patch),
  );

  // ---------------------------------------------------------------- 读取房源

  Listing _needListing(String id) =>
      store.get<Listing>(EntityType.listing, id) ??
      (throw StoreException(tr('找不到房源：$id', 'Could not find listing $id')));

  Lease _leaseOf(String listingId) => store
      .query<Lease>(EntityType.lease, where: {'listing_id': listingId})
      .first;

  ListingBundle? bundle(String listingId) {
    final l = store.get<Listing>(EntityType.listing, listingId);
    return l == null ? null : _bundles([l]).first;
  }

  /// 项目里的全部房源，新建的在前。
  List<ListingBundle> bundles(String projectId) => _bundles(
    store.query<Listing>(
      EntityType.listing,
      where: {'project_id': projectId},
      orderBy: 'id DESC',
    ),
  );

  List<ListingBundle> _bundles(List<Listing> listings) {
    if (listings.isEmpty) return const [];
    final ids = [for (final l in listings) l.id];
    Map<String, List<T>> group<T extends Entity>(EntityType t) {
      final map = <String, List<T>>{};
      for (final e in store.query<T>(t, where: {'listing_id': ids})) {
        map.putIfAbsent(e.toJson()['listing_id'] as String, () => []).add(e);
      }
      return map;
    }

    final leases = group<Lease>(EntityType.lease);
    final claims = group<FieldClaim>(EntityType.fieldClaim);
    final sources = group<SourceRecord>(EntityType.sourceRecord);
    final risks = group<RiskCheck>(EntityType.riskCheck);
    final viewings = group<Viewing>(EntityType.viewing);
    final commutes = group<CommuteResult>(EntityType.commuteResult);
    final links = group<ListingContact>(EntityType.listingContact);
    final communities = {
      for (final c in store.query<Community>(
        EntityType.community,
        where: {
          'id': {
            for (final l in listings)
              if (l.communityId != null) l.communityId,
          }.toList(),
        },
      ))
        c.id: c,
    };
    final contacts = {
      for (final c in store.query<Contact>(
        EntityType.contact,
        where: {
          'id': {
            for (final list in links.values)
              for (final l in list) l.contactId,
          }.toList(),
        },
      ))
        c.id: c,
    };
    final owners = [
      ...ids,
      for (final list in sources.values)
        for (final s in list) s.id,
      for (final list in viewings.values)
        for (final v in list) v.id,
    ];
    final attachments = <String, List<Attachment>>{};
    for (final a in store.query<Attachment>(
      EntityType.attachment,
      where: {'owner_id': owners},
    )) {
      attachments.putIfAbsent(a.ownerId, () => []).add(a);
    }
    return [
      for (final l in listings)
        ListingBundle(
          listing: l,
          lease: leases[l.id]!.first,
          community: communities[l.communityId],
          claims: claims[l.id] ?? const [],
          sources: sources[l.id] ?? const [],
          risks: risks[l.id] ?? const [],
          viewings: viewings[l.id] ?? const [],
          commutes: commutes[l.id] ?? const [],
          contacts: [
            for (final link in links[l.id] ?? const <ListingContact>[])
              if (contacts[link.contactId] != null) contacts[link.contactId]!,
          ],
          attachments: [
            for (final s in sources[l.id] ?? const <SourceRecord>[])
              ...?attachments[s.id],
            for (final v in viewings[l.id] ?? const <Viewing>[])
              ...?attachments[v.id],
            ...?attachments[l.id],
          ],
        ),
    ];
  }

  /// 项目里全部房源的评估结果，新建的在前。
  List<ListingEval> evaluations(String projectId) {
    final ctx = context(projectId);
    return [for (final b in bundles(projectId)) evaluateListing(b, ctx)];
  }

  ListingEval? evaluation(String listingId) {
    final b = bundle(listingId);
    return b == null ? null : evaluateListing(b, context(b.listing.projectId));
  }

  /// 项目里每套房源可能与哪些房源是同一套。只含有提示的房源。
  Map<String, List<DuplicateFinding>> duplicateHints(String projectId) {
    final subjects = [
      for (final b in bundles(projectId)) DedupeSubject.fromBundle(b),
    ];
    final distinct = store.query<DistinctPair>(EntityType.distinctPair);
    final out = <String, List<DuplicateFinding>>{};
    for (final s in subjects) {
      final found = findDuplicates(s, subjects, distinct: distinct);
      if (found.isNotEmpty) out[s.listingId!] = found;
    }
    return out;
  }

  // ---------------------------------------------------------------- 入库

  CommunityQuery? _communityQuery(ListingDraft draft, Project project) {
    final c = draft.community;
    if (c == null) return null;
    return CommunityQuery(
      name: c['name'] as String,
      cityCode: (c['city_code'] as String?) ?? project.cityCode,
      districtName: c['district_name'] as String?,
      lng: c['lng'] as double?,
      lat: c['lat'] as double?,
    );
  }

  DedupeSubject _draftSubject(
    ListingDraft draft,
    String? communityId,
    Map<String, Object?>? publisher,
  ) {
    final l = draft.listing;
    final s = draft.source;
    return DedupeSubject(
      rentalType: decodeCoded(RentalType.values, l['rental_type']),
      communityId: communityId,
      building: l['building'] as String?,
      unit: l['unit'] as String?,
      roomNo: l['room_no'] as String?,
      roomKind: decodeCoded(RoomKind.values, l['room_kind']),
      roomAreaSqm: l['room_area_sqm'] as double?,
      areaSqm: l['area_sqm'] as double?,
      floor: l['floor'] as int?,
      monthlyRent: draft.lease['monthly_rent'] as int?,
      platformIds: [
        if (s?['platform'] != null && s?['platform_item_id'] != null)
          (s!['platform'] as String, s['platform_item_id'] as String),
      ],
      bedrooms: l['bedrooms'] as int?,
      livingRooms: l['living_rooms'] as int?,
      bathrooms: l['bathrooms'] as int?,
      publisherKeys: publisherKeysOf(
        phone: publisher?['phone'] as String?,
        platform: s?['platform'] as String?,
        platformAccount: publisher?['platform_account'] as String?,
      ),
      texts: [if (s?['raw_text'] is String) s!['raw_text'] as String],
    );
  }

  /// 项目里来自数据源的房源：数据源标识加平台编号（或链接）对应到房源。
  /// 搜索页据此标出“已收藏”，键的写法见 [sourceKey]。
  Map<String, String> savedFromSources(String projectId) {
    final out = <String, String>{};
    for (final b in bundles(projectId)) {
      for (final s in b.sources) {
        final id = s.dataSourceId;
        if (id == null) continue;
        if (s.platformItemId != null) {
          out[sourceKey(id, itemId: s.platformItemId)] = b.listing.id;
        }
        if (s.url != null) out[sourceKey(id, url: s.url)] = b.listing.id;
      }
    }
    return out;
  }

  /// [savedFromSources] 里的键。
  static String sourceKey(String dataSourceId, {String? itemId, String? url}) =>
      itemId != null ? '$dataSourceId#$itemId' : '$dataSourceId@$url';

  /// 入库前的判断：草稿里的小区对应哪个已有小区、可能与哪些房源是同一套。
  ///
  /// 需要确认的小区对应，在 [acceptCommunityMatch] 为假时不算数：
  /// 判断是否同一套时把草稿当作在另一个小区。
  IngestPlan plan(
    String projectId,
    ListingDraft draft, {
    bool acceptCommunityMatch = true,
    Map<String, Object?>? publisher,
  }) {
    final query = _communityQuery(draft, _needProject(projectId));
    final match = query == null ? null : matchCommunity(query, communities());
    final accepted =
        match != null && (!match.kind.needsConfirm || acceptCommunityMatch);
    return IngestPlan(
      communityMatch: match,
      duplicates: findDuplicates(
        _draftSubject(draft, accepted ? match.community.id : null, publisher),
        [for (final b in bundles(projectId)) DedupeSubject.fromBundle(b)],
      ),
    );
  }

  ClaimOrigin _claimOrigin(SourceOrigin origin) => switch (origin) {
    SourceOrigin.manual => ClaimOrigin.user,
    SourceOrigin.ai => ClaimOrigin.ai,
    SourceOrigin.dataSource ||
    SourceOrigin.fileImport => ClaimOrigin.sourceRecord,
  };

  /// 把一套草稿入库。
  ///
  /// - 小区：名称和区县相同或与别名相同时直接对应；需要确认的对应只在
  ///   [acceptCommunityMatch] 为真时采用，并把新叫法记入别名；否则新建小区。
  /// - 与已有房源“确定”是同一套时并入该房源；[mergeInto] 指定要并入的房源。
  ///   [allowAutoMerge] 为假时总是新建。
  /// - [publisher] 是发布者的联系人字段，记为联系人并关联到房源和来源记录。
  IngestResult ingest(
    String projectId,
    ListingDraft draft, {
    required SourceOrigin origin,
    String actor = Actor.user,
    bool acceptCommunityMatch = false,
    String? mergeInto,
    bool allowAutoMerge = true,
    String? dataSourceId,
    Map<String, Object?>? publisher,
  }) {
    final project = _needProject(projectId);
    final (result, batchId) = store.write(actor, (b) {
      // 认小区
      String? communityId;
      final query = _communityQuery(draft, project);
      if (query != null) {
        final match = matchCommunity(query, communities());
        if (match != null &&
            (!match.kind.needsConfirm || acceptCommunityMatch)) {
          communityId = match.community.id;
          final c = match.community;
          if (match.kind.needsConfirm &&
              c.name != query.name &&
              !c.aliases.contains(query.name)) {
            b.update<Community>(EntityType.community, c.id, {
              'aliases': [...c.aliases, query.name],
            });
          }
        } else {
          communityId = b.create<Community>(EntityType.community, {
            ...draft.community!,
            'city_code': query.cityCode,
          }).id;
        }
      }

      // 判断是否同一套
      String? target = mergeInto;
      String? reason;
      if (target == null && allowAutoMerge) {
        final certain = IngestPlan(
          duplicates: findDuplicates(
            _draftSubject(draft, communityId, publisher),
            [for (final e in bundles(projectId)) DedupeSubject.fromBundle(e)],
          ),
        ).certain;
        target = certain?.listingId;
        reason = certain?.reasonText;
      }
      if (target != null && _needListing(target).projectId != projectId) {
        throw StoreException(
          tr(
            '要并入的房源不属于这个项目',
            'The listing to merge into does not belong to this project',
          ),
        );
      }

      final keyPatch = <String, Object?>{
        for (final e in draft.listing.entries)
          if (keyFieldKeys.contains(e.key)) e.key: e.value,
        ...draft.lease,
      };
      final plain = <String, Object?>{
        for (final e in draft.listing.entries)
          if (!keyFieldKeys.contains(e.key)) e.key: e.value,
      };

      final String listingId;
      if (target == null) {
        listingId = b.create<Listing>(EntityType.listing, {
          ...plain,
          'project_id': projectId,
          'community_id': communityId,
        }).id;
        b.create<Lease>(EntityType.lease, {'listing_id': listingId});
      } else {
        listingId = target;
        final current = _needListing(target).toJson();
        final fill = <String, Object?>{
          for (final e in plain.entries)
            if (e.key != 'title' && current[e.key] == null) e.key: e.value,
          if (current['community_id'] == null && communityId != null)
            'community_id': communityId,
        };
        if (fill.isNotEmpty) {
          b.update<Listing>(EntityType.listing, target, fill);
        }
      }

      // 来源记录
      final s = draft.source;
      String? sourceId;
      if (s != null ||
          origin != SourceOrigin.manual ||
          draft.images.isNotEmpty) {
        final normalized = draft.toExchange()..remove('source');
        // 发布者记为联系人并关联到房源；这套房源已有同名联系人时沿用它。
        String? publisherId;
        if (publisher != null) {
          final linked = {
            for (final l in store.query<ListingContact>(
              EntityType.listingContact,
              where: {'listing_id': listingId},
            ))
              l.contactId,
          };
          publisherId = store
              .query<Contact>(
                EntityType.contact,
                where: {'name': publisher['name']},
              )
              .where((c) => linked.contains(c.id))
              .firstOrNull
              ?.id;
          if (publisherId == null) {
            publisherId = b.create<Contact>(EntityType.contact, publisher).id;
            b.create<ListingContact>(EntityType.listingContact, {
              'listing_id': listingId,
              'contact_id': publisherId,
            });
          }
        }
        sourceId = b.create<SourceRecord>(EntityType.sourceRecord, {
          ...?s,
          'listing_id': listingId,
          'origin': origin.code,
          'data_source_id': dataSourceId,
          'publisher_contact_id': publisherId,
          'captured_at': s?['captured_at'] ?? timeToJson(b.at),
          'normalized': normalized,
        }).id;
        // 图片先按网址登记，文件由应用随后下载保存。
        final known = {
          for (final a
              in bundle(listingId)?.attachments ?? const <Attachment>[])
            if (a.sourceUrl != null) a.sourceUrl,
        };
        for (final url in draft.images) {
          if (known.contains(url)) continue;
          b.create<Attachment>(EntityType.attachment, {
            'owner_entity': EntityType.sourceRecord.code,
            'owner_id': sourceId,
            'source_url': url,
          });
        }
      }

      _applyKeyFields(
        b,
        listingId,
        keyPatch,
        ClaimInfo(
          origin: _claimOrigin(origin),
          sourceRecordId: sourceId,
          // 来源记录里的说法发生在收集的时候，不是入库的时候。
          statedAt: switch (s?['captured_at']) {
            final String t => DateTime.parse(t),
            _ => null,
          },
        ),
      );
      _syncRisks(b, listingId);
      return (listingId, target != null, reason);
    });
    return IngestResult(
      listingId: result.$1,
      merged: result.$2,
      batchId: batchId,
      reason: result.$3,
    );
  }

  // ---------------------------------------------------------------- 修改房源

  void _setField(WriteBatch b, String listingId, String key, Object? value) {
    if (leaseFieldKeys.contains(key)) {
      b.update<Lease>(EntityType.lease, _leaseOf(listingId).id, {key: value});
    } else {
      b.update<Listing>(EntityType.listing, listingId, {key: value});
    }
  }

  /// 按实体的规则检查一个字段的取值，不合法时抛出异常。
  void _validateField(String listingId, String key, Object? value) {
    if (leaseFieldKeys.contains(key)) {
      Lease.fromJson({..._leaseOf(listingId).toJson(), key: value});
    } else {
      Listing.fromJson({..._needListing(listingId).toJson(), key: value});
    }
  }

  /// 按字段出处的规则重新选出一个关键字段的当前值。
  void _recompute(WriteBatch b, String listingId, String fieldKey) {
    final claims = store.query<FieldClaim>(
      EntityType.fieldClaim,
      where: {'listing_id': listingId, 'field_key': fieldKey},
    );
    _setField(b, listingId, fieldKey, currentClaim(claims)?.value);
  }

  void _applyKeyFields(
    WriteBatch b,
    String listingId,
    Map<String, Object?> patch,
    ClaimInfo info,
  ) {
    for (final e in patch.entries) {
      if (e.value == null) {
        // 清空：撤回这个字段的全部说法。
        for (final c in store.query<FieldClaim>(
          EntityType.fieldClaim,
          where: {'listing_id': listingId, 'field_key': e.key},
        )) {
          b.delete(EntityType.fieldClaim, c.id);
        }
      } else {
        _validateField(listingId, e.key, e.value);
        b.create<FieldClaim>(EntityType.fieldClaim, {
          'listing_id': listingId,
          'field_key': e.key,
          'value': e.value,
          'origin': info.origin.code,
          'source_record_id': info.sourceRecordId,
          'viewing_id': info.viewingId,
          'stated_by': info.statedBy,
          'stated_at': timeToJson(info.statedAt ?? b.at),
          'verified': info.verified,
        });
      }
      _recompute(b, listingId, e.key);
    }
  }

  /// 让风险项与房源当前的出租方式和出租方类型保持一致：
  /// 适用而没有记录的补上，不再适用且没有填过内容的去掉。
  void _syncRisks(WriteBatch b, String listingId) {
    final listing = _needListing(listingId);
    final existing = {
      for (final r in store.query<RiskCheck>(
        EntityType.riskCheck,
        where: {'listing_id': listingId},
      ))
        r.itemKey: r,
    };
    final applicable = {for (final i in applicableRiskItems(listing)) i.key};
    for (final key in applicable) {
      if (!existing.containsKey(key)) {
        b.create<RiskCheck>(EntityType.riskCheck, {
          'listing_id': listingId,
          'item_key': key,
        });
      }
    }
    for (final r in existing.values) {
      if (!applicable.contains(r.itemKey) &&
          r.state == RiskState.unknown &&
          (r.note == null || r.note!.isEmpty)) {
        b.delete(EntityType.riskCheck, r.id);
      }
    }
  }

  /// 修改房源和租赁条款的字段。关键字段的每个新取值记为一条字段出处，
  /// 字段的当前值按出处规则选取；把关键字段设为空值会撤回它的全部说法。
  String updateListing(
    String listingId,
    Map<String, Object?> patch, {
    String actor = Actor.user,
    ClaimInfo claim = const ClaimInfo(),
  }) {
    final before = _needListing(listingId);
    final plain = <String, Object?>{};
    final key = <String, Object?>{};
    for (final e in patch.entries) {
      final spec = fieldSpec(e.key);
      if (spec == null && !_extraListingKeys.contains(e.key)) {
        throw StoreException(
          tr('房源没有可修改的字段 ${e.key}', 'Listings have no editable field ${e.key}'),
        );
      }
      (spec != null && spec.isKey ? key : plain)[e.key] = e.value;
    }
    return store.write(actor, (b) {
      if (plain.isNotEmpty) {
        final after = b.update<Listing>(EntityType.listing, listingId, plain);
        _afterLocationChange(b, before, after);
      }
      _applyKeyFields(b, listingId, key, claim);
      _syncRisks(b, listingId);
    }).$2;
  }

  FieldClaim _needClaim(String id) =>
      store.get<FieldClaim>(EntityType.fieldClaim, id) ??
      (throw StoreException(
        tr('找不到这条字段出处：$id', 'Could not find field source $id'),
      ));

  /// 设置一条说法是否经本人核实。只供应用界面调用。
  String setClaimVerified(String claimId, bool verified) {
    final c = _needClaim(claimId);
    return store.write(Actor.user, (b) {
      b.update<FieldClaim>(EntityType.fieldClaim, claimId, {
        'verified': verified,
      });
      _recompute(b, c.listingId, c.fieldKey);
    }).$2;
  }

  /// 删除一条说法。
  String deleteClaim(String claimId, {String actor = Actor.user}) {
    final c = _needClaim(claimId);
    return store.write(actor, (b) {
      b.delete(EntityType.fieldClaim, claimId);
      _recompute(b, c.listingId, c.fieldKey);
    }).$2;
  }

  /// 修改进度状态。改为淘汰时必须带原因；改为其他状态时清掉淘汰原因。
  String setStatus(
    String listingId,
    ListingStatus status, {
    String? rejectReason,
    String actor = Actor.user,
  }) {
    _needListing(listingId);
    final reason = cleanText(rejectReason, maxLength: 500);
    if (status == ListingStatus.rejected && reason == null) {
      throw StoreException(
        tr('淘汰时必须填写原因', 'A reason is required when rejecting a listing'),
      );
    }
    return store
        .write(
          actor,
          (b) => b.update<Listing>(EntityType.listing, listingId, {
            'status': status.code,
            'reject_reason': status == ListingStatus.rejected ? reason : null,
          }),
        )
        .$2;
  }

  /// 标记是否还在出租，并把确认时间记为现在。改回“还没确认”时清掉确认时间。
  String setAvailability(
    String listingId,
    Availability availability, {
    String actor = Actor.user,
  }) {
    _needListing(listingId);
    return store
        .write(
          actor,
          (b) => b.update<Listing>(EntityType.listing, listingId, {
            'availability': availability.code,
            'availability_checked_at': availability == Availability.unknown
                ? null
                : timeToJson(b.at),
          }),
        )
        .$2;
  }

  /// 在备注末尾追加一段。
  String addNote(String listingId, String text, {String actor = Actor.user}) {
    final l = _needListing(listingId);
    final t = cleanText(text, maxLength: 2000);
    if (t == null) throw StoreException(tr('备注内容是空的', 'The note is empty'));
    final notes = l.notes == null || l.notes!.isEmpty ? t : '${l.notes}\n$t';
    return store
        .write(
          actor,
          (b) => b.update<Listing>(EntityType.listing, listingId, {
            'notes': notes,
          }),
        )
        .$2;
  }

  String setCommunity(
    String listingId,
    String? communityId, {
    String actor = Actor.user,
  }) {
    final before = _needListing(listingId);
    if (communityId != null &&
        store.get<Community>(EntityType.community, communityId) == null) {
      throw StoreException(
        tr('找不到小区：$communityId', 'Could not find community $communityId'),
      );
    }
    return store.write(actor, (b) {
      final after = b.update<Listing>(EntityType.listing, listingId, {
        'community_id': communityId,
      });
      _afterLocationChange(b, before, after);
    }).$2;
  }

  String deleteListing(String listingId, {String actor = Actor.user}) {
    _needListing(listingId);
    return store.write(actor, (b) {
      b.delete(EntityType.lease, _leaseOf(listingId).id);
      b.delete(EntityType.listing, listingId);
    }).$2;
  }

  // ---------------------------------------------------------------- 风险、看房、联系人、通勤

  String setRisk(
    String listingId,
    String itemKey,
    RiskState state, {
    String? note,
    bool keepNote = false,
    String actor = Actor.user,
  }) {
    final listing = _needListing(listingId);
    final item = riskItem(itemKey);
    if (item == null) {
      throw StoreException(
        tr('风险清单里没有 $itemKey 这一项', 'The risk checklist has no item $itemKey'),
      );
    }
    if (!item.appliesTo(listing)) {
      throw StoreException(
        tr(
          '“${item.label}”不适用于这套房源',
          '“${item.label}” does not apply to this listing',
        ),
      );
    }
    return store.write(actor, (b) {
      final existing = store.query<RiskCheck>(
        EntityType.riskCheck,
        where: {'listing_id': listingId, 'item_key': itemKey},
      );
      final patch = {
        'state': state.code,
        if (!keepNote || note != null) 'note': cleanText(note, maxLength: 1000),
      };
      if (existing.isEmpty) {
        b.create<RiskCheck>(EntityType.riskCheck, {
          'listing_id': listingId,
          'item_key': itemKey,
          ...patch,
        });
      } else {
        b.update<RiskCheck>(EntityType.riskCheck, existing.first.id, patch);
      }
    }).$2;
  }

  (Viewing, String) addViewing(
    String listingId,
    Map<String, Object?> fields, {
    String actor = Actor.user,
  }) {
    _needListing(listingId);
    return store.write(
      actor,
      (b) => b.create<Viewing>(EntityType.viewing, {
        ...fields,
        'listing_id': listingId,
      }),
    );
  }

  String updateViewing(
    String viewingId,
    Map<String, Object?> patch, {
    String actor = Actor.user,
  }) => store
      .write(
        actor,
        (b) => b.update<Viewing>(EntityType.viewing, viewingId, patch),
      )
      .$2;

  String deleteViewing(String viewingId, {String actor = Actor.user}) =>
      store.write(actor, (b) => b.delete(EntityType.viewing, viewingId)).$2;

  /// 新建或修改联系人，并关联到房源。
  (Contact, String) upsertContact(
    String listingId,
    Map<String, Object?> fields, {
    String? contactId,
    String actor = Actor.user,
  }) {
    _needListing(listingId);
    return store.write(actor, (b) {
      final contact = contactId == null
          ? b.create<Contact>(EntityType.contact, fields)
          : b.update<Contact>(EntityType.contact, contactId, fields);
      final linked = store.query<ListingContact>(
        EntityType.listingContact,
        where: {'listing_id': listingId, 'contact_id': contact.id},
      );
      if (linked.isEmpty) {
        b.create<ListingContact>(EntityType.listingContact, {
          'listing_id': listingId,
          'contact_id': contact.id,
        });
      }
      return contact;
    });
  }

  /// 解除联系人与房源的关联，联系人本身保留。
  String unlinkContact(
    String listingId,
    String contactId, {
    String actor = Actor.user,
  }) => store.write(actor, (b) {
    for (final l in store.query<ListingContact>(
      EntityType.listingContact,
      where: {'listing_id': listingId, 'contact_id': contactId},
    )) {
      b.delete(EntityType.listingContact, l.id);
    }
  }).$2;

  /// 填写通勤时长；[minutes] 为空时清除。
  String setCommute(
    String listingId,
    String residentId,
    int destinationIndex,
    int? minutes, {
    int? distanceM,
    CommuteOrigin origin = CommuteOrigin.manual,
    String actor = Actor.user,
  }) {
    final listing = _needListing(listingId);
    final resident = _needResident(residentId);
    if (resident.projectId != listing.projectId) {
      throw StoreException(
        tr(
          '这位居住者不属于房源所在的项目',
          'This resident does not belong to the listing’s project',
        ),
      );
    }
    if (destinationIndex < 0 ||
        destinationIndex >= resident.destinations.length) {
      throw StoreException(
        tr(
          '这位居住者没有第 ${destinationIndex + 1} 个通勤目的地',
          'This resident has no commute destination number ${destinationIndex + 1}',
        ),
      );
    }
    if (minutes != null && minutes < 0) {
      throw StoreException(tr('通勤时长不能是负数', 'Commute time cannot be negative'));
    }
    return store.write(actor, (b) {
      final existing = store.query<CommuteResult>(
        EntityType.commuteResult,
        where: {
          'listing_id': listingId,
          'resident_id': residentId,
          'destination_index': destinationIndex,
        },
      );
      if (minutes == null) {
        for (final e in existing) {
          b.delete(EntityType.commuteResult, e.id);
        }
        return;
      }
      final fields = {
        'mode': resident.destinations[destinationIndex].mode.code,
        'minutes': minutes,
        'distance_m': distanceM,
        'origin': origin.code,
        'computed_at': timeToJson(b.at),
      };
      if (existing.isEmpty) {
        b.create<CommuteResult>(EntityType.commuteResult, {
          'listing_id': listingId,
          'resident_id': residentId,
          'destination_index': destinationIndex,
          ...fields,
        });
      } else {
        b.update<CommuteResult>(
          EntityType.commuteResult,
          existing.first.id,
          fields,
        );
      }
    }).$2;
  }

  /// 给房源补一条来源记录，例如粘贴的原文。
  (SourceRecord, String) addSource(
    String listingId,
    Map<String, Object?> fields, {
    SourceOrigin origin = SourceOrigin.manual,
    String actor = Actor.user,
  }) {
    _needListing(listingId);
    return store.write(
      actor,
      (b) => b.create<SourceRecord>(EntityType.sourceRecord, {
        ...fields,
        'listing_id': listingId,
        'origin': origin.code,
        'captured_at': fields['captured_at'] ?? timeToJson(b.at),
      }),
    );
  }

  (Attachment, String) addAttachment(
    Map<String, Object?> fields, {
    String actor = Actor.user,
  }) => store.write(
    actor,
    (b) => b.create<Attachment>(EntityType.attachment, fields),
  );

  String deleteAttachment(String id, {String actor = Actor.user}) =>
      store.write(actor, (b) => b.delete(EntityType.attachment, id)).$2;

  Attachment _needAttachment(String id) =>
      store.get<Attachment>(EntityType.attachment, id) ??
      (throw StoreException(
        tr('找不到这个附件：$id', 'Could not find attachment $id'),
      ));

  /// 附件属于哪套房源。
  String _listingOfAttachment(Attachment a) {
    if (a.ownerEntity == EntityType.listing.code) return a.ownerId;
    final owner = store.find(EntityType.byCode(a.ownerEntity), a.ownerId);
    return owner?.toJson()['listing_id'] as String? ??
        (throw StoreException(
          tr(
            '这个附件所属的记录已经不在了',
            'The record this attachment belongs to no longer exists',
          ),
        ));
  }

  /// 修改一张图片的说明（`caption`）和房间（`room`）。
  String updateImage(
    String attachmentId,
    Map<String, Object?> patch, {
    String actor = Actor.user,
  }) {
    _needAttachment(attachmentId);
    final fields = <String, Object?>{};
    for (final e in patch.entries) {
      switch (e.key) {
        case 'caption':
          fields['caption'] = cleanText(e.value as String?, maxLength: 500);
        case 'room':
          final code = e.value as String?;
          if (code != null && !ImageRoom.values.any((r) => r.code == code)) {
            throw StoreException(tr('不认识的房间：$code', 'Unknown room: $code'));
          }
          fields['room'] = code;
        default:
          throw StoreException(
            tr('图片没有可修改的字段 ${e.key}', 'Images have no editable field ${e.key}'),
          );
      }
    }
    return store
        .write(
          actor,
          (b) =>
              b.update<Attachment>(EntityType.attachment, attachmentId, fields),
        )
        .$2;
  }

  /// 把自己加的图片关联到一次看房记录；[viewingId] 为空时只挂在房源上。
  String setImageViewing(String attachmentId, String? viewingId) {
    final a = _needAttachment(attachmentId);
    if (a.ownerEntity == EntityType.sourceRecord.code) {
      throw StoreException(
        tr(
          '来源记录里的图片不能关联到看房记录',
          'Images from a source record cannot be linked to a viewing',
        ),
      );
    }
    final listingId = _listingOfAttachment(a);
    if (viewingId != null) {
      final v = store.get<Viewing>(EntityType.viewing, viewingId);
      if (v == null || v.listingId != listingId) {
        throw StoreException(
          tr('找不到这套房源的这次看房记录', 'Could not find this viewing for the listing'),
        );
      }
    }
    return store
        .write(
          Actor.user,
          (b) => b.update<Attachment>(EntityType.attachment, attachmentId, {
            'owner_entity':
                (viewingId == null ? EntityType.listing : EntityType.viewing)
                    .code,
            'owner_id': viewingId ?? listingId,
          }),
        )
        .$2;
  }

  /// 把一张图片设为所属房源的封面；[cover] 为假时取消。
  String setCover(String attachmentId, {bool cover = true}) {
    final a = _needAttachment(attachmentId);
    if (!a.isImage) {
      throw StoreException(
        tr('只有图片可以设为封面', 'Only images can be set as the cover'),
      );
    }
    final listingId = _listingOfAttachment(a);
    return store.write(Actor.user, (b) {
      for (final other in bundle(listingId)!.attachments) {
        if (other.isCover && other.id != attachmentId) {
          b.update<Attachment>(EntityType.attachment, other.id, {
            'is_cover': false,
          });
        }
      }
      b.update<Attachment>(EntityType.attachment, attachmentId, {
        'is_cover': cover,
      });
    }).$2;
  }

  /// 记下一批按网址登记的图片保存到了哪里。[saved] 的键是附件，
  /// 值含 `path`、`content_hash`、`media_type`，可以带 `perceptual_hash`。没有可记的内容时返回空。
  String? saveImageFiles(Map<String, Map<String, Object?>> saved) {
    final live = {
      for (final e in saved.entries)
        if (store.get<Attachment>(EntityType.attachment, e.key) != null)
          e.key: e.value,
    };
    if (live.isEmpty) return null;
    return store.write(Actor.user, (b) {
      for (final e in live.entries) {
        b.update<Attachment>(EntityType.attachment, e.key, {
          'path': e.value['path'],
          'content_hash': e.value['content_hash'],
          'media_type': e.value['media_type'],
          if (e.value['perceptual_hash'] != null)
            'perceptual_hash': e.value['perceptual_hash'],
        });
      }
    }).$2;
  }

  /// 记下一批图片的感知哈希，键是附件。
  String? saveImageHashes(Map<String, String> hashes) {
    final live = {
      for (final e in hashes.entries)
        if (store.get<Attachment>(EntityType.attachment, e.key) != null)
          e.key: e.value,
    };
    if (live.isEmpty) return null;
    return store.write(Actor.user, (b) {
      for (final e in live.entries) {
        b.update<Attachment>(EntityType.attachment, e.key, {
          'perceptual_hash': e.value,
        });
      }
    }).$2;
  }

  // ---------------------------------------------------------------- 合并

  /// 记下两套房源“不是同一套”，之后不再提示。
  String markDistinct(String a, String b, {String actor = Actor.user}) {
    _needListing(a);
    _needListing(b);
    return store.write(actor, (w) {
      final known = store
          .query<DistinctPair>(EntityType.distinctPair)
          .any((p) => p.matches(a, b));
      if (!known) {
        w.create<DistinctPair>(EntityType.distinctPair, {
          'listing_a_id': a,
          'listing_b_id': b,
        });
      }
    }).$2;
  }

  /// 把 [dropId] 并入 [keepId]。双方的来源记录、字段出处、联系人、看房记录
  /// 和附件全部保留；风险项取更严重的状态。整个合并是一个批次，可以撤销。
  String mergeListings(
    String keepId,
    String dropId, {
    String actor = Actor.user,
  }) {
    if (keepId == dropId) {
      throw StoreException(
        tr('不能把房源并入它自己', 'A listing cannot be merged into itself'),
      );
    }
    final keep = _needListing(keepId);
    final drop = _needListing(dropId);
    if (keep.projectId != drop.projectId) {
      throw StoreException(
        tr('两套房源不在同一个项目里', 'The two listings are not in the same project'),
      );
    }
    return store.write(actor, (b) {
      void move(EntityType t) {
        for (final e in store.query<Entity>(t, where: {'listing_id': dropId})) {
          b.update<Entity>(t, e.id, {'listing_id': keepId});
        }
      }

      move(EntityType.fieldClaim);
      move(EntityType.sourceRecord);
      move(EntityType.viewing);

      // 图片：挂在房源上的改挂到留下的那套；封面只留一张。
      final hasCover = bundle(keepId)!.attachments.any((a) => a.isCover);
      for (final a in bundle(dropId)!.attachments) {
        final own = a.ownerEntity == EntityType.listing.code;
        final patch = <String, Object?>{
          if (own) 'owner_id': keepId,
          if (hasCover && a.isCover) 'is_cover': false,
        };
        if (patch.isNotEmpty) {
          b.update<Attachment>(EntityType.attachment, a.id, patch);
        }
      }

      final keptContacts = {
        for (final l in store.query<ListingContact>(
          EntityType.listingContact,
          where: {'listing_id': keepId},
        ))
          l.contactId,
      };
      for (final l in store.query<ListingContact>(
        EntityType.listingContact,
        where: {'listing_id': dropId},
      )) {
        if (keptContacts.contains(l.contactId)) {
          b.delete(EntityType.listingContact, l.id);
        } else {
          b.update<ListingContact>(EntityType.listingContact, l.id, {
            'listing_id': keepId,
          });
        }
      }

      final keptCommutes = {
        for (final c in store.query<CommuteResult>(
          EntityType.commuteResult,
          where: {'listing_id': keepId},
        ))
          (c.residentId, c.destinationIndex),
      };
      for (final c in store.query<CommuteResult>(
        EntityType.commuteResult,
        where: {'listing_id': dropId},
      )) {
        if (keptCommutes.contains((c.residentId, c.destinationIndex))) {
          b.delete(EntityType.commuteResult, c.id);
        } else {
          b.update<CommuteResult>(EntityType.commuteResult, c.id, {
            'listing_id': keepId,
          });
        }
      }

      final keptRisks = {
        for (final r in store.query<RiskCheck>(
          EntityType.riskCheck,
          where: {'listing_id': keepId},
        ))
          r.itemKey: r,
      };
      for (final r in store.query<RiskCheck>(
        EntityType.riskCheck,
        where: {'listing_id': dropId},
      )) {
        final k = keptRisks[r.itemKey];
        if (k == null) {
          b.update<RiskCheck>(EntityType.riskCheck, r.id, {
            'listing_id': keepId,
          });
        } else {
          b.update<RiskCheck>(EntityType.riskCheck, k.id, {
            'state': worseRiskState(k.state, r.state).code,
            'note': mergeRiskNotes(k.note, r.note),
          });
          b.delete(EntityType.riskCheck, r.id);
        }
      }

      // 房源自身的字段：关键字段按出处重新选取，其余字段补上原来为空的。
      final keepJson = keep.toJson();
      final dropJson = drop.toJson();
      final keepLease = _leaseOf(keepId);
      final dropLease = _leaseOf(dropId);
      final fill = <String, Object?>{};
      for (final f in listingFields) {
        if (f.owner != EntityType.listing || f.isKey) continue;
        if (f.key == 'tags') {
          fill['tags'] = {...keep.tags, ...drop.tags}.toList();
        } else if (f.key == 'notes') {
          fill['notes'] = mergeRiskNotes(keep.notes, drop.notes);
        } else if (keepJson[f.key] == null && dropJson[f.key] != null) {
          fill[f.key] = dropJson[f.key];
        }
      }
      for (final k in ['community_id', 'lng', 'lat']) {
        if (keepJson[k] == null && dropJson[k] != null) fill[k] = dropJson[k];
      }
      b.update<Listing>(EntityType.listing, keepId, fill);

      final claimed = {
        for (final c in store.query<FieldClaim>(
          EntityType.fieldClaim,
          where: {'listing_id': keepId},
        ))
          c.fieldKey,
      };
      final keepLeaseJson = keepLease.toJson();
      final dropLeaseJson = dropLease.toJson();
      for (final key in keyFieldKeys) {
        if (claimed.contains(key)) {
          _recompute(b, keepId, key);
          continue;
        }
        final isLease = leaseFieldKeys.contains(key);
        final mine = (isLease ? keepLeaseJson : keepJson)[key];
        final theirs = (isLease ? dropLeaseJson : dropJson)[key];
        if (mine == null && theirs != null) _setField(b, keepId, key, theirs);
      }

      b.delete(EntityType.lease, dropLease.id);
      b.delete(EntityType.listing, dropId);
      _syncRisks(b, keepId);
    }).$2;
  }
}
