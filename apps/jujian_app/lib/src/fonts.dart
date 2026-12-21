import 'dart:convert';
import 'dart:io';

/// 系统里装的一种字体。
class SystemFont {
  const SystemFont(this.family, this.label);

  /// 用来指定字体的名称。
  final String family;

  /// 显示给用户看的名称，系统是中文时是中文名。
  final String label;
}

const _windowsScript = r'''
[Console]::OutputEncoding = [Text.Encoding]::UTF8
Add-Type -AssemblyName System.Drawing
(New-Object System.Drawing.Text.InstalledFontCollection).Families |
  ForEach-Object { $_.GetName(1033) + "`t" + $_.Name }
''';

/// 列出系统已安装的字体，按显示名称排序。查不到时返回空列表。
Future<List<SystemFont>> listSystemFonts() async {
  final fonts = <String, SystemFont>{};
  void add(String family, [String? label]) {
    final f = family.trim();
    if (f.isEmpty || f.startsWith('.')) return;
    final l = label?.trim();
    fonts.putIfAbsent(f, () => SystemFont(f, l == null || l.isEmpty ? f : l));
  }

  try {
    if (Platform.isWindows) {
      final r = await Process.run('powershell.exe', [
        '-NoProfile',
        '-NonInteractive',
        '-Command',
        _windowsScript,
      ], stdoutEncoding: utf8);
      for (final line in const LineSplitter().convert('${r.stdout}')) {
        final parts = line.split('\t');
        add(parts.first, parts.length > 1 ? parts[1] : null);
      }
    } else if (Platform.isMacOS) {
      final r = await Process.run('system_profiler', [
        '-json',
        'SPFontsDataType',
      ], stdoutEncoding: utf8);
      final json = jsonDecode('${r.stdout}') as Map;
      for (final file in (json['SPFontsDataType'] as List? ?? const [])) {
        for (final face in ((file as Map)['typefaces'] as List? ?? const [])) {
          final family = (face as Map)['family'];
          if (family is String) add(family);
        }
      }
    } else {
      final r = await Process.run('fc-list', [
        '--format',
        r'%{family}\n',
      ], stdoutEncoding: utf8);
      for (final line in const LineSplitter().convert('${r.stdout}')) {
        // 一行里是同一种字体的几种叫法，第一个是通用的名称。
        final names = line.split(',');
        add(names.first, names.last);
      }
    }
  } on Object {
    return const [];
  }
  return fonts.values.toList()..sort((a, b) => a.label.compareTo(b.label));
}
