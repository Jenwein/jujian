/// 数据源返回内容的校验：房源草稿、搜索条件、搜索结果。
library;

import 'dart:convert';

import 'package:jujian_core/jujian_core.dart';

import 'errors.dart';
import 'source_meta.dart';

/// 一次搜索最多接受多少条结果。
const searchItemLimit = 200;

/// 草稿的 `raw` 写成 JSON 之后的大小上限，字符数。
const rawPayloadLimit = 200000;

/// 一个搜索条件最多带多少个选项，含各级子选项。
const filterOptionLimit = 5000;

/// 平台上一条房源的指代：编号和链接至少有一个。
class SourceRef {
  SourceRef({this.itemId, this.url});

  /// 从脚本或调用方给的内容里读出指代；不合格时返回空。
  static SourceRef? parse(Object? value) {
    if (value is! Map) return null;
    final id = value['itemId'];
    final itemId = cleanText(
      id is String ? id : (id is num ? '$id' : null),
      maxLength: 200,
    );
    final rawUrl = value['url'];
    String? url;
    if (rawUrl is String && rawUrl.trim().length <= 2000) {
      final uri = Uri.tryParse(rawUrl.trim());
      if (uri != null &&
          uri.host.isNotEmpty &&
          (uri.scheme == 'http' || uri.scheme == 'https')) {
        url = uri.toString();
      }
    }
    if (itemId == null && url == null) return null;
    return SourceRef(itemId: itemId, url: url);
  }

  final String? itemId;
  final String? url;

  /// 同一个数据源里用来区分房源的键。
  String get key => itemId ?? url!;

  Map<String, Object?> toJson() => {
    if (itemId != null) 'itemId': itemId,
    if (url != null) 'url': url,
  };
}

/// 数据源返回并通过校验的一条房源草稿。
class SourceDraft {
  SourceDraft({
    required this.ref,
    required this.draft,
    this.publisher,
    required this.dropped,
  });

  final SourceRef ref;

  /// 规范化之后的草稿，来源部分已经填好。
  final ListingDraft draft;

  /// 发布者：`name`、`role`、`company`、`phone`、`wechat`、`platform_account`。
  final Map<String, Object?>? publisher;

  /// 被丢弃的字段和原因。
  final List<String> dropped;
}

const _publisherText = {
  'name',
  'company',
  'phone',
  'wechat',
  'platform_account',
};

/// 把脚本返回的一条草稿校验并规范化。整条不能用时抛出 [SourceException]。
SourceDraft convertSourceDraft(Object? raw, SourceMeta meta, {DateTime? now}) {
  if (raw is! Map) {
    throw SourceException(SourceErrorCode.badResult, '房源草稿应为一组字段');
  }
  final ref = SourceRef.parse(raw['ref']);
  if (ref == null) {
    throw SourceException(
      SourceErrorCode.badResult,
      '房源草稿缺少 ref：itemId 和 url 至少要有一个',
    );
  }
  final dropped = <String>[];
  final exchange = <String, Object?>{};
  final source = <String, Object?>{
    'platform': meta.name,
    'captured_at': (now ?? DateTime.now()).toUtc().toIso8601String(),
    if (ref.url != null) 'url': ref.url,
    if (ref.itemId != null) 'platform_item_id': ref.itemId,
  };
  Map<String, Object?>? publisher;

  for (final entry in raw.entries) {
    final key = entry.key;
    final value = entry.value;
    if (key is! String || value == null) continue;
    switch (key) {
      case 'ref':
        break;
      case 'published_at':
        if (value is String && DateTime.tryParse(value) != null) {
          source[key] = value;
        } else {
          dropped.add('published_at 不是合格的时间，已丢弃');
        }
      case 'raw_text':
        if (value is String) {
          source[key] = value;
        } else {
          dropped.add('raw_text 应为文字，已丢弃');
        }
      case 'raw':
        try {
          final text = jsonEncode(value);
          if (text.length > rawPayloadLimit) {
            dropped.add('raw 超过大小上限，已丢弃');
          } else {
            source['raw_payload'] = jsonDecode(text);
          }
        } on Object {
          dropped.add('raw 不能写成 JSON，已丢弃');
        }
      case 'source':
        dropped.add('草稿不能自带 source，已丢弃');
      case 'publisher':
        if (value is! Map) {
          dropped.add('publisher 应为一组字段，已丢弃');
          break;
        }
        final p = <String, Object?>{};
        for (final pe in value.entries) {
          final v = pe.value;
          if (v == null) continue;
          if (_publisherText.contains(pe.key)) {
            final t = cleanText(v is String ? v : (v is num ? '$v' : null));
            if (t != null) {
              p['${pe.key}'] = t;
            } else {
              dropped.add('publisher.${pe.key} 无法识别，已丢弃');
            }
          } else if (pe.key == 'role') {
            final role = v is String
                ? lookupCoded(ContactRole.values, v)
                : null;
            if (role != null) {
              p['role'] = role.code;
            } else {
              dropped.add('publisher.role 的“$v”不是标准取值，已丢弃');
            }
          } else {
            dropped.add('不认识的字段 publisher.${pe.key}，已丢弃');
          }
        }
        if (p['name'] != null) {
          publisher = p;
        } else if (p.isNotEmpty) {
          dropped.add('publisher 没有 name，已丢弃');
        }
      default:
        exchange[key] = value;
    }
  }
  exchange['source'] = source;
  final draft = withLanguage(AppLanguage.zh, () => normalizeDraft(exchange));
  dropped.addAll(draft.warnings);
  return SourceDraft(
    ref: ref,
    draft: draft,
    publisher: publisher,
    dropped: dropped,
  );
}

