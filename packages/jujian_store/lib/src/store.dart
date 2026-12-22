/// 数据库的读取，以及唯一的写入入口、修改历史和撤销。
library;

import 'dart:async';
import 'dart:convert';

import 'package:jujian_core/jujian_core.dart';
import 'package:sqlite3/sqlite3.dart';

import 'schema.dart';

/// 写入不被允许时抛出，例如修改不存在的记录或改动来源记录的内容。
class StoreException implements Exception {
  StoreException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// 修改历史里的一个批次。
class ChangeBatch {
  const ChangeBatch({
    required this.batchId,
    required this.actor,
    required this.at,
    required this.entries,
    this.listingIds = const [],
    this.undoOf,
    this.undoneBy,
  });

  final String batchId;
  final String actor;
  final DateTime at;
  final List<ChangeLogEntry> entries;

  /// 这一批改到的房源，按写入顺序，不重复。
  final List<String> listingIds;

  /// 这一批是对哪个批次的撤销。
  final String? undoOf;

  /// 撤销了这一批的批次；没被撤销时为空。
  final String? undoneBy;

  bool get isUndo => undoOf != null;
  bool get canUndo => undoneBy == null && entries.isNotEmpty;
}

/// 来源记录写入后只允许改这些字段：合并时换到另一套房源名下，以及删除标记。
const _sourceRecordMutable = {'listing_id', 'deleted_at'};

class Store {
  Store._(this._db, this._clock, IdGenerator? ids)
    : ids = ids ?? IdGenerator(clock: _clock);

  /// 打开文件里的数据库，不存在时新建，并升级到当前版本。
  factory Store.open(String path, {DateTime Function()? clock}) {
    final db = sqlite3.open(path);
    db.execute('PRAGMA foreign_keys = OFF');
    db.execute('PRAGMA journal_mode = WAL');
    migrate(db);
    return Store._(db, clock ?? DateTime.now, null);
  }

  /// 内存里的数据库，用于测试。
  factory Store.memory({DateTime Function()? clock, IdGenerator? ids}) {
    final db = sqlite3.openInMemory();
    migrate(db);
    return Store._(db, clock ?? DateTime.now, ids);
  }

  final Database _db;
  final DateTime Function() _clock;
  final IdGenerator ids;
  final _changes = StreamController<void>.broadcast();
  _Batch? _open;

  /// 每次写入提交后发出一个事件。
  Stream<void> get changes => _changes.stream;

  DateTime now() => _clock().toUtc();

  void close() {
    _changes.close();
    _db.close();
  }

  // ---- 读取 ----

  Entity? find(EntityType type, String id, {bool includeDeleted = false}) {
    final rows = _db.select('SELECT * FROM ${type.code} WHERE id = ?', [id]);
    if (rows.isEmpty) return null;
    final e = decodeRow(type, rows.first);
    return e.isDeleted && !includeDeleted ? null : e;
  }

  T? get<T extends Entity>(
    EntityType type,
    String id, {
    bool includeDeleted = false,
  }) => find(type, id, includeDeleted: includeDeleted) as T?;

  /// 按列的取值查询；[where] 里取值为列表时表示“属于其中之一”。
  List<T> query<T extends Entity>(
    EntityType type, {
    Map<String, Object?> where = const {},
    bool includeDeleted = false,
    String orderBy = 'id',
  }) {
    final cols = allColumns(type);
    final clauses = <String>[if (!includeDeleted) 'deleted_at IS NULL'];
    final args = <Object?>[];
    for (final w in where.entries) {
      final col = cols[w.key];
      if (col == null) {
        throw ArgumentError(
          tr(
            '${type.code} 没有列 ${w.key}',
            '${type.code} has no column ${w.key}',
          ),
        );
      }
      final v = w.value;
      if (v == null) {
        clauses.add('${w.key} IS NULL');
      } else if (v is List) {
        if (v.isEmpty) return const [];
        clauses.add('${w.key} IN (${List.filled(v.length, '?').join(',')})');
        args.addAll(v.map((x) => encodeColumn(col, x)));
      } else {
        clauses.add('${w.key} = ?');
        args.add(encodeColumn(col, v));
      }
    }
    final sql =
        'SELECT * FROM ${type.code}'
        '${clauses.isEmpty ? '' : ' WHERE ${clauses.join(' AND ')}'}'
        ' ORDER BY $orderBy';
    return [for (final row in _db.select(sql, args)) decodeRow(type, row) as T];
  }

  // ---- 写入 ----

