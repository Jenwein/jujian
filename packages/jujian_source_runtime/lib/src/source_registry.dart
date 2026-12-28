/// 已导入的数据源：脚本文件的保存、启用停用、更新和删除。
library;

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'errors.dart';
import 'http.dart';
import 'source_meta.dart';

const _scriptName = 'source.js';
const _stateName = 'state.json';

/// 一个已导入的数据源。
class InstalledSource {
  InstalledSource({
    required this.meta,
    required this.script,
    required this.enabled,
    required this.importedAt,
    this.origin,
  });

  final SourceMeta meta;

  /// 脚本文件的全部内容。
  final String script;
  final bool enabled;

  /// 导入或上次更新的时间。
  final DateTime importedAt;

  /// 从哪里导入的：本地文件的路径或网址。
  final String? origin;
}

/// 导入或更新之前给用户看的内容。
class SourcePreview {
  SourcePreview({required this.meta, required this.script, this.installed});

  /// 要导入的脚本的说明信息。
  final SourceMeta meta;
  final String script;

  /// 已经导入的同一个数据源，没有时为空。
  final InstalledSource? installed;

  /// 是不是替换已有的数据源。
  bool get isUpdate => installed != null;

  /// 和已导入的版本相比：正数更新，零相同，负数更旧。
  int get versionChange =>
      installed == null ? 1 : meta.version.compareTo(installed!.meta.version);

  /// 比已导入的版本多出来的域名。
  List<String> get addedDomains => [
    for (final d in meta.domains)
      if (!(installed?.meta.domains.contains(d) ?? false)) d,
  ];

  /// 比已导入的版本少掉的域名。
  List<String> get removedDomains => [
    for (final d in installed?.meta.domains ?? const <String>[])
      if (!meta.domains.contains(d)) d,
  ];
}

/// 说明信息不合格，脚本不能导入。
class SourceRejected implements Exception {
  SourceRejected(this.errors);

  final List<String> errors;

  @override
  String toString() => errors.join('；');
}

/// 应用数据目录里 `sources/` 的内容：每个数据源一个以标识命名的目录，
/// 里面是脚本 `source.js`、状态 `state.json`，以及它的存储和登录状态。
class SourceRegistry {
  SourceRegistry(this.directory);

  final Directory directory;

  Directory _dir(String id) => Directory(p.join(directory.path, id));

  /// 全部已导入的数据源，按名称排序。脚本文件坏掉的略过。
  List<InstalledSource> list() {
    if (!directory.existsSync()) return [];
    final out = <InstalledSource>[];
    for (final dir in directory.listSync().whereType<Directory>()) {
      final source = _read(dir);
      if (source != null) out.add(source);
    }
    out.sort((a, b) => a.meta.name.compareTo(b.meta.name));
    return out;
  }

  /// 按标识找一个已导入的数据源。
  InstalledSource? find(String id) {
    final dir = _dir(id);
    return dir.existsSync() ? _read(dir) : null;
  }

  InstalledSource? _read(Directory dir) {
    final file = File(p.join(dir.path, _scriptName));
    if (!file.existsSync()) return null;
    final String script;
    try {
      script = file.readAsStringSync();
    } on FileSystemException {
      return null;
    }
    final meta = parseSourceMeta(script).meta;
    // 目录名和脚本里的标识对不上的不认。
    if (meta == null || meta.id != p.basename(dir.path)) return null;
    var state = const <String, Object?>{};
    final stateFile = File(p.join(dir.path, _stateName));
    if (stateFile.existsSync()) {
      try {
        final value = jsonDecode(stateFile.readAsStringSync());
        if (value is Map) state = value.cast<String, Object?>();
      } on Object {
        state = const {};
      }
    }
    final at = state['imported_at'];
    return InstalledSource(
      meta: meta,
      script: script,
      enabled: state['enabled'] == true,
      importedAt:
          (at is String ? DateTime.tryParse(at) : null) ??
          file.lastModifiedSync(),
      origin: state['origin'] as String?,
    );
  }

  /// 检查一份脚本，给出导入前要显示的内容。说明信息不合格时抛出
  /// [SourceRejected]。
  SourcePreview preview(String script) {
    final parsed = parseSourceMeta(script);
    final meta = parsed.meta;
    if (meta == null) throw SourceRejected(parsed.errors);
    return SourcePreview(meta: meta, script: script, installed: find(meta.id));
  }

  /// 保存一份脚本。已有同一个数据源时替换它，存储和登录状态保留；
  /// [enabled] 没有给时，新导入的启用，替换的保持原来的状态。
  InstalledSource install(String script, {String? origin, bool? enabled}) {
    final preview = this.preview(script);
    final dir = _dir(preview.meta.id)..createSync(recursive: true);
    final file = File(p.join(dir.path, _scriptName));
    final temp = File('${file.path}.tmp')
      ..writeAsStringSync(script, flush: true);
    temp.renameSync(file.path);
    _writeState(dir, {
      'enabled': enabled ?? preview.installed?.enabled ?? true,
      'imported_at': DateTime.now().toUtc().toIso8601String(),
      'origin': ?(origin ?? preview.installed?.origin),
    });
    return find(preview.meta.id)!;
  }

