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

/// 使用操作系统的凭据存储。
class SystemSecretStore implements SecretStore {
  const SystemSecretStore();
  static const _storage = FlutterSecureStorage();

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);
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

  bool get libraryAsBoard => _values['library_as_board'] != false;
  set libraryAsBoard(bool value) {
    _values['library_as_board'] = value;
    _save();
  }
}
