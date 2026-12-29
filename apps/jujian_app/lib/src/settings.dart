import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:jujian_mcp/jujian_mcp.dart';
import 'package:path/path.dart' as p;

/// 应用数据目录的位置。环境变量 `JUJIAN_DATA_DIR` 可以指定别的目录。
Directory defaultDataRoot() {
  final env = Platform.environment;
  final override = env['JUJIAN_DATA_DIR'];
  if (override != null && override.isNotEmpty) return Directory(override);
  if (Platform.isWindows) {
    return Directory(p.join(env['APPDATA']!, 'jujian'));
  }
  final home = env['HOME']!;
  if (Platform.isMacOS) {
    return Directory(p.join(home, 'Library', 'Application Support', 'jujian'));
  }
  final xdg = env['XDG_DATA_HOME'];
  return Directory(
    p.join(
      xdg != null && xdg.isNotEmpty ? xdg : p.join(home, '.local', 'share'),
      'jujian',
    ),
  );
}

/// 保存密钥和令牌的地方。
abstract interface class SecretStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
}

/// 这台机器上没有可用的系统凭据存储。
class SecretStoreUnavailable implements Exception {
  const SecretStoreUnavailable();
}

/// 使用操作系统的凭据存储。
///
/// Linux 上凭据存储由桌面环境的密钥环服务（Secret Service）提供。
/// 没有这个服务时读写都抛出 [SecretStoreUnavailable]。
class SystemSecretStore implements SecretStore {
  SystemSecretStore();
  static const _storage = FlutterSecureStorage();
  static const _secretService = 'org.freedesktop.secrets';

  late final Future<bool> _available = _checkAvailable();

  Future<bool> _checkAvailable() async {
    if (!Platform.isLinux) return true;
    for (final method in const ['ListNames', 'ListActivatableNames']) {
      try {
        final r = await Process.run('gdbus', [
          'call',
          '--session',
          '--dest',
          'org.freedesktop.DBus',
          '--object-path',
          '/org/freedesktop/DBus',
          '--method',
          'org.freedesktop.DBus.$method',
        ]);
        if (r.exitCode == 0 && '${r.stdout}'.contains(_secretService)) {
          return true;
        }
      } on ProcessException {
        return false;
      }
    }
    return false;
  }

  Future<void> _require() async {
    if (!await _available) throw const SecretStoreUnavailable();
  }

  @override
  Future<String?> read(String key) async {
    await _require();
    return _storage.read(key: key);
  }

  @override
  Future<void> write(String key, String value) async {
    await _require();
    await _storage.write(key: key, value: value);
  }
}

/// 只在内存里保存，用于测试。
class MemorySecretStore implements SecretStore {
  final _values = <String, String>{};

  @override
  Future<String?> read(String key) async => _values[key];

  @override
  Future<void> write(String key, String value) async => _values[key] = value;
}

/// 生成一个新的访问令牌。
String generateToken() {
  final random = Random.secure();
  final bytes = List<int>.generate(32, (_) => random.nextInt(256));
  return base64Url.encode(bytes).replaceAll('=', '');
}

/// 不涉及密钥的应用设置，保存在数据目录的 `settings.json` 里。
class AppSettings {
  AppSettings(this._file) {
    if (_file.existsSync()) {
      try {
        final json = jsonDecode(_file.readAsStringSync(encoding: utf8));
        if (json is Map) _values.addAll(json.cast<String, Object?>());
      } on FormatException {
        // 文件损坏时按默认设置启动。
      }
    }
  }

  final File _file;
  final _values = <String, Object?>{};

  void _save() {
    _file.parent.createSync(recursive: true);
    _file.writeAsStringSync(
      const JsonEncoder.withIndent('  ').convert(_values),
      encoding: utf8,
      flush: true,
    );
  }

  String? get lastProjectId => _values['last_project_id'] as String?;
  set lastProjectId(String? id) {
    _values['last_project_id'] = id;
    _save();
  }

  bool get mcpEnabled => _values['mcp_enabled'] == true;
  set mcpEnabled(bool value) {
    _values['mcp_enabled'] = value;
    _save();
  }

  int get mcpPort => (_values['mcp_port'] as int?) ?? defaultMcpPort;
  set mcpPort(int value) {
    _values['mcp_port'] = value;
    _save();
  }

  /// 外观：`system` 跟随系统、`light` 浅色、`dark` 深色。
  String get themeMode => switch (_values['theme_mode']) {
    'light' => 'light',
    'dark' => 'dark',
    _ => 'system',
  };
  set themeMode(String value) {
    _values['theme_mode'] = value;
    _save();
  }

  /// 配色的代号；为空时用默认的一套。
  String? get palette => _values['palette'] as String?;
  set palette(String? value) {
    _values['palette'] = value;
    _save();
  }

  /// 界面语言：`system` 跟随系统、`zh` 简体中文、`en` 英文。
  String get language => switch (_values['language']) {
    'zh' => 'zh',
    'en' => 'en',
    _ => 'system',
  };
  set language(String value) {
    _values['language'] = value;
    _save();
  }

  /// 界面字体；为空时跟随系统。
  String? get fontFamily => _values['font_family'] as String?;

  /// 界面字体显示给用户看的名称。
  String? get fontLabel => _values['font_label'] as String?;

  void setFont(String? family, String? label) {
    _values['font_family'] = family;
    _values['font_label'] = label;
    _save();
  }

  /// 文字大小相对于标准大小的倍数。
  double get textScale => switch (_values['text_scale']) {
    final num n when n >= 0.8 && n <= 1.5 => n.toDouble(),
    _ => 1.0,
  };
  set textScale(double value) {
    _values['text_scale'] = value;
    _save();
  }

  /// 内置 AI 的服务地址；没有填时为空字符串。
  String get aiBaseUrl => (_values['ai_base_url'] as String?) ?? '';

  /// 内置 AI 用的模型；没有填时为空字符串。
  String get aiModel => (_values['ai_model'] as String?) ?? '';

  void setAi(String baseUrl, String model) {
    _values['ai_base_url'] = baseUrl;
    _values['ai_model'] = model;
    _save();
  }

  bool get libraryAsBoard => _values['library_as_board'] != false;
  set libraryAsBoard(bool value) {
    _values['library_as_board'] = value;
    _save();
  }
}
