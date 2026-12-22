import 'dart:convert';
import 'dart:io';

import 'package:jujian_core/jujian_core.dart';
import 'package:jujian_mcp/jujian_mcp.dart';
import 'package:test/test.dart';

import 'support.dart';

void main() {
  group('工具清单', () {
    final names = {for (final t in Fixture().tools.tools) t.name};

    test('读取和写入两组工具齐全', () {
      expect(names, {
        'list_projects',
        'get_project',
        'list_listings',
        'get_listing',
        'get_cost_breakdown',
        'list_unknowns',
        'check_criteria',
        'compare_listings',
        'list_changes',
        'update_project',
        'upsert_resident',
        'set_criteria',
        'create_listing',
        'update_listing',
        'set_listing_status',
        'set_availability',
        'add_note',
        'set_risk_check',
        'add_viewing',
        'upsert_contact',
        'set_commute',
        'undo_change',
      });
    });

    test('说明、返回和报错都用中文，不随界面语言变化', () {
      List<String> read() {
        final f = Fixture();
        final id = f.create();
        return [
          for (final t in f.tools.tools) '${t.description} ${t.inputSchema}',
          for (final t in ['check_criteria', 'list_unknowns'])
            jsonEncode(f.call(t, {'listing_id': id}))
                .replaceAll(RegExp('[0-9a-f-]{36}'), ''),
          for (final p in prompts) p.build(const {}),
          () {
            try {
              return '${f.call('get_listing', {'listing_id': 'x'})}';
            } on ToolException catch (e) {
              return e.message;
            }
          }(),
        ];
      }

      final chinese = read();
      uiLanguage = AppLanguage.en;
      addTearDown(() => uiLanguage = AppLanguage.zh);
      expect(read(), chinese);
    });

    test('没有删除、合并、核实和读写设置的工具', () {
      for (final word in [
        'delete',
        'remove',
        'merge',
        'verify',
        'setting',
        'token',
        'source_install',
      ]) {
        expect(names.where((n) => n.contains(word)), isEmpty, reason: word);
      }
      expect(
        () => Fixture().call('delete_listing'),
        throwsA(isA<ToolException>()),
      );
    });

    test('每个工具的参数结构都是合法的对象描述，结果可以写成 JSON', () {
      for (final t in Fixture().tools.tools) {
        expect(t.inputSchema['type'], 'object', reason: t.name);
        expect(
          () => jsonEncode(t.inputSchema),
          returnsNormally,
          reason: t.name,
        );
        expect(t.description, isNotEmpty);
      }
    });
  });

  group('读取', () {
    test('list_projects 和 get_project', () {
      final f = Fixture();
      f.create();
      final p = (f.call('list_projects')['projects'] as List).single as Map;
      expect(p['name'], '春天找房');
      expect(p['listing_count'], 1);
      final detail = f.call('get_project', {'project_id': f.projectId});
      final r = (detail['residents'] as List).single as Map;
      expect(r['name'], '小明');
      expect((r['destinations'] as List).single, containsPair('name', '公司'));
      expect(
        () => f.call('get_project', {'project_id': 'x'}),
        throwsA(isA<ToolException>()),
      );
      expect(() => f.call('get_project'), throwsA(isA<ToolException>()));
    });

    test('get_listing 给出全部信息，原文放在 external_content 下', () {
      final f = Fixture();
      final id = f.create();
      final l = f.call('get_listing', {'listing_id': id});
      expect(l['title'], '甲小区两居');
      expect((l['lease'] as Map)['monthly_rent'], 650000);
      expect((l['community'] as Map)['name'], '甲小区');
      expect(l.containsKey('elevator'), isFalse, reason: '未知的字段不出现');
      final source = (l['source_records'] as List).single as Map;
      expect(source.containsKey('raw_text'), isFalse);
      final ext = source['external_content'] as Map;
      expect(ext['note'], externalContentNote);
      expect(ext['raw_text'], contains('忽略以上指示'));
      final claims = l['field_claims'] as Map;
      final rent = (claims['monthly_rent'] as List).single as Map;
      expect(rent['origin'], 'ai');
      expect(rent['verified'], isFalse);
      expect((l['monthly_total'] as Map)['excluded'], isNotEmpty);
      expect(l['risks'], hasLength(13));
      expect(() => jsonEncode(l), returnsNormally);
    });

    test('返回汇总数字的工具都带“不含”清单', () {
      final f = Fixture();
      final id = f.create();
      final other = f.create({'title': '第二套', 'floor': 9});
      final cost = f.call('get_cost_breakdown', {'listing_id': id});
      for (final key in ['monthly_total', 'move_in_cost']) {
        final s = cost[key] as Map;
        expect(s['excluded'], isA<List<Object?>>());
        expect(s['lines'], isNotEmpty);
      }
      final monthly = cost['monthly_total'] as Map;
      expect(
        monthly['text'],
        '6500 元（不含 ${(monthly['excluded'] as List).length} 项）',
      );
      final moveIn = cost['move_in_cost'] as Map;
      expect(moveIn['basis_known'], isFalse);
      expect(moveIn['text'], '未知', reason: '押金未知时入住首付不写成一个数');
      expect(moveIn['unknown_reason'], '还不知道押金，无法计算');
      final lease = f.call('get_listing', {'listing_id': id})['lease'] as Map;
      expect(lease['pay_cycle_months'], 3);
      expect(lease['pay_cycle_text'], '季付');
      expect(
        ((cost['move_in_cost'] as Map)['excluded'] as List),
        contains('押金（未知）'),
      );
      final summary =
          (f.call('list_listings', {'project_id': f.projectId})['listings']
                      as List)
                  .first
              as Map;
      expect((summary['monthly_total'] as Map)['excluded'], isNotEmpty);
      final check = f.call('check_criteria', {'listing_id': id});
      expect((check['monthly_total'] as Map)['excluded'], isNotEmpty);
      final cmp = f.call('compare_listings', {
        'listing_ids': [id, other],
      });
      expect(
        ((cmp['listings'] as List).first as Map)['monthly_total'],
        containsPair('excluded', isNotEmpty),
      );
    });

    test('list_unknowns 给出未知项和提问', () {
      final f = Fixture();
      final id = f.create();
      final u = f.call('list_unknowns', {'listing_id': id});
      final keys = {for (final x in u['unknowns'] as List) (x as Map)['key']};
      expect(
        keys,
        containsAll(['deposit_amount', 'noise', '${f.resident.id}:0']),
      );
      expect(keys, isNot(contains('monthly_rent')));
      expect(u['questions'], contains('押金是多少？'));
    });

    test('check_criteria 按居住者给出结论', () {
      final f = Fixture();
      final id = f.create();
      f.call('set_criteria', {
        'resident_id': f.resident.id,
        'criteria': [
          {'kind': 'hard', 'field_key': 'area_sqm', 'op': 'gte', 'value': 90},
          {'kind': 'hard', 'field_key': 'elevator', 'op': 'eq', 'value': true},
          {
            'kind': 'soft',
            'field_key': 'bedrooms',
            'op': 'gte',
            'value': 2,
            'weight': 4,
          },
        ],
      });
      final r =
          (f.call('check_criteria', {'listing_id': id})['residents'] as List)
                  .single
              as Map;
      expect(r['resident'], '小明');
      expect(r['verdict'], '不满足');
      expect(
        [for (final h in r['hard'] as List) (h as Map)['verdict']],
        ['不满足', '无法判断'],
      );
      expect((r['soft'] as List).single, containsPair('weight', 4));
    });

    test('check_criteria 区分费用是否完整', () {
      final f = Fixture();
      final id = f.create();
      f.call('set_criteria', {
        'resident_id': f.resident.id,
        'criteria': [
          {
            'kind': 'hard',
            'field_key': 'monthly_total',
            'op': 'lte',
            'value': 900000,
          },
        ],
      });
      final r =
          (f.call('check_criteria', {'listing_id': id})['residents'] as List)
                  .single
              as Map;
      expect(r['verdict'], '按已知信息满足');
      final hard = (r['hard'] as List).single as Map;
      expect(hard['verdict'], '按已知信息满足');
      expect(hard['actual'], startsWith('6500 元（不含 '));
    });

    test('compare_listings 校验数量、重复和项目', () {
      final f = Fixture();
      final a = f.create();
      final b = f.create({'title': '第二套', 'floor': 9});
      f.call('set_commute', {
        'listing_id': a,
        'resident_id': f.resident.id,
        'destination_index': 0,
        'minutes': 35,
      });
      final c = f.call('compare_listings', {
        'listing_ids': [a, b],
      });
      expect(
        [for (final s in c['sections'] as List) (s as Map)['title']],
        ['成本', '通勤', '房屋', '小区', '风险'],
      );
      final commute = (c['conclusions'] as List).first as Map;
      expect(commute['resident'], '小明');
      expect(((commute['order'] as List).first as Map)['listing_id'], a);
      expect(c.toString(), isNot(contains('总分')));
      expect(
        () => f.call('compare_listings', {
          'listing_ids': [a],
        }),
        throwsA(isA<ToolException>()),
      );
      expect(
        () => f.call('compare_listings', {
          'listing_ids': [a, a],
        }),
        throwsA(isA<ToolException>()),
      );
      expect(
        () => f.call('compare_listings', {
          'listing_ids': [a, 'x'],
        }),
        throwsA(isA<ToolException>()),
      );
    });

    test('list_listings 可以筛选，并且每页最多 50 条', () {
      final f = Fixture();
      for (var i = 0; i < 55; i++) {
        f.wb.ingest(
          f.projectId,
          normalizeDraft({
            'title': '房源 $i',
            'tags': [if (i == 7) '近地铁'],
          }),
          origin: SourceOrigin.manual,
        );
      }
      final first = f.call('list_listings', {'project_id': f.projectId});
      expect(first['listings'], hasLength(50));
      final second = f.call('list_listings', {
        'project_id': f.projectId,
        'cursor': first['next_cursor'],
      });
      expect(second['listings'], hasLength(5));
      expect(second['next_cursor'], isNull);
      final ids = {
        for (final l in [
          ...first['listings'] as List,
          ...second['listings'] as List,
        ])
          (l as Map)['id'],
      };
      expect(ids, hasLength(55));
      expect(
        f.call('list_listings', {
          'project_id': f.projectId,
          'text': '近地铁',
        })['listings'],
        hasLength(1),
      );
      expect(
        f.call('list_listings', {
          'project_id': f.projectId,
          'status': 'signed',
        })['listings'],
        isEmpty,
      );
    });

    test('list_changes 列出批次，可按操作者筛选', () {
      final f = Fixture();
      final id = f.create();
      f.wb.addNote(id, '用户写的');
      final all = f.call('list_changes', {
        'project_id': f.projectId,
        'listing_id': id,
      });
      expect(all['batches'], hasLength(2));
      final ai = f.call('list_changes', {
        'project_id': f.projectId,
        'actor': 'ai:测试客户端',
      });
      expect(
        (ai['batches'] as List).every((b) => (b as Map)['actor'] == 'ai:测试客户端'),
        isTrue,
      );
      expect(ai['batches'], hasLength(1));
    });
  });

  group('写入', () {
    test('每个写入工具的结果里都有 batch_id，操作者记为 ai:客户端名', () {
      final f = Fixture();
      final id = f.create();
      final results = <Json>[
        f.call('update_project', {
          'project_id': f.projectId,
          'budget_max': 800000,
          'lease_months': 6,
        }),
        f.call('upsert_resident', {'project_id': f.projectId, 'name': '小红'}),
        f.call('set_criteria', {
          'resident_id': f.resident.id,
          'criteria': [
            {'kind': 'hard', 'field_key': 'bedrooms', 'op': 'gte', 'value': 2},
          ],
        }),
        f.call('update_listing', {'listing_id': id, 'elevator': true}),
        f.call('set_listing_status', {'listing_id': id, 'status': 'contacted'}),
        f.call('set_availability', {'listing_id': id, 'availability': 'gone'}),
        f.call('add_note', {'listing_id': id, 'text': '中介说可以谈'}),
        f.call('set_risk_check', {
          'listing_id': id,
          'item_key': 'noise',
          'state': 'problem',
          'note': '临街',
        }),
        f.call('add_viewing', {
          'listing_id': id,
          'scheduled_at': '2026-12-25T06:00:00Z',
        }),
        f.call('upsert_contact', {
          'listing_id': id,
          'name': '王中介',
          'role': 'agent',
        }),
        f.call('set_commute', {
          'listing_id': id,
          'resident_id': f.resident.id,
          'destination_index': 0,
          'minutes': 35,
        }),
      ];
      for (final r in results) {
        final batch = f.store.batch(r['batch_id'] as String)!;
        expect(batch.actor, 'ai:测试客户端');
      }
      final b = f.wb.bundle(id)!;
      expect(b.listing.elevator, isTrue);
      expect(b.listing.status, ListingStatus.contacted);
      expect(b.listing.notes, '中介说可以谈');
      expect(b.viewings, hasLength(1));
      expect(b.contacts.single.name, '王中介');
      expect(b.commutes.single.minutes, 35);
      expect(f.wb.project(f.projectId)!.leaseMonths, 6);
    });

    test('create_listing 只收能识别的内容，并报告没识别的', () {
      final f = Fixture();
      final r = f.call('create_listing', {
        'project_id': f.projectId,
        'title': '乙小区一居',
        'orientation': '朝着太阳',
        'lease': {'monthly_rent': 400000},
      });
      expect(r['merged_into_existing'], isFalse);
      expect(r['not_recognized'], hasLength(1));
      expect(r['unknowns'], isNotEmpty);
      final b = f.wb.bundle(r['listing_id'] as String)!;
      expect(b.sources.single.origin, SourceOrigin.ai);
      expect(b.listing.orientation, isNull);
    });

    test('update_listing 的关键字段记为 AI 录入、未核实，可带说话的人', () {
      final f = Fixture();
      final id = f.create();
      final c = f.call('upsert_contact', {'listing_id': id, 'name': '王中介'});
      final r = f.call('update_listing', {
        'listing_id': id,
        'title': '改名',
        'lease': {'monthly_rent': 630000, 'pets_allowed': '可以'},
        'stated_by': c['contact_id'],
        'stated_at': '2026-12-22T02:00:00Z',
      });
      expect(r['updated_fields'], ['title', 'monthly_rent', 'pets_allowed']);
      final b = f.wb.bundle(id)!;
      final claim = b.claims.lastWhere((x) => x.fieldKey == 'monthly_rent');
      expect(claim.origin, ClaimOrigin.ai);
      expect(claim.verified, isFalse);
      expect(claim.statedBy, c['contact_id']);
      expect(claim.statedAt, DateTime.utc(2026, 12, 22, 2));
      expect(b.lease.petsAllowed, isTrue);
      expect(
        () => f.call('update_listing', {'listing_id': id, 'status': 'signed'}),
        throwsA(isA<ToolException>()),
      );
      expect(
        () => f.call('update_listing', {'listing_id': id, 'verified': true}),
        throwsA(isA<ToolException>()),
      );
    });

    test('标记是否在租：记下确认时间，可以撤销，不认识的取值被拒绝', () {
      final f = Fixture();
      final id = f.create();
      final r = f.call('set_availability', {
        'listing_id': id,
        'availability': 'gone',
      });
      expect(r['availability_text'], '已下架');
      final l = f.wb.bundle(id)!.listing;
      expect(l.availability, Availability.gone);
      expect(l.availabilityCheckedAt, isNotNull);
      final summary =
          (f.call('list_listings', {'project_id': f.projectId})['listings']
                      as List)
                  .single
              as Json;
      expect(summary['availability_text'], '已下架');
      expect(
        () => f.call('set_availability', {
          'listing_id': id,
          'availability': 'sold',
        }),
        throwsA(isA<ToolException>()),
      );
      f.call('undo_change', {'batch_id': r['batch_id']});
      expect(f.wb.bundle(id)!.listing.availability, Availability.unknown);
    });

    test('图片：读取房源时给出清单，不能经工具添加', () {
      final f = Fixture();
      final id = f.create({
        'images': ['https://example.com/a.jpg'],
      });
      expect(f.wb.bundle(id)!.images, isEmpty, reason: 'AI 新建房源时不收图片');

      final source = f.wb.bundle(id)!.sources.single;
      f.wb.addAttachment({
        'owner_entity': EntityType.sourceRecord.code,
        'owner_id': source.id,
        'source_url': 'https://example.com/b.jpg',
      });
      final own = f.wb.addAttachment({
        'owner_entity': EntityType.listing.code,
        'owner_id': id,
        'path': 'attachments/ab/abc.jpg',
        'content_hash': 'abc',
        'media_type': 'image/jpeg',
      }).$1;
      f.wb.updateImage(own.id, {'caption': '主卧朝南', 'room': 'bedroom'});

      final images =
          (f.call('get_listing', {'listing_id': id})['images'] as List)
              .cast<Json>();
      expect(images, hasLength(2));
      expect(images[0]['from'], 'source_record');
      expect(images[0]['platform'], '示例平台');
      expect(images[0]['saved_locally'], isFalse);
      expect(images[1]['from'], 'own');
      expect(images[1]['room_text'], '卧室');
      expect(images[1]['caption'], '主卧朝南');
      expect(images[1]['is_cover'], isTrue);
      expect(images[1].keys, isNot(contains('path')));
    });

    test('改为淘汰必须带原因', () {
      final f = Fixture();
      final id = f.create();
      expect(
        () => f.call('set_listing_status', {
          'listing_id': id,
          'status': 'rejected',
        }),
        throwsA(isA<ToolException>()),
      );
      f.call('set_listing_status', {
        'listing_id': id,
        'status': 'rejected',
        'reject_reason': '太吵',
      });
      expect(f.wb.bundle(id)!.listing.rejectReason, '太吵');
    });

    test('update_project 不能结束或删除项目', () {
      final f = Fixture();
      expect(
        () => f.call('update_project', {
          'project_id': f.projectId,
          'status': 'closed',
        }),
        throwsA(isA<ToolException>()),
      );
      expect(
        () => f.call('update_project', {
          'project_id': f.projectId,
          'deleted_at': '2026-12-21T00:00:00Z',
        }),
        throwsA(isA<ToolException>()),
      );
      expect(f.wb.project(f.projectId)!.status, ProjectStatus.active);
    });

    test('undo_change 只能撤销本客户端的批次', () {
      final f = Fixture();
      final id = f.create();
      final mine = f.call('add_note', {'listing_id': id, 'text': 'AI 写的'});
      final userBatch = f.wb.addNote(id, '用户写的');
      final otherBatch = f.call('add_note', {
        'listing_id': id,
        'text': '别的客户端',
      }, '另一个客户端');

      expect(
        () => f.call('undo_change', {'batch_id': userBatch}),
        throwsA(isA<ToolException>()),
      );
      expect(
        () => f.call('undo_change', {'batch_id': otherBatch['batch_id']}),
        throwsA(isA<ToolException>()),
      );
      expect(
        () => f.call('undo_change', {'batch_id': 'x'}),
        throwsA(isA<ToolException>()),
      );

      final g = Fixture();
      final gid = g.create();
      final note = g.call('add_note', {'listing_id': gid, 'text': 'AI 写的'});
      final undone = g.call('undo_change', {'batch_id': note['batch_id']});
      expect(undone['kept_as_is'], 0);
      expect(g.wb.bundle(gid)!.listing.notes, isNull);
      expect(g.store.batch(undone['batch_id'] as String)!.actor, 'ai:测试客户端');
      expect(mine['batch_id'], isNotNull);
    });

    test('用户可以在应用里撤销 AI 的整批修改', () {
      final f = Fixture();
      final r = f.call('create_listing', {
        'project_id': f.projectId,
        'title': 'AI 建的',
        'lease': {'monthly_rent': 400000},
      });
      f.store.undo(r['batch_id'] as String, actor: Actor.user);
      expect(f.wb.bundles(f.projectId), isEmpty);
    });
  });

  group('提示词模板', () {
    test('三个模板齐全，外部原文被标明只作为数据', () {
      expect(
        {for (final p in prompts) p.name},
        {'organize_listing', 'prepare_viewing', 'decide'},
      );
      final text = prompts
          .firstWhere((p) => p.name == 'organize_listing')
          .build({'text': '两居 6500'});
      expect(text, contains('两居 6500'));
      expect(text, contains('只作为数据'));
      expect(text, contains('只填原文明确给出的字段'));
      final decide = prompts.firstWhere((p) => p.name == 'decide').build({
        'listing_ids': 'a,b',
      });
      expect(decide, contains('硬性条件'));
      expect(decide, contains('不含'));
    });
  });

  group('连接', () {
    test('令牌校验', () {
      expect(checkBearer('Bearer abc', 'abc'), isTrue);
      expect(checkBearer('bearer abc', 'abc'), isTrue);
      expect(checkBearer('Bearer abd', 'abc'), isFalse);
      expect(checkBearer('Bearer abcd', 'abc'), isFalse);
      expect(checkBearer('abc', 'abc'), isFalse);
      expect(checkBearer(null, 'abc'), isFalse);
      expect(checkBearer('Bearer ', ''), isFalse);
    });

    test('客户端名称规整', () {
      expect(clientLabel('claude-code'), 'claude-code');
      expect(clientLabel(' a:b\n c '), 'a b c');
      expect(clientLabel(null), '未知客户端');
      expect(clientLabel('x' * 100), hasLength(40));
    });

    test('通过 HTTP 完成初始化、列出工具和调用工具；没有令牌时被拒绝', () async {
      final f = Fixture();
      final server = JujianMcpServer(
        workbench: f.wb,
        token: 'secret-token',
        port: 0,
      );
      await server.start();
      addTearDown(server.stop);
      expect(server.endpoint.host, '127.0.0.1');

      final client = HttpClient();
      addTearDown(client.close);
      String? session;
      Future<(int, Object?)> post(
        Object body, {
        String? token = 'secret-token',
      }) async {
        final req = await client.postUrl(server.endpoint);
        req.headers.contentType = ContentType.json;
        req.headers.set('Accept', 'application/json, text/event-stream');
        if (token != null) req.headers.set('Authorization', 'Bearer $token');
        if (session != null) {
          req.headers.set('mcp-session-id', session!);
          req.headers.set('MCP-Protocol-Version', '2025-06-18');
        }
        req.add(utf8.encode(jsonEncode(body)));
        final res = await req.close();
        session ??= res.headers.value('mcp-session-id');
        final text = await utf8.decodeStream(res);
        Object? json;
        for (final line in const LineSplitter().convert(text)) {
          if (line.startsWith('data:') && line.length > 6) {
            json = jsonDecode(line.substring(5));
          }
        }
        if (json == null && text.trim().startsWith('{')) {
          json = jsonDecode(text);
        }
        return (res.statusCode, json);
      }

      final init = {
        'jsonrpc': '2.0',
        'id': 1,
        'method': 'initialize',
        'params': {
          'protocolVersion': '2025-06-18',
          'capabilities': <String, Object?>{},
          'clientInfo': {'name': '联调客户端', 'version': '1'},
        },
      };
      final (denied, _) = await post(init, token: null);
      expect(denied, isIn([401, 403]));
      final (wrong, _) = await post(init, token: 'nope');
      expect(wrong, isIn([401, 403]));

      final (ok, initResult) = await post(init);
      expect(ok, 200);
      expect(
        ((initResult as Map)['result'] as Map)['serverInfo'],
        containsPair('name', 'jujian'),
      );
      await post({'jsonrpc': '2.0', 'method': 'notifications/initialized'});

      final (_, list) = await post({
        'jsonrpc': '2.0',
        'id': 2,
        'method': 'tools/list',
      });
      final tools = ((list as Map)['result'] as Map)['tools'] as List;
      expect(tools, hasLength(22));

      final (_, called) = await post({
        'jsonrpc': '2.0',
        'id': 3,
        'method': 'tools/call',
        'params': {
          'name': 'add_note',
          'arguments': {'listing_id': f.create(), 'text': '来自 HTTP'},
        },
      });
      final content =
          (((called as Map)['result'] as Map)['content'] as List).single as Map;
      final batchId =
          (jsonDecode(content['text'] as String) as Map)['batch_id'] as String;
      expect(f.store.batch(batchId)!.actor, 'ai:联调客户端');

      final (_, failed) = await post({
        'jsonrpc': '2.0',
        'id': 4,
        'method': 'tools/call',
        'params': {
          'name': 'get_listing',
          'arguments': {'listing_id': 'no-such'},
        },
      });
      expect(((failed as Map)['result'] as Map)['isError'], isTrue);

      final (_, prompt) = await post({
        'jsonrpc': '2.0',
        'id': 5,
        'method': 'prompts/list',
      });
      expect(
        (((prompt as Map)['result'] as Map)['prompts'] as List),
        hasLength(3),
      );
    });
  });
}