  /// 唯一的写入入口。[body] 里的全部修改在一个事务里完成，记入修改历史，
  /// 共用一个批次号；[body] 抛出异常时全部回滚。返回 [body] 的结果和批次号。
  ///
  /// 已经在一次写入里时，[body] 并入外层的批次。
  (T, String) write<T>(
    String actor,
    T Function(WriteBatch batch) body, {
    String? undoOf,
  }) {
    final outer = _open;
    if (outer != null) return (body(WriteBatch._(this, outer)), outer.id);
    final batch = _Batch(ids.next(), actor, now(), undoOf);
    _open = batch;
    _db.execute('BEGIN IMMEDIATE');
    try {
      final result = body(WriteBatch._(this, batch));
      _db.execute('COMMIT');
      _open = null;
      if (batch.count > 0) _changes.add(null);
      return (result, batch.id);
    } catch (_) {
      _db.execute('ROLLBACK');
      _open = null;
      rethrow;
    }
  }

  (String?, String?) _scope(EntityType type, Map<String, Object?> json) {
    String? projectOfListing(String? listingId) => listingId == null
        ? null
        : get<Listing>(
            EntityType.listing,
            listingId,
            includeDeleted: true,
          )?.projectId;
    switch (type) {
      case EntityType.project:
        return (json['id'] as String, null);
      case EntityType.resident:
        return (json['project_id'] as String?, null);
      case EntityType.criterion:
        final r = get<Resident>(
          EntityType.resident,
          json['resident_id'] as String,
          includeDeleted: true,
        );
        return (r?.projectId, null);
      case EntityType.listing:
        return (json['project_id'] as String?, json['id'] as String);
      case EntityType.attachment:
        final ownerType = EntityType.byCode(json['owner_entity'] as String);
        final owner = find(
          ownerType,
          json['owner_id'] as String,
          includeDeleted: true,
        );
        final listingId = ownerType == EntityType.listing
            ? owner?.id
            : owner?.toJson()['listing_id'] as String?;
        return (projectOfListing(listingId), listingId);
      case EntityType.distinctPair:
        final listingId = json['listing_a_id'] as String?;
        return (projectOfListing(listingId), listingId);
      case EntityType.community:
      case EntityType.contact:
        return (null, null);
      default:
        final listingId = json['listing_id'] as String?;
        return (projectOfListing(listingId), listingId);
    }
  }

  void _log(
    _Batch batch,
    EntityType type,
    Map<String, Object?> json,
    String field,
    Object? oldValue,
    Object? newValue,
  ) {
    final (projectId, listingId) = _scope(type, json);
    _db.execute(
      'INSERT INTO change_log (id, entity, entity_id, field, old_value, '
      'new_value, actor, batch_id, at, undo_of, project_id, listing_id) '
      'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
      [
        ids.next(),
        type.code,
        json['id'],
        field,
        oldValue == null ? null : jsonEncode(oldValue),
        newValue == null ? null : jsonEncode(newValue),
        batch.actor,
        batch.id,
        timeToJson(batch.at),
        batch.undoOf,
        projectId,
        listingId,
      ],
    );
    batch.count++;
  }

  Entity _create(_Batch batch, EntityType type, Map<String, Object?> fields) {
    final at = timeToJson(batch.at);
    final entity = type.decode({
      ...fields,
      'id': fields['id'] ?? ids.next(),
      'created_at': at,
      'updated_at': at,
      'deleted_at': null,
    });
    final json = entity.toJson();
    final cols = allColumns(type);
    _db.execute(
      'INSERT INTO ${type.code} (${cols.keys.join(', ')}) '
      'VALUES (${List.filled(cols.length, '?').join(', ')})',
      [for (final c in cols.entries) encodeColumn(c.value, json[c.key])],
    );
    _log(batch, type, json, ChangeLogEntry.createdField, null, json);
    return entity;
  }

