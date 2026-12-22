import 'language.dart';
import 'enums.dart';

final _datePattern = RegExp(r'^\d{4}-\d{2}-\d{2}$');

/// 判断 [text] 是不是合法的 `YYYY-MM-DD` 日期。
bool isIsoDate(String text) {
  if (!_datePattern.hasMatch(text)) return false;
  final d = DateTime.tryParse(text);
  return d != null && d.toIso8601String().startsWith(text);
}

/// 从 JSON 对象里按类型取字段，类型不对时报 [FormatException]。
class JsonReader {
  JsonReader(this.map);

  final Map<String, Object?> map;

  T? _get<T extends Object>(String key) {
    final v = map[key];
    if (v == null) return null;
    if (v is T) return v;
    throw FormatException(
      tr('字段 $key 的类型不对：$v', 'Wrong type for field $key: $v'),
    );
  }

  T _need<T>(String key, T? value) {
    if (value == null) {
      throw FormatException(tr('缺少字段 $key', 'Missing field $key'));
    }
    return value;
  }

  String? strOrNull(String key) => _get<String>(key);
  String str(String key) => _need(key, strOrNull(key));

  int? intOrNull(String key) {
    final v = _get<num>(key);
    if (v == null) return null;
    if (v is int) return v;
    if (v == v.roundToDouble()) return v.toInt();
    throw FormatException(
      tr('字段 $key 应为整数：$v', 'Field $key should be a whole number: $v'),
    );
  }

  int integer(String key) => _need(key, intOrNull(key));

  double? numOrNull(String key) => _get<num>(key)?.toDouble();

  bool? boolOrNull(String key) => _get<bool>(key);

  DateTime? timeOrNull(String key) {
    final v = _get<String>(key);
    if (v == null) return null;
    final t = DateTime.tryParse(v);
    if (t == null) {
      throw FormatException(
        tr('字段 $key 不是合法的时间：$v', 'Field $key is not a valid time: $v'),
      );
    }
    return t.toUtc();
  }

  DateTime time(String key) => _need(key, timeOrNull(key));

  /// 只有日期的字段，格式为 `YYYY-MM-DD`。
  String? dateOrNull(String key) {
    final v = _get<String>(key);
    if (v == null) return null;
    if (!isIsoDate(v)) {
      throw FormatException(
        tr('字段 $key 不是合法的日期：$v', 'Field $key is not a valid date: $v'),
      );
    }
    return v;
  }

  T? codedOrNull<T extends Coded>(List<T> values, String key) {
    try {
      return decodeCoded(values, _get<String>(key));
    } on FormatException {
      throw FormatException(
        tr(
          '字段 $key 的取值不在允许范围内：${map[key]}',
          'Field $key has a value that is not allowed: ${map[key]}',
        ),
      );
    }
  }

  T coded<T extends Coded>(List<T> values, String key) =>
      _need(key, codedOrNull(values, key));

  List<String>? strListOrNull(String key) {
    final v = _get<List<Object?>>(key);
    if (v == null) return null;
    return [
      for (final e in v)
        if (e is String)
          e
        else
          throw FormatException(
            tr('字段 $key 应为文字列表', 'Field $key should be a list of texts'),
          ),
    ];
  }

  List<Map<String, Object?>>? objListOrNull(String key) {
    final v = _get<List<Object?>>(key);
    if (v == null) return null;
    return [
      for (final e in v)
        if (e is Map)
          e.cast<String, Object?>()
        else
          throw FormatException(
            tr('字段 $key 应为对象列表', 'Field $key should be a list of objects'),
          ),
    ];
  }

  Map<String, Object?>? objOrNull(String key) =>
      _get<Map<Object?, Object?>>(key)?.cast<String, Object?>();
}

/// 时间写成 UTC 的 ISO 8601 文本。
String? timeToJson(DateTime? t) => t?.toUtc().toIso8601String();
