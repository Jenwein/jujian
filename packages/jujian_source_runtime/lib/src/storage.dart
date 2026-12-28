/// 数据源的存储：每个数据源一份互相独立的键值数据。
library;

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

/// 一个数据源的存储总量上限，按写成 JSON 之后的字节数算。
const sourceStorageLimit = 1024 * 1024;

/// 保存各个数据源的键值数据的地方。
abstract interface class SourceStorage {
  /// 读出 [sourceId] 的全部数据。
  Map<String, Object?> load(String sourceId);

  /// 把 [sourceId] 的数据整体换成 [data]。
  void save(String sourceId, Map<String, Object?> data);

  /// 清除 [sourceId] 的全部数据。
  void clear(String sourceId);
}

/// 只放在内存里的存储，用于测试和命令行工具。
class MemorySourceStorage implements SourceStorage {
  final _data = <String, String>{};

  @override
  Map<String, Object?> load(String sourceId) {
    final text = _data[sourceId];
    if (text == null) return {};
    return (jsonDecode(text) as Map).cast<String, Object?>();
  }

  @override
  void save(String sourceId, Map<String, Object?> data) =>
      _data[sourceId] = jsonEncode(data);

  @override
  void clear(String sourceId) => _data.remove(sourceId);
}

/// 放在文件里的存储：每个数据源一个 `<目录>/<标识>/storage.json`。
class FileSourceStorage implements SourceStorage {
  FileSourceStorage(this.directory);

  /// 各数据源目录的上一级，即应用数据目录里的 `sources/`。
  final Directory directory;

  File _file(String sourceId) =>
      File(p.join(directory.path, sourceId, 'storage.json'));

  @override
  Map<String, Object?> load(String sourceId) {
    final file = _file(sourceId);
    if (!file.existsSync()) return {};
    try {
      final value = jsonDecode(file.readAsStringSync());
      return value is Map ? value.cast<String, Object?>() : {};
    } on FormatException {
      return {};
    }
  }

  @override
  void save(String sourceId, Map<String, Object?> data) {
    final file = _file(sourceId);
    file.parent.createSync(recursive: true);
    final temp = File('${file.path}.tmp');
    temp.writeAsStringSync(jsonEncode(data), flush: true);
    temp.renameSync(file.path);
  }

  @override
  void clear(String sourceId) {
    final file = _file(sourceId);
    if (file.existsSync()) file.deleteSync();
  }
}