/// 搜索条件里的一个选项。
class FilterOption {
  FilterOption(this.value, this.label, [this.children = const []]);

  /// 传回给脚本的取值。
  final Object value;

  /// 显示的名称；标准取值没有写名称时为空，由界面按取值显示。
  final String? label;

  /// 下一级选项，例如地铁线路下面的站点。
  final List<FilterOption> children;

  Map<String, Object?> toJson() => {
    'value': value,
    if (label != null) 'label': label,
    if (children.isNotEmpty) 'children': [for (final c in children) c.toJson()],
  };
}

/// 一个搜索条件的形式。
sealed class FilterSpec {
  Map<String, Object?> toJson();
}

/// 填一段文字的条件。
class TextFilter extends FilterSpec {
  @override
  Map<String, Object?> toJson() => {'kind': 'text'};
}

/// 填上下限的条件。
class RangeFilter extends FilterSpec {
  RangeFilter({required this.min, required this.max});

  final bool min;
  final bool max;

  @override
  Map<String, Object?> toJson() => {'kind': 'range', 'min': min, 'max': max};
}

/// 从选项里挑的条件。
class OptionFilter extends FilterSpec {
  OptionFilter(this.options);

  final List<FilterOption> options;

  @override
  Map<String, Object?> toJson() => {
    'kind': 'options',
    'options': [for (final o in options) o.toJson()],
  };
}

/// 标准搜索条件和各自的形式。
const standardFilters = {
  'keyword': 'text',
  'district': 'options',
  'business_area': 'options',
  'subway': 'options',
  'rent': 'range',
  'rental_type': 'options',
  'bedrooms': 'options',
  'area': 'range',
  'orientation': 'options',
  'landlord_type': 'options',
};

/// 标准排序方式。
const standardSorts = ['default', 'rent_asc', 'rent_desc', 'newest'];

/// 数据源在某个城市支持的搜索条件。
class SourceCapabilities {
  SourceCapabilities({
    required this.filters,
    required this.sorts,
    this.pageSize,
    required this.dropped,
  });

  /// 支持的条件，按标准条件的顺序。
  final Map<String, FilterSpec> filters;

  /// 支持的排序方式，至少有 `default`。
  final List<String> sorts;
  final int? pageSize;

  /// 被丢弃的内容和原因。
  final List<String> dropped;

  Map<String, Object?> toJson() => {
    'filters': {for (final e in filters.entries) e.key: e.value.toJson()},
    'sorts': sorts,
    if (pageSize != null) 'pageSize': pageSize,
  };
}

