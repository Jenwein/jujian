/// 把数值写成给人看的文字。界面和 MCP 共用。
library;

import 'language.dart';

/// 金额（分）写成“6500 元”或“6500.5 元”。
String formatMoney(int cents) =>
    tr('${formatYuan(cents)} 元', '${formatYuan(cents)} CNY');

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
  final t = text.trim().replaceAll(',', '').replaceAll(tr('，', ', '), '');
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

String formatBool(bool value) => value ? tr('是', 'Yes') : tr('否', 'No');

/// 有固定叫法的付款周期，按每次付几个月写；0 表示按日付。
const standardPayCycles = [0, 1, 3, 6, 12];

/// 付款周期的叫法：日付、月付、季付、半年付、年付；其他周期写成“2 个月一付”。
String payCycleLabel(int months) => switch (months) {
  0 => tr('日付', 'Paid daily'),
  1 => tr('月付', 'Paid monthly'),
  3 => tr('季付', 'Paid quarterly'),
  6 => tr('半年付', 'Paid half-yearly'),
  12 => tr('年付', 'Paid yearly'),
  _ => tr('$months 个月一付', 'Paid every $months months'),
};

/// 把“季付”“半年付”这样的叫法读成每次付几个月；不是这类叫法时返回空。
int? parsePayCycle(String text) => switch (text.trim()) {
  '日付' || '按日付' => 0,
  '月付' || '按月付' => 1,
  '季付' || '按季付' => 3,
  '半年付' => 6,
  '年付' || '按年付' => 12,
  _ => null,
};

/// 未知字段的统一写法。
String get unknownText => tr('未知', 'Unknown');
