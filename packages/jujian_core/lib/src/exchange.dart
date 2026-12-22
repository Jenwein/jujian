/// 标准交换格式：JSON 和 CSV 文件的读取和生成。
library;

import 'language.dart';

import 'dart:convert';

import 'bundle.dart';
import 'draft.dart';
import 'entities.dart';
import 'fields.dart';

/// 当前的交换格式版本。
const exchangeFormatVersion = 1;

/// 读取标准交换格式的 JSON 文件，返回规范化后的草稿。
List<ListingDraft> parseExchangeJson(String text) {
  final Object? root;
  try {
    root = jsonDecode(text.startsWith('\uFEFF') ? text.substring(1) : text);
  } on FormatException {
    throw FormatException(tr('文件不是合法的 JSON', 'The file is not valid JSON'));
  }
  if (root is! Map || root['jujian_format'] == null) {
    throw FormatException(
      tr(
        '文件不是居见的标准交换格式（缺少 jujian_format）',
        'This is not a Jujian exchange file (jujian_format is missing)',
      ),
    );
  }
  if (root['jujian_format'] != exchangeFormatVersion) {
    throw FormatException(
      tr(
        '不支持的格式版本：${root['jujian_format']}',
        'Unsupported format version: ${root['jujian_format']}',
      ),
    );
  }
  final listings = root['listings'];
  if (listings is! List) {
    throw FormatException(
      tr('文件里没有 listings 列表', 'The file has no listings array'),
    );
  }
  return [
    for (final l in listings)
      if (l is Map)
        normalizeDraft(l.cast<String, Object?>())
      else
        throw FormatException(
          tr(
            'listings 里的每一项应为一组字段',
            'Every item in listings should be a group of fields',
          ),
        ),
  ];
}

/// 把 CSV 文本拆成行和单元格，支持双引号包裹和引号转义。
List<List<String>> parseCsv(String text) {
  final src = text.startsWith('\uFEFF') ? text.substring(1) : text;
  final rows = <List<String>>[];
  var row = <String>[];
  final cell = StringBuffer();
  var quoted = false;
  var i = 0;
  void endCell() {
    row.add(cell.toString());
    cell.clear();
  }

  void endRow() {
    endCell();
    if (row.any((c) => c.trim().isNotEmpty)) rows.add(row);
    row = <String>[];
  }

  while (i < src.length) {
    final ch = src[i];
    if (quoted) {
      if (ch == '"') {
        if (i + 1 < src.length && src[i + 1] == '"') {
          cell.write('"');
          i++;
        } else {
          quoted = false;
        }
      } else {
        cell.write(ch);
      }
    } else if (ch == '"' && cell.isEmpty) {
      quoted = true;
    } else if (ch == ',') {
      endCell();
    } else if (ch == '\n') {
      endRow();
    } else if (ch != '\r') {
      cell.write(ch);
    }
    i++;
  }
  if (cell.isNotEmpty || row.isNotEmpty) endRow();
  return rows;
}

/// 读取标准交换格式的 CSV 文件：第一行是字段名，
/// 租赁条款、小区和来源的字段写成 `lease.monthly_rent` 这样的形式。
List<ListingDraft> parseExchangeCsv(String text) {
  final rows = parseCsv(text);
  if (rows.isEmpty) throw FormatException(tr('文件是空的', 'The file is empty'));
  final header = [for (final h in rows.first) h.trim()];
  final drafts = <ListingDraft>[];
  for (final row in rows.skip(1)) {
    final raw = <String, Object?>{};
    for (var i = 0; i < header.length && i < row.length; i++) {
      final key = header[i];
      final cell = row[i].trim();
      if (key.isEmpty || cell.isEmpty) continue;
      final dot = key.indexOf('.');
      if (dot < 0) {
        raw[key] = _csvValue(key, cell);
      } else {
        final group = key.substring(0, dot);
        final sub = key.substring(dot + 1);
        final map = raw.putIfAbsent(
          group,
          () => <String, Object?>{},
        ) as Map<String, Object?>;
        map[sub] = _csvValue(sub, cell);
      }
    }
    drafts.add(normalizeDraft(raw));
  }
  return drafts;
}

Object? _csvValue(String key, String cell) {
  final spec = fieldSpec(key);
  if (spec?.kind == FieldKind.otherItems) {
    try {
      return jsonDecode(cell);
    } on FormatException {
      return cell;
    }
  }
  if (key == 'lng' || key == 'lat' || key == 'build_year') {
    return num.tryParse(cell) ?? cell;
  }
  return cell;
}

