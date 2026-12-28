/// 数据库的表结构和版本迁移。表与数据模型里的实体一一对应。
library;

import 'dart:convert';

import 'package:jujian_core/jujian_core.dart';
import 'package:sqlite3/sqlite3.dart';

/// 列在数据库里的存法。
enum Col {
  text('TEXT'),
  integer('INTEGER'),
  real('REAL'),
  boolean('INTEGER'),
  json('TEXT');

  const Col(this.sqlType);
  final String sqlType;
}

const _t = Col.text;
const _i = Col.integer;
const _r = Col.real;
const _b = Col.boolean;
const _j = Col.json;

/// 每种实体自身字段对应的列。共有的 `id`、`created_at`、`updated_at`、
/// `deleted_at` 不在这里列出。
const Map<EntityType, Map<String, Col>> entityColumns = {
  EntityType.project: {
    'name': _t,
    'city_code': _t,
    'city_name': _t,
    'move_in_earliest': _t,
    'move_in_latest': _t,
    'budget_max': _i,
    'lease_months': _i,
    'usage_defaults': _j,
    'status': _t,
    'notes': _t,
  },
  EntityType.resident: {'project_id': _t, 'name': _t, 'destinations': _j},
  EntityType.criterion: {
    'resident_id': _t,
    'kind': _t,
    'field_key': _t,
    'op': _t,
    'value': _j,
    'weight': _i,
  },
  EntityType.community: {
    'name': _t,
    'aliases': _j,
    'city_code': _t,
    'district_code': _t,
    'district_name': _t,
    'business_area': _t,
    'address': _t,
    'lng': _r,
    'lat': _r,
    'build_year': _i,
    'property_company': _t,
    'heating': _t,
    'user_rating': _i,
    'notes': _t,
  },
  EntityType.listing: {
    'project_id': _t,
    'title': _t,
    'rental_type': _t,
    'landlord_type': _t,
    'status': _t,
    'reject_reason': _t,
    'availability': _t,
    'availability_checked_at': _t,
    'community_id': _t,
    'building': _t,
    'unit': _t,
    'room_no': _t,
    'address_text': _t,
    'lng': _r,
    'lat': _r,
    'subway_station': _t,
    'subway_walk_minutes': _i,
    'bedrooms': _i,
    'living_rooms': _i,
    'bathrooms': _i,
    'area_sqm': _r,
    'room_area_sqm': _r,
    'room_kind': _t,
    'private_bathroom': _b,
    'private_balcony': _b,
    'floor': _i,
    'total_floors': _i,
    'elevator': _b,
    'orientation': _t,
    'decoration': _t,
    'facilities': _j,
    'roommate_count': _i,
    'bathroom_share_count': _i,
    'roommate_notes': _t,
    'condition_rating': _i,
    'tags': _j,
    'notes': _t,
  },
  EntityType.lease: {
    'listing_id': _t,
    'available_from': _t,
    'min_lease_months': _i,
    'pets_allowed': _b,
    'residence_permit': _b,
    'monthly_rent': _i,
    'deposit_amount': _i,
    'pay_cycle_months': _i,
    'agent_fee': _i,
    'service_fee_monthly': _i,
    'property_fee_monthly': _i,
    'heating_fee_yearly': _i,
    'internet_fee_monthly': _i,
    'utility_type': _t,
    'electricity_price': _i,
    'water_price': _i,
    'gas_price': _i,
    'other_items': _j,
  },
  EntityType.fieldClaim: {
    'listing_id': _t,
    'field_key': _t,
    'value': _j,
    'origin': _t,
    'source_record_id': _t,
    'viewing_id': _t,
    'stated_by': _t,
    'stated_at': _t,
    'verified': _b,
  },
  EntityType.sourceRecord: {
    'listing_id': _t,
    'origin': _t,
    'data_source_id': _t,
    'platform': _t,
    'url': _t,
    'platform_item_id': _t,
    'captured_at': _t,
    'published_at': _t,
    'raw_text': _t,
    'raw_payload': _j,
    'normalized': _j,
    'publisher_contact_id': _t,
  },
  EntityType.contact: {
    'name': _t,
    'role': _t,
    'phone': _t,
    'wechat': _t,
    'company': _t,
    'platform_account': _t,
    'notes': _t,
  },
  EntityType.listingContact: {'listing_id': _t, 'contact_id': _t},
  EntityType.viewing: {
    'listing_id': _t,
    'scheduled_at': _t,
    'visited_at': _t,
    'mode': _t,
    'contact_id': _t,
    'notes': _t,
  },
  EntityType.riskCheck: {
    'listing_id': _t,
    'item_key': _t,
    'state': _t,
    'note': _t,
  },
  EntityType.commuteResult: {
    'listing_id': _t,
    'resident_id': _t,
    'destination_index': _i,
    'mode': _t,
    'minutes': _i,
    'distance_m': _i,
    'origin': _t,
    'computed_at': _t,
  },
  EntityType.attachment: {
    'owner_entity': _t,
    'owner_id': _t,
    'path': _t,
    'content_hash': _t,
    'media_type': _t,
    'original_name': _t,
    'perceptual_hash': _t,
    'source_url': _t,
    'caption': _t,
    'room': _t,
    'is_cover': _b,
  },
  EntityType.distinctPair: {'listing_a_id': _t, 'listing_b_id': _t},
};

