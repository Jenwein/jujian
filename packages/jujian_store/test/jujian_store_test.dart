import 'dart:convert';
import 'dart:io';

import 'package:jujian_core/jujian_core.dart';
import 'package:jujian_store/jujian_store.dart';
import 'package:jujian_store/src/schema.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

import 'support.dart';

final _t = DateTime.utc(2026, 12, 21).toIso8601String();

/// 每种实体的一条最小记录，用来核对表结构。
const _samples = <EntityType, Map<String, Object?>>{
  EntityType.project: {'name': 'p'},
  EntityType.resident: {'project_id': 'p', 'name': 'r'},
  EntityType.criterion: {
    'resident_id': 'r',
    'kind': 'hard',
    'field_key': 'bedrooms',
    'op': 'gte',
    'value': 2,
  },
  EntityType.community: {'name': 'c'},
  EntityType.listing: {'project_id': 'p', 'title': 't'},
  EntityType.lease: {'listing_id': 'l'},
  EntityType.fieldClaim: {
    'listing_id': 'l',
    'field_key': 'floor',
    'value': 5,
    'origin': 'user',
    'stated_at': '2026-12-21T00:00:00.000Z',
  },
  EntityType.sourceRecord: {
    'listing_id': 'l',
    'origin': 'manual',
    'captured_at': '2026-12-21T00:00:00.000Z',
  },
  EntityType.contact: {'name': 'c'},
  EntityType.listingContact: {'listing_id': 'l', 'contact_id': 'c'},
  EntityType.viewing: {'listing_id': 'l'},
  EntityType.riskCheck: {'listing_id': 'l', 'item_key': 'noise'},
  EntityType.commuteResult: {
    'listing_id': 'l',
    'resident_id': 'r',
    'destination_index': 0,
  },
  EntityType.attachment: {
    'owner_entity': 'viewing',
    'owner_id': 'v',
    'path': 'attachments/ab/abc.jpg',
    'content_hash': 'abc',
  },
  EntityType.distinctPair: {'listing_a_id': 'a', 'listing_b_id': 'b'},
};