Map<String, Object?> _withoutNulls(Map<String, Object?> map) => {
  for (final e in map.entries)
    if (e.value != null) e.key: e.value,
};

/// 把一套房源写成标准交换格式里的一条。来源取最新的一条来源记录。
Map<String, Object?> exportListing(ListingBundle bundle) {
  final listing = bundle.listing.toJson();
  final lease = bundle.lease.toJson();
  final out = <String, Object?>{};
  for (final f in listingFields) {
    if (f.owner != EntityType.listing) continue;
    final v = listing[f.key];
    if (v == null || (v is List && v.isEmpty && f.kind == FieldKind.tags)) {
      continue;
    }
    out[f.key] = v;
  }
  if (bundle.listing.lng != null) out['lng'] = bundle.listing.lng;
  if (bundle.listing.lat != null) out['lat'] = bundle.listing.lat;
  final c = bundle.community;
  if (c != null) {
    out['community'] = _withoutNulls({
      'name': c.name,
      'city_code': c.cityCode,
      'district_code': c.districtCode,
      'district_name': c.districtName,
      'business_area': c.businessArea,
      'address': c.address,
      'lng': c.lng,
      'lat': c.lat,
      'build_year': c.buildYear,
      'property_company': c.propertyCompany,
      'heating': c.heating?.code,
    });
  }
  final leaseOut = <String, Object?>{
    for (final f in listingFields)
      if (f.owner == EntityType.lease && lease[f.key] != null)
        f.key: lease[f.key],
  };
  if (leaseOut.isNotEmpty) out['lease'] = leaseOut;
  final sources = [
    for (final s in bundle.sources)
      if (!s.isDeleted) s,
  ]..sort((a, b) => b.capturedAt.compareTo(a.capturedAt));
  if (sources.isNotEmpty) {
    final s = sources.first;
    out['source'] = _withoutNulls({
      'platform': s.platform,
      'url': s.url,
      'platform_item_id': s.platformItemId,
      'captured_at': s.capturedAt.toUtc().toIso8601String(),
      'published_at': s.publishedAt?.toUtc().toIso8601String(),
      'raw_text': s.rawText,
    });
  }
  final images = {
    for (final a in bundle.images)
      if (a.sourceUrl != null) a.sourceUrl!,
  };
  if (images.isNotEmpty) out['images'] = images.toList();
  return out;
}

/// 生成标准交换格式的 JSON 文件内容。
String encodeExchangeJson(Iterable<ListingBundle> bundles) =>
    const JsonEncoder.withIndent('  ').convert({
      'jujian_format': exchangeFormatVersion,
      'listings': [for (final b in bundles) exportListing(b)],
    });

const _csvCommunity = ['name', 'district_name', 'business_area', 'address'];
const _csvSource = ['platform', 'url', 'captured_at', 'raw_text'];

String _csvCell(Object? value, FieldSpec? spec) {
  if (value == null) return '';
  final String text;
  if (spec?.kind == FieldKind.otherItems) {
    text = jsonEncode(value);
  } else if (value is List) {
    text = value.join(';');
  } else {
    text = '$value';
  }
  return RegExp(r'[",\n\r]').hasMatch(text)
      ? '"${text.replaceAll('"', '""')}"'
      : text;
}

/// 生成标准交换格式的 CSV 文件内容。
String encodeExchangeCsv(Iterable<ListingBundle> bundles) {
  final own = [
    for (final f in listingFields)
      if (f.owner == EntityType.listing) f,
  ];
  final lease = [
    for (final f in listingFields)
      if (f.owner == EntityType.lease) f,
  ];
  final lines = <String>[
    [
      for (final f in own) f.key,
      for (final k in _csvCommunity) 'community.$k',
      for (final f in lease) 'lease.${f.key}',
      for (final k in _csvSource) 'source.$k',
    ].join(','),
  ];
  for (final b in bundles) {
    final e = exportListing(b);
    final c = (e['community'] as Map<String, Object?>?) ?? const {};
    final l = (e['lease'] as Map<String, Object?>?) ?? const {};
    final s = (e['source'] as Map<String, Object?>?) ?? const {};
    lines.add(
      [
        for (final f in own) _csvCell(e[f.key], f),
        for (final k in _csvCommunity) _csvCell(c[k], null),
        for (final f in lease) _csvCell(l[f.key], f),
        for (final k in _csvSource) _csvCell(s[k], null),
      ].join(','),
    );
  }
  return '${lines.join('\r\n')}\r\n';
}