  Entity _update(
    _Batch batch,
    EntityType type,
    String id,
    Map<String, Object?> patch,
  ) {
    final current = find(type, id, includeDeleted: true);
    if (current == null) {
      throw StoreException(
        tr(
          '找不到要修改的${type.label}：$id',
          'Could not find the ${type.label.toLowerCase()} to change: $id',
        ),
      );
    }
    final before = current.toJson();
    final cols = entityColumns[type]!;
    final changed = <String, Object?>{};
    for (final p in patch.entries) {
      if (p.key != 'deleted_at' && !cols.containsKey(p.key)) {
        throw StoreException(
          tr(
            '${type.label}没有字段 ${p.key}',
            '${type.label} has no field ${p.key}',
          ),
        );
      }
      if (type == EntityType.sourceRecord &&
          !_sourceRecordMutable.contains(p.key)) {
        throw StoreException(
          tr('来源记录写入后不能修改', 'Source records cannot be changed once saved'),
        );
      }
      changed[p.key] = p.value;
    }
    // 先按实体的规则校验并规整，再和原值比较。
    final after = type.decode({
      ...before,
      ...changed,
      'updated_at': timeToJson(batch.at),
    }).toJson();
    final all = allColumns(type);
    final diff = [
      for (final k in changed.keys)
        if (jsonEncode(before[k]) != jsonEncode(after[k])) k,
    ];
    if (diff.isEmpty) return current;
    _db.execute(
      'UPDATE ${type.code} SET '
      '${[...diff, 'updated_at'].map((k) => '$k = ?').join(', ')} WHERE id = ?',
      [
        for (final k in diff) encodeColumn(all[k]!, after[k]),
        after['updated_at'],
        id,
      ],
    );
    for (final k in diff) {
      _log(batch, type, after, k, before[k], after[k]);
    }
    return type.decode(after);
  }

  // ---- 修改历史 ----

  ChangeLogEntry _entry(Row r) => ChangeLogEntry(
    id: r['id'] as String,
    entity: EntityType.byCode(r['entity'] as String),
    entityId: r['entity_id'] as String,
    field: r['field'] as String,
    oldValue: r['old_value'] == null
        ? null
        : jsonDecode(r['old_value'] as String),
    newValue: r['new_value'] == null
        ? null
        : jsonDecode(r['new_value'] as String),
    actor: r['actor'] as String,
    batchId: r['batch_id'] as String,
    at: DateTime.parse(r['at'] as String),
    undoOf: r['undo_of'] as String?,
  );

  /// 一个批次的全部修改，按写入顺序；批次不存在时返回空。
  ChangeBatch? batch(String batchId) {
    final rows = _db.select(
      'SELECT * FROM change_log WHERE batch_id = ? ORDER BY id',
      [batchId],
    );
    if (rows.isEmpty) return null;
    final entries = [for (final r in rows) _entry(r)];
    final undone = _db.select(
      'SELECT batch_id FROM change_log WHERE undo_of = ? LIMIT 1',
      [batchId],
    );
    return ChangeBatch(
      batchId: batchId,
      actor: entries.first.actor,
      at: entries.first.at,
      entries: entries,
      listingIds: {
        for (final r in rows)
          if (r['listing_id'] != null) r['listing_id'] as String,
      }.toList(),
      undoOf: entries.first.undoOf,
      undoneBy: undone.isEmpty ? null : undone.first['batch_id'] as String,
    );
  }

  /// 按时间从新到旧列出批次。[before] 是上一页最后一个批次号。
  List<ChangeBatch> batches({
    String? projectId,
    String? listingId,
    String? actor,
    String? before,
    int limit = 50,
  }) {
    final clauses = <String>[];
    final args = <Object?>[];
    void add(String column, String? value) {
      if (value == null) return;
      clauses.add('$column = ?');
      args.add(value);
    }

    add('project_id', projectId);
    add('listing_id', listingId);
    add('actor', actor);
    if (before != null) {
      clauses.add('batch_id < ?');
      args.add(before);
    }
    final rows = _db.select(
      'SELECT DISTINCT batch_id FROM change_log'
      '${clauses.isEmpty ? '' : ' WHERE ${clauses.join(' AND ')}'}'
      ' ORDER BY batch_id DESC LIMIT ?',
      [...args, limit],
    );
    return [for (final r in rows) batch(r['batch_id'] as String)!];
  }

  /// 撤销一个批次：把它改过的字段恢复为改动前的值，新建的记录标为删除。
  /// 撤销本身记为一个新批次，返回它的批次号。
  ///
  /// 某个字段在这一批之后又被改过时，该字段保持现状，计入返回的跳过数。
  ({String batchId, int skipped}) undo(
    String batchId, {
    required String actor,
  }) {
    final target = batch(batchId);
    if (target == null) {
      throw StoreException(
        tr('找不到批次 $batchId', 'Could not find change set $batchId'),
      );
    }
    if (target.undoneBy != null) {
      throw StoreException(
        tr('这一批修改已经撤销过了', 'This change set has already been undone'),
      );
    }
    var skipped = 0;
    final (_, id) = write(actor, undoOf: batchId, (b) {
      for (final e in target.entries.reversed) {
        final current = find(e.entity, e.entityId, includeDeleted: true);
        if (current == null) {
          skipped++;
          continue;
        }
        if (e.isCreation) {
          if (!current.isDeleted) b.delete(e.entity, e.entityId);
          continue;
        }
        final now = current.toJson()[e.field];
        if (jsonEncode(now) != jsonEncode(e.newValue)) {
          skipped++;
          continue;
        }
        _update(b._batch, e.entity, e.entityId, {e.field: e.oldValue});
      }
    });
    return (batchId: id, skipped: skipped);
  }

