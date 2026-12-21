/// 把数值写成给人看的文字。界面和 MCP 共用。
library;

/// 金额（分）写成“6500 元”或“6500.5 元”。
String formatMoney(int cents) => '${formatYuan(cents)} 元';

/// 金额（分）写成以元为单位的数字，不带单位。
String formatYuan(int cents) {
  final negative = cents < 0;
  final abs = cents.abs();
  final yuan = abs ~/ 100;
  final rest = abs % 100;
  final sign = negative ? '-' : '';
  if (rest == 0) return '$sign$yuan';
  final frac = rest.toString().padLeft(2, '0').replaceFirst(RegExp(r'0$'), '');
  return '$sign$yuan.$frac';
}

/// 把“6500”“6500.5”这样的元数解析成分；无法解析时返回空。
int? parseYuan(String text) {
  final t = text.trim().replaceAll(',', '').replaceAll('，', '');
  final m = RegExp(r'^(-?)(\d+)(?:\.(\d{1,2}))?$').firstMatch(t);
  if (m == null) return null;
  final yuan = int.parse(m.group(2)!);
  final frac = (m.group(3) ?? '').padRight(2, '0');
  final cents = yuan * 100 + int.parse(frac);
  return m.group(1) == '-' ? -cents : cents;
}

/// 小数去掉多余的 0：78.0 写成“78”，78.5 写成“78.5”。
String formatNumber(num value) {
  if (value == value.roundToDouble()) return value.round().toString();
  return value.toStringAsFixed(2).replaceFirst(RegExp(r'0+$'), '');
}

String formatBool(bool value) => value ? '是' : '否';

/// 未知字段的统一写法。
const unknownText = '未知';