  void _writeState(Directory dir, Map<String, Object?> state) {
    final file = File(p.join(dir.path, _stateName));
    final temp = File('${file.path}.tmp')
      ..writeAsStringSync(jsonEncode(state), flush: true);
    temp.renameSync(file.path);
  }

  /// 启用或停用。
  void setEnabled(String id, bool enabled) {
    final source = find(id);
    if (source == null) return;
    _writeState(_dir(id), {
      'enabled': enabled,
      'imported_at': source.importedAt.toUtc().toIso8601String(),
      'origin': ?source.origin,
    });
  }

  /// 删除数据源，连同它的存储和登录状态。
  void remove(String id) {
    if (!RegExp(r'^[a-z0-9._-]+$').hasMatch(id) || id.contains('..')) return;
    final dir = _dir(id);
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  }

  /// 某个数据源自己的目录，放它的存储和登录状态。
  Directory dataDirectory(String id) => _dir(id);
}

/// 从网址下载一份数据源脚本。只接受 http 和 https，不超过 2 MB。
///
/// 失败时抛出 [SourceException]。
Future<String> downloadSourceScript(Uri url, HttpTransport http) async {
  if ((url.scheme != 'http' && url.scheme != 'https') || url.host.isEmpty) {
    throw SourceException(SourceErrorCode.unsupported, '网址要以 http 或 https 开头');
  }
  final reply = await http.send(
    HttpCall(url: url, timeout: const Duration(seconds: 30)),
    allow: (u) => u.scheme == 'http' || u.scheme == 'https',
  );
  if (reply.status != 200) {
    throw SourceException(
      SourceErrorCode.network,
      '下载失败：服务器返回 ${reply.status}',
    );
  }
  if (reply.body.length > sourceScriptLimit) {
    throw SourceException(SourceErrorCode.unsupported, '脚本文件超过 2 MB');
  }
  return utf8.decode(reply.body, allowMalformed: true);
}

/// 检查更新：下载 `@updateUrl` 指向的脚本，比已导入的版本新时返回它的预览，
/// 没有更新时返回空。
///
/// 下载到的脚本标识不同、说明信息不合格时抛出 [SourceRejected]；
/// 下载失败时抛出 [SourceException]。
Future<SourcePreview?> checkSourceUpdate(
  SourceRegistry registry,
  String id,
  HttpTransport http,
) async {
  final installed = registry.find(id);
  final url = installed?.meta.updateUrl;
  if (installed == null || url == null) return null;
  final script = await downloadSourceScript(url, http);
  final preview = registry.preview(script);
  if (preview.meta.id != id) {
    throw SourceRejected(['下载到的脚本是另一个数据源（${preview.meta.id}）']);
  }
  return preview.versionChange > 0 ? preview : null;
}

/// 把登录状态保存在文件里的 [CookieStore]。
class FileCookieStore implements CookieStore {
  FileCookieStore(this.file) {
    if (file.existsSync()) {
      try {
        final value = jsonDecode(file.readAsStringSync());
        if (value is List) {
          for (final item in value) {
            if (item is Map) {
              _memory.save(Uri.parse(item['url'] as String), [
                item['cookie'] as String,
              ]);
              _saved.add(item.cast<String, Object?>());
            }
          }
        }
      } on Object {
        _saved.clear();
      }
    }
  }

  final File file;
  final _memory = MemoryCookieStore();
  final _saved = <Map<String, Object?>>[];

  @override
  String? cookieHeader(Uri url) => _memory.cookieHeader(url);

  @override
  void save(Uri url, List<String> setCookies) {
    _memory.save(url, setCookies);
    final origin = url.replace(query: '', fragment: '').toString();
    for (final line in setCookies) {
      final name = line.split('=').first.trim();
      _saved.removeWhere(
        (s) =>
            s['url'] == origin && (s['cookie'] as String).startsWith('$name='),
      );
      // 会话 Cookie 也留着：数据源的登录状态要跨应用重启保留。
      _saved.add({'url': origin, 'cookie': line});
    }
    if (_saved.length > 500) _saved.removeRange(0, _saved.length - 500);
    _write();
  }

  void _write() {
    file.parent.createSync(recursive: true);
    final temp = File('${file.path}.tmp')
      ..writeAsStringSync(jsonEncode(_saved), flush: true);
    temp.renameSync(file.path);
  }

  @override
  void clear() {
    _memory.clear();
    _saved.clear();
    if (file.existsSync()) file.deleteSync();
  }
}