  // ---- 备份 ----

  /// 把全部表的内容导出成一个可以写成 JSON 的对象。
  Map<String, Object?> dump() => {
    'schema_version': schemaVersion,
    'tables': {
      for (final t in EntityType.values)
        t.code: [
          for (final e in query<Entity>(t, includeDeleted: true)) e.toJson(),
        ],
    },
    'change_log': [
      for (final r in _db.select('SELECT * FROM change_log ORDER BY id'))
        Map<String, Object?>.of(r),
    ],
  };

  /// 用 [dump] 导出的内容替换数据库里的全部数据。内容不合法时不做任何改动。
  void restore(Map<String, Object?> data) {
    final version = data['schema_version'];
    if (version is! int || version > schemaVersion) {
      throw StoreException(
        tr(
          '备份来自更新版本的居见，无法导入',
          'The backup was made by a newer version of Jujian and cannot be imported',
        ),
      );
    }
    final tables = data['tables'];
    final log = data['change_log'];
    if (tables is! Map || log is! List) {
      throw StoreException(tr('备份文件的内容不完整', 'The backup file is incomplete'));
    }
    _db.execute('BEGIN IMMEDIATE');
    try {
      for (final t in EntityType.values) {
        _db.execute('DELETE FROM ${t.code}');
        final cols = allColumns(t);
        final stmt = _db.prepare(
          'INSERT INTO ${t.code} (${cols.keys.join(', ')}) '
          'VALUES (${List.filled(cols.length, '?').join(', ')})',
        );
        for (final raw in (tables[t.code] as List? ?? const [])) {
          final json = t.decode((raw as Map).cast<String, Object?>()).toJson();
          stmt.execute([
            for (final c in cols.entries) encodeColumn(c.value, json[c.key]),
          ]);
        }
        stmt.close();
      }
      _db.execute('DELETE FROM change_log');
      const logCols = [
        'id',
        'entity',
        'entity_id',
        'field',
        'old_value',
        'new_value',
        'actor',
        'batch_id',
        'at',
        'undo_of',
        'project_id',
        'listing_id',
      ];
      final stmt = _db.prepare(
        'INSERT INTO change_log (${logCols.join(', ')}) '
        'VALUES (${List.filled(logCols.length, '?').join(', ')})',
      );
      for (final raw in log) {
        final m = (raw as Map).cast<String, Object?>();
        stmt.execute([for (final c in logCols) m[c]]);
      }
      stmt.close();
      _db.execute('COMMIT');
    } on Object catch (e) {
      _db.execute('ROLLBACK');
      if (e is StoreException) rethrow;
      throw StoreException(
        tr('备份文件的内容不合法：$e', 'The backup file is not valid: $e'),
      );
    }
    _changes.add(null);
  }
}

class _Batch {
  _Batch(this.id, this.actor, this.at, this.undoOf);
  final String id;
  final String actor;
  final DateTime at;
  final String? undoOf;
  int count = 0;
}

/// 一次写入里可以做的操作。
class WriteBatch {
  WriteBatch._(this._store, this._batch);

  final Store _store;
  final _Batch _batch;

  String get batchId => _batch.id;
  String get actor => _batch.actor;
  DateTime get at => _batch.at;

  /// 新建一条记录。[fields] 是实体自身的字段，可带 `id`。
  T create<T extends Entity>(EntityType type, Map<String, Object?> fields) =>
      _store._create(_batch, type, fields) as T;

  /// 修改一条记录的若干字段，返回修改后的记录。
  T update<T extends Entity>(
    EntityType type,
    String id,
    Map<String, Object?> patch,
  ) {
    if (patch.containsKey('deleted_at')) {
      throw StoreException(
        tr(
          '删除标记只能通过删除和撤销来改动',
          'The deletion mark can only be changed by deleting and undoing',
        ),
      );
    }
    return _store._update(_batch, type, id, patch) as T;
  }

  /// 把一条记录标为删除。
  void delete(EntityType type, String id) {
    _store._update(_batch, type, id, {'deleted_at': timeToJson(_batch.at)});
  }
}
