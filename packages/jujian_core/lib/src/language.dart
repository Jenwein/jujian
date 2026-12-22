/// 显示文字的语言。界面文字、取值的显示名和计算结果的说明都按它写。
library;

import 'dart:async';

import 'terms_en.dart';

enum AppLanguage {
  zh('zh'),
  en('en');

  const AppLanguage(this.code);
  final String code;
}

/// 界面当前的语言。
AppLanguage uiLanguage = AppLanguage.zh;

const _zoneKey = #jujianLanguage;

/// 眼下写文字用的语言：[withLanguage] 里指定的优先，否则是界面的语言。
AppLanguage get currentLanguage =>
    Zone.current[_zoneKey] as AppLanguage? ?? uiLanguage;

/// 执行 [body]，期间写出的文字都用 [language]，不受界面语言影响。
T withLanguage<T>(AppLanguage language, T Function() body) =>
    runZoned(body, zoneValues: {_zoneKey: language});

/// 按当前语言取一句话。
String tr(String zh, String en) => currentLanguage == AppLanguage.en ? en : zh;

/// 目录和取值集合里的中文名按当前语言写出来。
String term(String zh) =>
    currentLanguage == AppLanguage.en ? termsEn[zh] ?? zh : zh;

/// 单位按当前语言写出来；这种语言里不写单位时返回空。
String? unitTerm(String? zh) {
  if (zh == null || currentLanguage == AppLanguage.zh) return zh;
  if (unitsOmittedInEn.contains(zh)) return null;
  return termsEn[zh] ?? zh;
}
