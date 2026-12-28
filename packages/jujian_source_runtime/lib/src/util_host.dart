/// `jujian.util` 的宿主实现。
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import 'errors.dart';

List<int> _bytes(Object? value) => switch (value) {
  String() => utf8.encode(value),
  Uint8List() => value,
  ByteBuffer() => value.asUint8List(),
  TypedData() => value.buffer.asUint8List(
    value.offsetInBytes,
    value.lengthInBytes,
  ),
  List() when value.every((e) => e is int) => value.cast<int>(),
  _ => throw SourceException(SourceErrorCode.scriptError, '这里要传字符串或字节数组'),
};

Hash _hash(Object? name) => switch (name) {
  'md5' => md5,
  'sha1' => sha1,
  'sha256' => sha256,
  _ => throw SourceException(
    SourceErrorCode.unsupported,
    '不支持的摘要算法 $name，可用 md5、sha1、sha256',
  ),
};

String _two(int n) => n.toString().padLeft(2, '0');

final _relative = RegExp(r'^(\d+)\s*(秒|分钟|小时|天|周|个月|月|年)前$');
final _dayWord = RegExp(r'^(今天|昨天|前天)\s*(\d{1,2})?[:：]?(\d{1,2})?$');
final _dateTime = RegExp(
  r'^(\d{4})[-/.年](\d{1,2})[-/.月](\d{1,2})日?'
  r'(?:[T\s]+(\d{1,2})[:：](\d{1,2})(?:[:：](\d{1,2}))?)?$',
);
final _monthDay = RegExp(
  r'^(\d{1,2})[-/.月](\d{1,2})日?(?:\s+(\d{1,2})[:：](\d{1,2}))?$',
);

/// 把平台上常见的时间写法换成 ISO 8601 的 UTC 时间；认不出时返回空。
///
/// 认得的写法：ISO 时间、`2026-12-18 10:30`、`2026年12月18日`、`12-18`、
/// 秒或毫秒的时间戳、“刚刚”“3 天前”“昨天 10:30”。不带时区的按本机时区算。
String? parseDateText(Object? value, {DateTime? now}) {
  final current = now ?? DateTime.now();
  if (value is num) {
    if (value <= 0) return null;
    final ms = value < 100000000000 ? value * 1000 : value;
    return DateTime.fromMillisecondsSinceEpoch(
      ms.round(),
      isUtc: true,
    ).toIso8601String();
  }
  if (value is! String) return null;
  final text = value.trim();
  if (text.isEmpty || text.length > 60) return null;
  if (RegExp(r'^\d{9,13}$').hasMatch(text)) {
    return parseDateText(int.parse(text), now: current);
  }
  if (text == '刚刚' || text == '刚才') return current.toUtc().toIso8601String();
  var m = _relative.firstMatch(text);
  if (m != null) {
    final n = int.parse(m.group(1)!);
    final span = switch (m.group(2)!) {
      '秒' => Duration(seconds: n),
      '分钟' => Duration(minutes: n),
      '小时' => Duration(hours: n),
      '天' => Duration(days: n),
      '周' => Duration(days: 7 * n),
      '个月' || '月' => Duration(days: 30 * n),
      _ => Duration(days: 365 * n),
    };
    return current.subtract(span).toUtc().toIso8601String();
  }
  m = _dayWord.firstMatch(text);
  if (m != null) {
    final back = const {'今天': 0, '昨天': 1, '前天': 2}[m.group(1)!]!;
    final day = DateTime(current.year, current.month, current.day - back);
    final hour = int.tryParse(m.group(2) ?? '') ?? 0;
    final minute = int.tryParse(m.group(3) ?? '') ?? 0;
    if (hour > 23 || minute > 59) return null;
    return DateTime(
      day.year,
      day.month,
      day.day,
      hour,
      minute,
    ).toUtc().toIso8601String();
  }
  m = _dateTime.firstMatch(text);
  if (m != null) {
    final parts = [for (var i = 1; i <= 6; i++) int.tryParse(m.group(i) ?? '')];
    final iso =
        '${parts[0]}-${_two(parts[1]!)}-${_two(parts[2]!)}'
        'T${_two(parts[3] ?? 0)}:${_two(parts[4] ?? 0)}:${_two(parts[5] ?? 0)}';
    final parsed = DateTime.tryParse(iso);
    // 2 月 30 日这样的日期会被顺延，这里按写错处理。
    if (parsed == null || parsed.day != parts[2]) return null;
    return parsed.toUtc().toIso8601String();
  }
  m = _monthDay.firstMatch(text);
  if (m != null) {
    final month = int.parse(m.group(1)!), day = int.parse(m.group(2)!);
    final hour = int.tryParse(m.group(3) ?? '') ?? 0;
    final minute = int.tryParse(m.group(4) ?? '') ?? 0;
    if (month < 1 || month > 12 || hour > 23 || minute > 59) return null;
    var parsed = DateTime(current.year, month, day, hour, minute);
    if (parsed.month != month) return null;
    // 只写月日的时间不会在将来：比现在晚就算去年的。
    if (parsed.isAfter(current.add(const Duration(days: 1)))) {
      parsed = DateTime(current.year - 1, month, day, hour, minute);
    }
    return parsed.toUtc().toIso8601String();
  }
  final parsed = DateTime.tryParse(text);
  return parsed?.toUtc().toIso8601String();
}

/// 执行 `jujian.util` 里的一项。[name] 是函数名，[args] 是脚本传来的参数。
Object? runUtil(String name, List<Object?> args) {
  Object? arg(int i) => i < args.length ? args[i] : null;
  switch (name) {
    case 'base64Encode':
      return base64.encode(_bytes(arg(0)));
    case 'base64Decode' || 'base64DecodeBytes':
      final text = arg(0);
      if (text is! String) {
        throw SourceException(SourceErrorCode.scriptError, 'base64 解码要传字符串');
      }
      final Uint8List bytes;
      try {
        bytes = base64.decode(base64.normalize(text.trim()));
      } on FormatException {
        throw SourceException(SourceErrorCode.parseError, '不是合格的 base64 内容');
      }
      return name == 'base64Decode'
          ? utf8.decode(bytes, allowMalformed: true)
          : bytes;
    case 'md5' || 'sha1' || 'sha256':
      return _hash(name).convert(_bytes(arg(0))).toString();
    case 'hmac':
      return Hmac(
        _hash(arg(0)),
        _bytes(arg(1)),
      ).convert(_bytes(arg(2))).toString();
    case 'urlEncode':
      final value = arg(0);
      if (value is Map) {
        return [
          for (final e in value.entries)
            if (e.value != null)
              '${Uri.encodeQueryComponent('${e.key}')}='
                  '${Uri.encodeQueryComponent('${e.value}')}',
        ].join('&');
      }
      return Uri.encodeQueryComponent('${value ?? ''}');
    case 'parseDate':
      return parseDateText(arg(0));
  }
  throw SourceException(SourceErrorCode.unsupported, '没有 jujian.util.$name');
}
