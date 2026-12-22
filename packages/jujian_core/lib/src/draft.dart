/// 房源草稿：各种来源的房源信息进入居见前的统一形态，以及它的规范化。
library;

import 'language.dart';
import 'entities.dart';
import 'enums.dart';
import 'fields.dart';
import 'format.dart';
import 'json_reader.dart';
import 'normalize.dart';

const _textLimit = 200;
const _longTextLimit = 5000;
const _rawTextLimit = 100000;

/// 规范化之后的房源草稿。各部分的字段名与数据模型一致，未知的字段不出现。
class ListingDraft {
  ListingDraft({
    required this.listing,
    required this.lease,
    this.community,
    this.source,
    this.images = const [],
    List<String>? warnings,
  }) : warnings = warnings ?? [];

  /// 房源自身的字段。
  final Map<String, Object?> listing;

  /// 租赁条款的字段。
  final Map<String, Object?> lease;

  /// 小区的描述，至少有 `name`。
  final Map<String, Object?>? community;

  /// 来源：`platform`、`url`、`platform_item_id`、`captured_at`、
  /// `published_at`、`raw_text`、`raw_payload`。
  final Map<String, Object?>? source;

  /// 图片的网址，只留 http 和 https 的。
  final List<String> images;

  /// 规范化时没能识别而留空的内容。
  final List<String> warnings;

  String get title => listing['title'] as String;

  /// 写成标准交换格式里的一条。
  Map<String, Object?> toExchange() => {
    ...listing,
    if (community != null) 'community': community,
    if (lease.isNotEmpty) 'lease': lease,
    if (source != null) 'source': source,
    if (images.isNotEmpty) 'images': images,
  };
}

const _communityText = {
  'name',
  'city_code',
  'district_code',
  'district_name',
  'business_area',
  'address',
  'property_company',
};

const _sourceText = {'platform', 'url', 'platform_item_id'};

/// 一套草稿最多带多少张图片。
const draftImageLimit = 40;

/// 可以当作图片网址的写法：http 或 https，带主机名。
String? cleanImageUrl(Object? value) {
  if (value is! String) return null;
  final text = value.trim();
  if (text.isEmpty || text.length > 2000) return null;
  final uri = Uri.tryParse(text);
  if (uri == null || uri.host.isEmpty) return null;
  if (uri.scheme != 'http' && uri.scheme != 'https') return null;
  return uri.toString();
}

const _trueWords = {'true', '是', '有', '可以', '能', 'yes', 'y', '1'};
const _falseWords = {'false', '否', '无', '没有', '不可以', '不能', 'no', 'n', '0'};

final _listSeparator = RegExp(r'[;；,，、\n]');

List<String>? _stringList(Object value) {
  if (value is String) {
    return [
      for (final p in value.split(_listSeparator))
        if (p.trim().isNotEmpty) p.trim(),
    ];
  }
  if (value is List && value.every((e) => e is String)) {
    return [
      for (final e in value.cast<String>())
        if (e.trim().isNotEmpty) e.trim(),
    ];
  }
  return null;
}

/// 把一个取值换成字段要求的写法；无法识别时返回空。
Object? coerceFieldValue(FieldSpec spec, Object value) {
  switch (spec.kind) {
    case FieldKind.text:
      return cleanText(
        value is String ? value : (value is num ? '$value' : null),
        maxLength: _textLimit,
      );
    case FieldKind.longText:
      return cleanText(
        value is String ? value : null,
        maxLength: _longTextLimit,
      );
    case FieldKind.integer:
    case FieldKind.money:
      int? n;
      if (value is int) {
        n = value;
      } else if (value is double && value == value.roundToDouble()) {
        n = value.toInt();
      } else if (value is String) {
        n = spec.key == 'pay_cycle_months' ? parsePayCycle(value) : null;
        n ??= parseSmallNumber(value);
      }
      if (n == null) return null;
      if (n < 0 && spec.key != 'floor') return null;
      if (spec.key == 'condition_rating' && (n < 1 || n > 5)) return null;
      return n;
    case FieldKind.decimal:
      final d = value is num
          ? value.toDouble()
          : (value is String
                ? double.tryParse(toHalfWidth(value.trim()))
                : null);
      return d == null || d < 0 ? null : d;
    case FieldKind.yesNo:
      if (value is bool) return value;
      if (value is String) {
        final t = value.trim().toLowerCase();
        if (_trueWords.contains(t)) return true;
        if (_falseWords.contains(t)) return false;
      }
      return null;
    case FieldKind.date:
      if (value is! String) return null;
      final t = toHalfWidth(value.trim()).replaceAll('/', '-');
      final m = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})$').firstMatch(t);
      if (m == null) return null;
      final iso =
          '${m.group(1)}-${m.group(2)!.padLeft(2, '0')}-'
          '${m.group(3)!.padLeft(2, '0')}';
      return isIsoDate(iso) ? iso : null;
    case FieldKind.coded:
      return value is String ? lookupCoded(spec.values!, value)?.code : null;
    case FieldKind.codedSet:
      final list = _stringList(value);
      if (list == null) return null;
      final codes = <String>{};
      for (final item in list) {
        final v = lookupCoded(spec.values!, item);
        if (v == null) return null;
        codes.add(v.code);
      }
      return [
        for (final v in spec.values!)
          if (codes.contains(v.code)) v.code,
      ];
    case FieldKind.tags:
      final list = _stringList(value);
      return list == null
          ? null
          : [for (final t in list.toSet()) cleanText(t, maxLength: 30)!];
    case FieldKind.otherItems:
      if (value is! List) return null;
      try {
        return [
          for (final i in value)
            OtherFeeItem.fromJson((i as Map).cast<String, Object?>()).toJson(),
        ];
      } on Object {
        return null;
      }
  }
}