const _indexes = <String, List<String>>{
  'resident': ['project_id'],
  'criterion': ['resident_id'],
  'listing': ['project_id', 'community_id'],
  'lease': ['listing_id'],
  'field_claim': ['listing_id'],
  'source_record': ['listing_id'],
  'listing_contact': ['listing_id', 'contact_id'],
  'viewing': ['listing_id'],
  'risk_check': ['listing_id'],
  'commute_result': ['listing_id'],
  'attachment': ['owner_id'],
  'change_log': ['batch_id', 'listing_id', 'project_id', 'entity_id'],
};

void _v1(Database db) {
  for (final e in entityColumns.entries) {
    final cols = [
      'id TEXT PRIMARY KEY NOT NULL',
      'created_at TEXT NOT NULL',
      'updated_at TEXT NOT NULL',
      'deleted_at TEXT',
      for (final c in e.value.entries) '${c.key} ${c.value.sqlType}',
    ];
    db.execute('CREATE TABLE ${e.key.code} (${cols.join(', ')})');
  }
  db.execute('''
    CREATE TABLE change_log (
      id TEXT PRIMARY KEY NOT NULL,
      entity TEXT NOT NULL,
      entity_id TEXT NOT NULL,
      field TEXT NOT NULL,
      old_value TEXT,
      new_value TEXT,
      actor TEXT NOT NULL,
      batch_id TEXT NOT NULL,
      at TEXT NOT NULL,
      undo_of TEXT,
      project_id TEXT,
      listing_id TEXT
    )''');
  for (final t in _indexes.entries) {
    for (final c in t.value) {
      db.execute('CREATE INDEX ${t.key}_$c ON ${t.key} ($c)');
    }
  }
}

/// 版本 1 建表时附件表有的列。
const _v1AttachmentColumns = {
  'owner_entity',
  'owner_id',
  'path',
  'content_hash',
  'media_type',
  'original_name',
};

/// 附件表补上建表之后新增的列。
void _addAttachmentColumns(Database db) {
  final have = {
    for (final row in db.select('PRAGMA table_info(attachment)'))
      row['name'] as String,
  };
  for (final c in entityColumns[EntityType.attachment]!.entries) {
    if (_v1AttachmentColumns.contains(c.key) || have.contains(c.key)) continue;
    db.execute('ALTER TABLE attachment ADD COLUMN ${c.key} ${c.value.sqlType}');
  }
}

/// 按顺序排列的迁移；第 n 项把数据库从版本 n 升到 n+1。
const List<void Function(Database db)> migrations = [
  _v1,
  _addAttachmentColumns,
  _addAttachmentColumns,
];

/// 当前的数据库版本。
int get schemaVersion => migrations.length;

/// 把数据库升级到当前版本。数据库比应用新时报错。
void migrate(Database db) {
  final current = db.select('PRAGMA user_version').first.values.first as int;
  if (current > schemaVersion) {
    throw StateError(
      tr(
        '数据库的版本（$current）比应用支持的版本（$schemaVersion）新',
        'The database version ($current) is newer than the app supports ($schemaVersion)',
      ),
    );
  }
  for (var v = current; v < schemaVersion; v++) {
    db.execute('BEGIN');
    try {
      migrations[v](db);
      db.execute('PRAGMA user_version = ${v + 1}');
      db.execute('COMMIT');
    } catch (_) {
      db.execute('ROLLBACK');
      rethrow;
    }
  }
}

/// 把实体 JSON 里的一个取值换成数据库里的存法。
Object? encodeColumn(Col col, Object? value) {
  if (value == null) return null;
  return switch (col) {
    Col.text => value as String,
    Col.integer => value as int,
    Col.real => (value as num).toDouble(),
    Col.boolean => (value as bool) ? 1 : 0,
    Col.json => jsonEncode(value),
  };
}

/// 把数据库里的一个取值换回实体 JSON 里的写法。
Object? decodeColumn(Col col, Object? value) {
  if (value == null) return null;
  return switch (col) {
    Col.text || Col.integer || Col.real => value,
    Col.boolean => value == 1,
    Col.json => jsonDecode(value as String),
  };
}

const _metaColumns = {
  'id': Col.text,
  'created_at': Col.text,
  'updated_at': Col.text,
  'deleted_at': Col.text,
};

/// 一种实体的全部列，含共有的四列。
Map<String, Col> allColumns(EntityType type) => {
  ..._metaColumns,
  ...entityColumns[type]!,
};

/// 把数据库的一行换成实体。
Entity decodeRow(EntityType type, Row row) => type.decode({
  for (final c in allColumns(type).entries)
    c.key: decodeColumn(c.value, row[c.key]),
});
