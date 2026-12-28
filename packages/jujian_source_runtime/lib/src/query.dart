/// 搜索条件：把用户填的内容整理成交给脚本的 `query`。
library;

import 'errors.dart';
import 'source_draft.dart';

Set<Object> _allValues(List<FilterOption> options) => {
  for (final o in options) ...[o.value, ..._allValues(o.children)],
};

/// 按数据源支持的条件 [capabilities] 整理出 `search` 的 `query`。
///
/// [values] 里，文字条件的值是字符串，范围条件的值是 `{min, max}`，
/// 选项条件的值是所选取值的列表。空的值略过；数据源不支持的条件、
/// 不在选项里的取值和不支持的排序方式抛出 [SourceException]。
Map<String, Object?> buildSearchQuery({
  required String cityCode,
  required SourceCapabilities capabilities,
  Map<String, Object?> values = const {},
  String sort = 'default',
}) {
  SourceException bad(String message) =>
      SourceException(SourceErrorCode.unsupported, message);

  if (!capabilities.sorts.contains(sort)) {
    throw bad('这个数据源不支持排序方式 $sort');
  }
  final query = <String, Object?>{'city': cityCode, 'sort': sort};
  for (final entry in values.entries) {
    final value = entry.value;
    if (value == null) continue;
    final spec = capabilities.filters[entry.key];
    if (spec == null) throw bad('这个数据源不支持搜索条件 ${entry.key}');
    switch (spec) {
      case TextFilter():
        if (value is! String) throw bad('${entry.key} 应为文字');
        final text = value.trim();
        if (text.isEmpty) continue;
        query[entry.key] = text.length > 100 ? text.substring(0, 100) : text;
      case RangeFilter():
        if (value is! Map) throw bad('${entry.key} 应写成上下限');
        final range = <String, Object?>{};
        for (final side in const ['min', 'max']) {
          final n = value[side];
          if (n == null) continue;
          if (n is! num || n < 0) throw bad('${entry.key} 的上下限应为数字');
          if (!(side == 'min' ? spec.min : spec.max)) {
            throw bad('这个数据源的 ${entry.key} 不支持${side == 'min' ? '下限' : '上限'}');
          }
          range[side] = n;
        }
        final min = range['min'] as num?, max = range['max'] as num?;
        if (min != null && max != null && min > max) {
          throw bad('${entry.key} 的下限比上限大');
        }
        if (range.isNotEmpty) query[entry.key] = range;
      case OptionFilter():
        final picked = value is List ? value : [value];
        if (picked.isEmpty) continue;
        final known = _allValues(spec.options);
        for (final v in picked) {
          if (!known.contains(v)) throw bad('${entry.key} 没有“$v”这个选项');
        }
        query[entry.key] = picked.toSet().toList();
    }
  }
  return query;
}