String _show(Object? v) {
  final s = '$v';
  return s.length <= 40 ? s : '${s.substring(0, 40)}…';
}

/// 把一条标准交换格式的房源规范化成草稿。
ListingDraft normalizeDraft(Map<String, Object?> raw) {
  final warnings = <String>[];
  final listing = <String, Object?>{};
  final lease = <String, Object?>{};
  Map<String, Object?>? community;
  Map<String, Object?>? source;
  final images = <String>[];

  void field(String key, Object? value, EntityType owner) {
    if (value == null || (value is String && value.trim().isEmpty)) return;
    final spec = fieldSpec(key);
    if (spec == null || spec.owner != owner) {
      warnings.add(tr('不认识的字段 $key，已忽略', 'Unknown field $key was ignored'));
      return;
    }
    final v = coerceFieldValue(spec, value);
    if (v == null) {
      warnings.add(
        tr(
          '${spec.label}的内容“${_show(value)}”无法识别，已留空',
          '“${_show(value)}” is not a valid ${spec.label}; left blank',
        ),
      );
      return;
    }
    (owner == EntityType.lease ? lease : listing)[key] = v;
  }

  Map<String, Object?>? object(String key, Object? value) {
    if (value == null) return null;
    if (value is Map) return value.cast<String, Object?>();
    warnings.add(
      tr('$key 应为一组字段，已忽略', '$key should be a group of fields; ignored'),
    );
    return null;
  }

  double? coordinate(Object? v) => v is num ? v.toDouble() : null;

  for (final e in raw.entries) {
    switch (e.key) {
      case 'lease':
        final m = object('lease', e.value);
        for (final le in (m ?? const <String, Object?>{}).entries) {
          field(le.key, le.value, EntityType.lease);
        }
      case 'community':
        final m = e.value is String
            ? <String, Object?>{'name': e.value}
            : object('community', e.value);
        if (m == null) break;
        final c = <String, Object?>{};
        for (final ce in m.entries) {
          final v = ce.value;
          if (v == null) continue;
          if (_communityText.contains(ce.key)) {
            final t = cleanText(v is String ? v : '$v');
            if (t != null) c[ce.key] = t;
          } else if (ce.key == 'lng' || ce.key == 'lat') {
            final d = coordinate(v);
            if (d != null) c[ce.key] = d;
          } else if (ce.key == 'build_year' && v is int) {
            c[ce.key] = v;
          } else if (ce.key == 'heating' && v is String) {
            final h = lookupCoded(Heating.values, v);
            if (h != null) c[ce.key] = h.code;
          } else {
            warnings.add(
              tr(
                '小区的字段 ${ce.key} 无法识别，已忽略',
                'Unknown community field ${ce.key} was ignored',
              ),
            );
          }
        }
        if (c['name'] != null) community = c;
      case 'source':
        final m = object('source', e.value);
        if (m == null) break;
        final s = <String, Object?>{};
        for (final se in m.entries) {
          final v = se.value;
          if (v == null) continue;
          if (_sourceText.contains(se.key)) {
            final t = cleanText(v is String ? v : '$v', maxLength: 2000);
            if (t != null) s[se.key] = t;
          } else if (se.key == 'raw_text' && v is String) {
            final t = cleanText(v, maxLength: _rawTextLimit);
            if (t != null) s[se.key] = t;
          } else if ((se.key == 'captured_at' || se.key == 'published_at') &&
              v is String &&
              DateTime.tryParse(v) != null) {
            s[se.key] = DateTime.parse(v).toUtc().toIso8601String();
          } else if (se.key == 'raw_payload') {
            s[se.key] = v;
          } else {
            warnings.add(
              tr(
                '来源的字段 ${se.key} 无法识别，已忽略',
                'Unknown source field ${se.key} was ignored',
              ),
            );
          }
        }
        if (s.isNotEmpty) source = s;
      case 'images':
        final v = e.value;
        final list = v is String
            ? v.split(RegExp(r'\s+'))
            : (v is List ? v : null);
        if (list == null) {
          warnings.add(
            tr(
              'images 应为一组图片网址，已忽略',
              'images should be a list of image links; ignored',
            ),
          );
          break;
        }
        var dropped = 0;
        for (final item in list) {
          if (item is String && item.trim().isEmpty) continue;
          final url = cleanImageUrl(item);
          if (url == null) {
            dropped++;
          } else if (!images.contains(url) && images.length < draftImageLimit) {
            images.add(url);
          }
        }
        if (dropped > 0) {
          warnings.add(
            tr(
              '有 $dropped 个图片网址无法识别，已忽略',
              '$dropped image links could not be read and were ignored',
            ),
          );
        }
      case 'lng' || 'lat':
        final d = coordinate(e.value);
        if (d != null) listing[e.key] = d;
      default:
        field(e.key, e.value, EntityType.listing);
    }
  }

  if (listing['title'] == null) {
    final parts = [
      if (community != null) community['name'] as String,
      if (listing['bedrooms'] != null)
        tr('${listing['bedrooms']} 室', '${listing['bedrooms']} bed'),
    ];
    listing['title'] = parts.isEmpty
        ? tr('未命名房源', 'Untitled listing')
        : parts.join(' ');
  }

  return ListingDraft(
    listing: listing,
    lease: lease,
    community: community,
    source: source,
    images: images,
    warnings: warnings,
  );
}