/// 校验 `capabilities` 的返回值。
SourceCapabilities convertCapabilities(Object? raw) {
  if (raw is! Map) {
    throw SourceException(SourceErrorCode.badResult, 'capabilities 应返回一组字段');
  }
  final dropped = <String>[];
  final filters = <String, FilterSpec>{};
  final rawFilters = raw['filters'];
  if (rawFilters is Map) {
    for (final key in rawFilters.keys) {
      if (!standardFilters.containsKey(key)) {
        dropped.add('不认识的搜索条件 $key，已丢弃');
      }
    }
    for (final entry in standardFilters.entries) {
      final value = rawFilters[entry.key];
      if (value == null || value == false) continue;
      switch (entry.value) {
        case 'text':
          if (value == true) {
            filters[entry.key] = TextFilter();
          } else {
            dropped.add('${entry.key} 应写成 true，已丢弃');
          }
        case 'range':
          if (value == true) {
            filters[entry.key] = RangeFilter(min: true, max: true);
          } else if (value is Map) {
            final min = value['min'] == true, max = value['max'] == true;
            if (min || max) {
              filters[entry.key] = RangeFilter(min: min, max: max);
            }
          } else {
            dropped.add('${entry.key} 应写成 { min, max }，已丢弃');
          }
        default:
          final options = value is Map ? value['options'] : null;
          if (options is! List) {
            dropped.add('${entry.key} 应写成 { options: [...] }，已丢弃');
            break;
          }
          var budget = filterOptionLimit;
          var bad = 0;
          List<FilterOption> read(List<Object?> list, int depth) {
            final out = <FilterOption>[];
            for (final item in list) {
              if (budget <= 0) break;
              Object? v = item;
              String? label;
              List<FilterOption> children = const [];
              if (item is Map) {
                v = item['value'];
                final l = item['label'];
                label = cleanText(
                  l is String ? l : (l is num ? '$l' : null),
                  maxLength: 60,
                );
                final c = item['children'];
                if (c is List && depth < 2) children = read(c, depth + 1);
              }
              if (v is String && v.trim().isNotEmpty && v.length <= 200) {
                budget--;
                out.add(FilterOption(v, label, children));
              } else if (v is int) {
                budget--;
                out.add(FilterOption(v, label, children));
              } else {
                bad++;
              }
            }
            return out;
          }

          final list = read(options, 0);
          if (bad > 0) dropped.add('${entry.key} 有 $bad 个选项无法识别，已丢弃');
          if (budget <= 0) {
            dropped.add('${entry.key} 的选项超过 $filterOptionLimit 个，多出的已丢弃');
          }
          if (list.isNotEmpty) filters[entry.key] = OptionFilter(list);
      }
    }
  } else if (rawFilters != null) {
    dropped.add('filters 应为一组字段，已丢弃');
  }

  final sorts = <String>['default'];
  final rawSorts = raw['sorts'];
  if (rawSorts is List) {
    for (final s in rawSorts) {
      if (s is String && standardSorts.contains(s)) {
        if (!sorts.contains(s)) sorts.add(s);
      } else {
        dropped.add('不认识的排序方式 $s，已丢弃');
      }
    }
  }
  final size = raw['pageSize'];
  int? pageSize;
  if (size is int && size >= 1 && size <= searchItemLimit) {
    pageSize = size;
  } else if (size != null) {
    dropped.add('pageSize 应为 1 到 $searchItemLimit 的整数，已丢弃');
  }
  return SourceCapabilities(
    filters: filters,
    sorts: sorts,
    pageSize: pageSize,
    dropped: dropped,
  );
}

/// 一页搜索结果。
class SourceSearchPage {
  SourceSearchPage({
    required this.items,
    required this.hasMore,
    this.total,
    required this.dropped,
  });

  final List<SourceDraft> items;
  final bool hasMore;
  final int? total;

  /// 整条被丢弃的结果和原因。各条草稿里被丢弃的字段在草稿自己的
  /// [SourceDraft.dropped] 里。
  final List<String> dropped;
}

/// 校验 `search` 的返回值。
SourceSearchPage convertSearchPage(
  Object? raw,
  SourceMeta meta, {
  DateTime? now,
}) {
  if (raw is! Map || raw['items'] is! List) {
    throw SourceException(
      SourceErrorCode.badResult,
      'search 应返回 { items: [...], hasMore }',
    );
  }
  final dropped = <String>[];
  final items = <SourceDraft>[];
  final seen = <String>{};
  final list = raw['items'] as List;
  for (var i = 0; i < list.length; i++) {
    if (items.length >= searchItemLimit) {
      dropped.add('结果超过 $searchItemLimit 条，多出的已丢弃');
      break;
    }
    try {
      final draft = convertSourceDraft(list[i], meta, now: now);
      if (seen.add(draft.ref.key)) {
        items.add(draft);
      } else {
        dropped.add('第 ${i + 1} 条和前面的重复，已丢弃');
      }
    } on SourceException catch (e) {
      dropped.add('第 ${i + 1} 条：${e.message}，已丢弃');
    }
  }
  final total = raw['total'];
  return SourceSearchPage(
    items: items,
    hasMore: raw['hasMore'] == true,
    total: total is int && total >= 0 ? total : null,
    dropped: dropped,
  );
}
