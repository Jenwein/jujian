import 'package:material_ui/material_ui.dart';

/// 一套配色，浅色和深色都由 [seed] 推出。
class Palette {
  const Palette(
    this.code,
    this.seed, [
    this.variant = DynamicSchemeVariant.tonalSpot,
  ]);

  /// 保存在设置里的写法。
  final String code;
  final Color seed;
  final DynamicSchemeVariant variant;
}

/// 内置的配色，第一套是默认的。
const palettes = [
  Palette('pine', Color(0xFF2F6F5E)),
  Palette('lake', Color(0xFF1F6FB2)),
  Palette('clay', Color(0xFFB4532A)),
  Palette('wisteria', Color(0xFF7350A8)),
  Palette('graphite', Color(0xFF5B6470), DynamicSchemeVariant.neutral),
];

Palette paletteOf(String code) =>
    palettes.firstWhere((p) => p.code == code, orElse: () => palettes.first);

/// 配色方案。表示“不满足、有问题”的错误色和表示“未知”的第三色在各套配色下
/// 都用同一组颜色，不受主色影响。
ColorScheme schemeOf(Palette palette, Brightness brightness) {
  final base = ColorScheme.fromSeed(
    seedColor: palette.seed,
    brightness: brightness,
    dynamicSchemeVariant: palette.variant,
  );
  return brightness == Brightness.dark
      ? base.copyWith(
          error: const Color(0xFFFFB4AB),
          onError: const Color(0xFF690005),
          errorContainer: const Color(0xFF7D1F1A),
          onErrorContainer: const Color(0xFFFFDAD6),
          tertiary: const Color(0xFFB4C5F5),
          onTertiary: const Color(0xFF1C2E58),
          tertiaryContainer: const Color(0xFF364468),
          onTertiaryContainer: const Color(0xFFDCE4FF),
        )
      : base.copyWith(
          error: const Color(0xFFB3261E),
          onError: const Color(0xFFFFFFFF),
          errorContainer: const Color(0xFFFFD5CF),
          onErrorContainer: const Color(0xFF7A120C),
          tertiary: const Color(0xFF3F5689),
          onTertiary: const Color(0xFFFFFFFF),
          tertiaryContainer: const Color(0xFFDAE2FA),
          onTertiaryContainer: const Color(0xFF26375F),
        );
}

/// 表示“满足、已核实”的底色和文字色。
(Color, Color) okColors(ColorScheme scheme) =>
    scheme.brightness == Brightness.dark
    ? (const Color(0xFF1B5134), const Color(0xFFC0EFD0))
    : (const Color(0xFFC2ECD0), const Color(0xFF0C4023));

/// 需要提醒、但不算出错的内容所用的底色和文字色。
(Color, Color) cautionColors(ColorScheme scheme) =>
    scheme.brightness == Brightness.dark
    ? (const Color(0xFF5A4200), const Color(0xFFFFE08A))
    : (const Color(0xFFFFE7A3), const Color(0xFF4A3800));

ThemeData buildTheme(
  Palette palette,
  Brightness brightness,
  String? fontFamily,
) {
  final scheme = schemeOf(palette, brightness);
  return ThemeData(
    colorScheme: scheme,
    fontFamily: fontFamily,
    visualDensity: VisualDensity.compact,
    cardTheme: CardThemeData(
      elevation: 0,
      color: scheme.surfaceContainerLowest,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: scheme.outlineVariant),
      ),
    ),
    inputDecorationTheme: const InputDecorationTheme(
      border: OutlineInputBorder(),
      isDense: true,
    ),
  );
}