void main() {
  group('表结构', () {
    test('每种实体的列与它的字段一一对应', () {
      for (final type in EntityType.values) {
        final entity = type.decode({
          ..._samples[type]!,
          'id': 'x',
          'created_at': _t,
          'updated_at': _t,
        });
        expect(
          entityColumns[type]!.keys.toSet(),
          entity.fieldsToJson().keys.toSet(),
          reason: type.code,
        );
      }
    });

    test('新数据库升级到当前版本，再次打开不重复执行', () {
      final db = sqlite3.openInMemory();
      migrate(db);
      expect(
        db.select('PRAGMA user_version').first.values.first,
        schemaVersion,
      );
      final tables = {
        for (final r in db.select(
          "SELECT name FROM sqlite_master WHERE type = 'table'",
        ))
          r['name'],
      };
      expect(tables, containsAll([for (final t in EntityType.values) t.code]));
      expect(tables, contains('change_log'));
      expect(() => migrate(db), returnsNormally);
      db.close();
    });

    test('版本 1 的数据库升级后，附件表补上图片用的列，原有内容不变', () {
      final db = sqlite3.openInMemory();
      db.execute('''
        CREATE TABLE attachment (
          id TEXT PRIMARY KEY NOT NULL, created_at TEXT NOT NULL,
          updated_at TEXT NOT NULL, deleted_at TEXT,
          owner_entity TEXT, owner_id TEXT, path TEXT, content_hash TEXT,
          media_type TEXT, original_name TEXT)''');
      db.execute(
        "INSERT INTO attachment VALUES ('a1', '2026-12-01T00:00:00.000Z', "
        "'2026-12-01T00:00:00.000Z', NULL, 'viewing', 'v1', "
        "'attachments/ab/abc.jpg', 'abc', 'image/jpeg', '客厅.jpg')",
      );
      db.execute('PRAGMA user_version = 1');
      migrate(db);
      final a = decodeRow(
        EntityType.attachment,
        db.select('SELECT * FROM attachment').single,
      ) as Attachment;
      expect(a.path, 'attachments/ab/abc.jpg');
      expect(a.isCover, isFalse);
      expect(a.sourceUrl, isNull);
      expect(a.isImage, isTrue);
      db.close();
    });

    test('数据库比应用新时拒绝打开', () {
      final db = sqlite3.openInMemory();
      db.execute('PRAGMA user_version = ${schemaVersion + 1}');
      expect(() => migrate(db), throwsStateError);
      db.close();
    });
  });

  group('写入入口', () {
    test('各种类型的字段写进去再读出来不变', () {
      final f = Fixture();
      final (l, _) = f.store.write(
        Actor.user,
        (b) => b.create<Listing>(EntityType.listing, {
          'project_id': f.projectId,
          'title': '测试',
          'area_sqm': 78.5,
          'elevator': false,
          'facilities': ['ac', 'washer'],
          'tags': ['近地铁'],
          'floor': 5,
          'orientation': 'ns',
        }),
      );
      final back = f.store.get<Listing>(EntityType.listing, l.id)!;
      expect(back.toJson(), l.toJson());
      expect(back.elevator, isFalse);
      expect(back.privateBathroom, isNull);
      expect(back.facilities, {Facility.ac, Facility.washer});
    });

    test('新建和修改都记入修改历史，同一次写入共用一个批次', () {
      final f = Fixture();
      final (id, batchId) = f.store.write(Actor.ai('测试客户端'), (b) {
        final l = b.create<Listing>(EntityType.listing, {
          'project_id': f.projectId,
          'title': '旧标题',
        });
        b.update<Listing>(EntityType.listing, l.id, {
          'title': '新标题',
          'floor': 3,
          'notes': null,
        });
        return l.id;
      });
      final batch = f.store.batch(batchId)!;
      expect(batch.actor, 'ai:测试客户端');
      expect(batch.entries.map((e) => e.field), ['*', 'title', 'floor']);
      expect(batch.entries[1].oldValue, '旧标题');
      expect(batch.entries[1].newValue, '新标题');
      expect(batch.entries.every((e) => e.entityId == id), isTrue);
      expect(f.store.batches(listingId: id).single.batchId, batchId);
      expect(f.store.batches(listingId: id).single.listingIds, [id]);
      expect(f.store.batches(projectId: f.projectId), hasLength(2));
    });

    test('写入中途出错时全部回滚', () {
      final f = Fixture();
      expect(
        () => f.store.write(Actor.user, (b) {
          b.create<Listing>(EntityType.listing, {
            'project_id': f.projectId,
            'title': 'a',
          });
          b.update<Listing>(EntityType.listing, 'no-such-id', {'title': 'b'});
        }),
        throwsA(isA<StoreException>()),
      );
      expect(f.store.query<Listing>(EntityType.listing), isEmpty);
      expect(f.store.batches(projectId: f.projectId), hasLength(1));
    });

    test('不合法的取值被拒绝', () {
      final f = Fixture();
      expect(
        () => f.store.write(
          Actor.user,
          (b) => b.create<Listing>(EntityType.listing, {
            'project_id': f.projectId,
            'title': 'a',
            'orientation': 'up',
          }),
        ),
        throwsFormatException,
      );
    });

    test('来源记录写入后不能修改内容', () {
      final f = Fixture();
      final id = f.ingest({
        ...sampleListing,
        'source': {'raw_text': '原文'},
      }).listingId;
      final source = f.wb.bundle(id)!.sources.single;
      expect(
        () => f.store.write(
          Actor.user,
          (b) => b.update<SourceRecord>(EntityType.sourceRecord, source.id, {
            'raw_text': '改过的',
          }),
        ),
        throwsA(isA<StoreException>()),
      );
    });

    test('删除是软删除，默认查询看不到', () {
      final f = Fixture();
      final id = f.ingest(sampleListing).listingId;
      f.wb.deleteListing(id);
      expect(f.wb.bundles(f.projectId), isEmpty);
      expect(
        f.store
            .get<Listing>(EntityType.listing, id, includeDeleted: true)!
            .isDeleted,
        isTrue,
      );
    });

    test('提交后发出变更通知', () async {
      final f = Fixture();
      final events = <void>[];
      f.store.changes.listen(events.add);
      f.ingest(sampleListing);
      await Future<void>.delayed(Duration.zero);
      expect(events, hasLength(1));
    });
  });

  group('撤销', () {
    test('撤销修改恢复原值，撤销本身也记入历史', () {
      final f = Fixture();
      final id = f.ingest(sampleListing).listingId;
      final batchId = f.wb.updateListing(id, {'title': '改名', 'bedrooms': 3});
      final r = f.store.undo(batchId, actor: Actor.user);
      expect(r.skipped, 0);
      final l = f.wb.bundle(id)!.listing;
      expect(l.title, '甲小区两居');
      expect(l.bedrooms, 2);
      expect(f.store.batch(batchId)!.undoneBy, r.batchId);
      expect(f.store.batch(r.batchId)!.undoOf, batchId);
      expect(
        () => f.store.undo(batchId, actor: Actor.user),
        throwsA(isA<StoreException>()),
      );
    });

    test('撤销新建会删除这一批建出的全部记录', () {
      final f = Fixture();
      final r = f.ingest(
        sampleListing,
        origin: SourceOrigin.ai,
        actor: Actor.ai('c'),
      );
      expect(f.wb.bundles(f.projectId), hasLength(1));
      f.store.undo(r.batchId, actor: Actor.user);
      expect(f.wb.bundles(f.projectId), isEmpty);
      expect(f.store.query<FieldClaim>(EntityType.fieldClaim), isEmpty);
      expect(f.store.query<Community>(EntityType.community), isEmpty);
    });

    test('撤销可以再被撤销', () {
      final f = Fixture();
      final id = f.ingest(sampleListing).listingId;
      final b1 = f.wb.updateListing(id, {'title': '改名'});
      final undo = f.store.undo(b1, actor: Actor.user);
      f.store.undo(undo.batchId, actor: Actor.user);
      expect(f.wb.bundle(id)!.listing.title, '改名');
    });

    test('字段之后又被改过时保持现状', () {
      final f = Fixture();
      final id = f.ingest(sampleListing).listingId;
      final b1 = f.wb.updateListing(id, {'title': '第一次', 'bedrooms': 3});
      f.wb.updateListing(id, {'title': '第二次'});
      final r = f.store.undo(b1, actor: Actor.user);
      expect(r.skipped, 1);
      final l = f.wb.bundle(id)!.listing;
      expect(l.title, '第二次');
      expect(l.bedrooms, 2);
    });
  });

  group('备份', () {
    test('导出再导入到另一个库，内容一致', () {
      final f = Fixture();
      f.addResident('小明');
      final id = f.ingest(sampleListing).listingId;
      f.wb.setStatus(id, ListingStatus.viewed);
      final dump =
          jsonDecode(jsonEncode(f.store.dump())) as Map<String, Object?>;

      final other = Fixture();
      other.ingest({'title': '会被替换掉'});
      other.store.restore(dump);
      expect(jsonEncode(other.store.dump()), jsonEncode(f.store.dump()));
      expect(other.wb.bundle(id)!.listing.status, ListingStatus.viewed);
      expect(other.wb.bundles(f.projectId), hasLength(1));
    });

    test('不合法的备份不改动现有数据', () {
      final f = Fixture();
      f.ingest(sampleListing);
      final dump =
          jsonDecode(jsonEncode(f.store.dump())) as Map<String, Object?>;
      ((dump['tables'] as Map)['listing'] as List).add({'id': 'broken'});
      expect(() => f.store.restore(dump), throwsA(isA<StoreException>()));
      expect(
        () => f.store.restore({'tables': <String, Object?>{}}),
        throwsA(isA<StoreException>()),
      );
      expect(f.wb.bundles(f.projectId), hasLength(1));
    });

    test('附件按内容哈希存放，随整体导出和导入一起走', () {
      final tmp = Directory.systemTemp.createTempSync('jujian_test_');
      addTearDown(() => tmp.deleteSync(recursive: true));
      final dir = DataDirectory(Directory(p.join(tmp.path, 'a')))..ensure();
      final f = Fixture();
      final id = f.ingest(sampleListing).listingId;
      final viewing = f.wb.addViewing(id, {'notes': '看过了'}).$1;
      final photo = File(p.join(tmp.path, '客厅.JPG'))
        ..writeAsBytesSync([1, 2, 3]);
      final a = dir.addAttachment(
        f.wb,
        photo,
        ownerEntity: EntityType.viewing,
        ownerId: viewing.id,
      );
      expect(a.originalName, '客厅.JPG');
      expect(a.mediaType, 'image/jpeg');
      expect(
        a.path,
        'attachments/${a.contentHash!.substring(0, 2)}/${a.contentHash}.jpg',
      );
      expect(dir.fileOf(a)!.readAsBytesSync(), [1, 2, 3]);
      expect(f.wb.bundle(id)!.attachments.single.id, a.id);

      final zip = File(p.join(tmp.path, 'out', 'backup.zip'));
      dir.exportAll(f.store, zip);

      final dir2 = DataDirectory(Directory(p.join(tmp.path, 'b')))..ensure();
      final other = Fixture();
      dir2.importBackup(other.store, zip);
      final restored = other.wb.bundle(id)!.attachments.single;
      expect(dir2.fileOf(restored)!.readAsBytesSync(), [1, 2, 3]);

      final notBackup = File(p.join(tmp.path, 'x.zip'))
        ..writeAsStringSync('不是 zip');
      expect(
        () => dir2.importBackup(other.store, notBackup),
        throwsA(isA<StoreException>()),
      );
    });

    test('数据库文件可以关闭后重新打开', () {
      final tmp = Directory.systemTemp.createTempSync('jujian_test_');
      addTearDown(() => tmp.deleteSync(recursive: true));
      final path = p.join(tmp.path, 'jujian.db');
      final s1 = Store.open(path);
      final id = Workbench(s1).createProject({'name': '持久'}).$1.id;
      s1.close();
      final s2 = Store.open(path);
      expect(Workbench(s2).project(id)!.name, '持久');
      s2.close();
    });
  });
}
