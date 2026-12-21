/// 把文字说法换成标准取值的工具。
library;

const _digits = {
  '零': 0,
  '一': 1,
  '二': 2,
  '两': 2,
  '三': 3,
  '四': 4,
  '五': 5,
  '六': 6,
  '七': 7,
  '八': 8,
  '九': 9,
  '十': 10,
  '半': 0,
};

/// 把“3”“三”“十二”这样的小数字解析成整数；无法解析时返回空。
int? parseSmallNumber(String text) {
  final t = toHalfWidth(text.trim());
  final n = int.tryParse(t);
  if (n != null) return n;
  if (t.isEmpty || t == '半') return null;
  if (t.length == 1) return _digits[t];
  if (t.startsWith('十') && t.length == 2) {
    final d = _digits[t[1]];
    return d == null ? null : 10 + d;
  }
  if (t.endsWith('十') && t.length == 2) {
    final d = _digits[t[0]];
    return d == null ? null : d * 10;
  }
  if (t.length == 3 && t[1] == '十') {
    final a = _digits[t[0]];
    final b = _digits[t[2]];
    return a == null || b == null ? null : a * 10 + b;
  }
  return null;
}

/// 全角字母、数字和符号换成半角。
String toHalfWidth(String text) {
  final out = StringBuffer();
  for (final r in text.runes) {
    if (r == 0x3000) {
      out.writeCharCode(0x20);
    } else if (r >= 0xFF01 && r <= 0xFF5E) {
      out.writeCharCode(r - 0xFEE0);
    } else {
      out.writeCharCode(r);
    }
  }
  return out.toString();
}

/// 去掉首尾空白并限制长度；结果为空时返回空值。
String? cleanText(String? text, {int maxLength = 200}) {
  if (text == null) return null;
  final t = text.trim();
  if (t.isEmpty) return null;
  return t.length <= maxLength ? t : t.substring(0, maxLength);
}

const _num = r'(\d+|[一二两三四五六七八九十]+)';

/// 解析“两室一厅一卫”“3房2厅”这样的户型，返回室、厅、卫；没有提到的为空。
({int? bedrooms, int? livingRooms, int? bathrooms})? parseLayout(String text) {
  final t = toHalfWidth(text);
  int? find(String units) {
    final m = RegExp('$_num\\s*[$units]').firstMatch(t);
    return m == null ? null : parseSmallNumber(m.group(1)!);
  }

  final bedrooms = find('室房居');
  final living = find('厅');
  final bath = find('卫');
  if (bedrooms == null && living == null && bath == null) return null;
  return (bedrooms: bedrooms, livingRooms: living, bathrooms: bath);
}

/// 解析“押一付三”这样的付款方式，返回押几个月和每次付几个月。
({int depositMonths, int payCycleMonths})? parseDepositPay(String text) {
  final t = toHalfWidth(text);
  final m = RegExp('押\\s*$_num\\s*付\\s*$_num').firstMatch(t);
  if (m != null) {
    final d = parseSmallNumber(m.group(1)!);
    final p = parseSmallNumber(m.group(2)!);
    if (d != null && p != null && p > 0) {
      return (depositMonths: d, payCycleMonths: p);
    }
  }
  final m2 = RegExp('付\\s*$_num\\s*押\\s*$_num').firstMatch(t);
  if (m2 != null) {
    final p = parseSmallNumber(m2.group(1)!);
    final d = parseSmallNumber(m2.group(2)!);
    if (d != null && p != null && p > 0) {
      return (depositMonths: d, payCycleMonths: p);
    }
  }
  return null;
}

/// 文字相似度：两段文字的相邻两字片段的重合比例，0 到 1。
double textSimilarity(String a, String b) {
  Set<String> grams(String s) {
    final t = toHalfWidth(s).replaceAll(RegExp(r'\s+'), '');
    if (t.length < 2) return {t};
    return {for (var i = 0; i < t.length - 1; i++) t.substring(i, i + 2)};
  }

  final ga = grams(a);
  final gb = grams(b);
  if (ga.isEmpty || gb.isEmpty) return 0;
  final common = ga.intersection(gb).length;
  return 2 * common / (ga.length + gb.length);
}
