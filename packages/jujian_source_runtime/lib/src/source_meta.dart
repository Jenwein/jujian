/// 数据源的说明信息：脚本文件开头注释块的解析和检查。
library;

import 'package:jujian_core/jujian_core.dart';

import 'domains.dart';

/// 居见支持的数据源协议版本。
const sourceProtocolVersion = 1;

/// 两次网络请求之间的最小间隔，没有写 `@interval` 时的取值，毫秒。
const defaultSourceIntervalMs = 1000;

/// `@interval` 允许的最小取值，毫秒。
const minSourceIntervalMs = 200;

/// 脚本文件的大小上限，字符数。
const sourceScriptLimit = 2 * 1024 * 1024;

const _startMark = '==JujianSource==';
const _endMark = '==/JujianSource==';

/// 数据源是否需要登录。
enum SourceLogin {
  none('none'),
  optional('optional'),
  required('required');

  const SourceLogin(this.code);
  final String code;
}

/// 语义化版本号，用来比较数据源的新旧。
class SourceVersion implements Comparable<SourceVersion> {
  SourceVersion._(this.text, this._numbers, this._pre);

  static final _pattern = RegExp(
    r'^(\d{1,9})\.(\d{1,9})\.(\d{1,9})(?:-([0-9A-Za-z.-]+))?(?:\+[0-9A-Za-z.-]+)?$',
  );

  /// 解析版本号；写法不合格时返回空。
  static SourceVersion? parse(String value) {
    final text = value.trim();
    final m = _pattern.firstMatch(text);
    if (m == null) return null;
    final pre = m.group(4);
    if (pre != null && pre.split('.').any((part) => part.isEmpty)) return null;
    return SourceVersion._(text, [
      for (var i = 1; i <= 3; i++) int.parse(m.group(i)!),
    ], pre?.split('.') ?? const []);
  }

  /// 版本号的原文。
  final String text;
  final List<int> _numbers;
  final List<String> _pre;

  @override
  int compareTo(SourceVersion other) {
    for (var i = 0; i < 3; i++) {
      final c = _numbers[i].compareTo(other._numbers[i]);
      if (c != 0) return c;
    }
    // 带预发布标记的版本比不带的旧。
    if (_pre.isEmpty || other._pre.isEmpty) {
      return (_pre.isEmpty ? 1 : 0) - (other._pre.isEmpty ? 1 : 0);
    }
    for (var i = 0; i < _pre.length && i < other._pre.length; i++) {
      final a = _pre[i], b = other._pre[i];
      final na = int.tryParse(a), nb = int.tryParse(b);
      final int c;
      if (na != null && nb != null) {
        c = na.compareTo(nb);
      } else if (na != null) {
        c = -1;
      } else if (nb != null) {
        c = 1;
      } else {
        c = a.compareTo(b);
      }
      if (c != 0) return c;
    }
    return _pre.length.compareTo(other._pre.length);
  }

  @override
  bool operator ==(Object other) =>
      other is SourceVersion && compareTo(other) == 0;

  @override
  int get hashCode => Object.hash(Object.hashAll(_numbers), _pre.join('.'));

  @override
  String toString() => text;
}

/// 一个数据源的说明信息。
class SourceMeta {
  SourceMeta({
    required this.id,
    required this.name,
    required this.version,
    required this.protocol,
    required this.cities,
    required this.domains,
    required this.login,
    this.author,
    this.description,
    this.matches = const [],
    this.intervalMs = defaultSourceIntervalMs,
    this.updateUrl,
  });

  /// 全局唯一标识，反向域名形式。
  final String id;
  final String name;
  final SourceVersion version;
  final int protocol;
  final String? author;
  final String? description;

  /// 覆盖的城市行政区划代码；为空表示不限城市。
  final List<String> cities;

  /// 脚本会访问的域名，包含各自的子域名。
  final List<String> domains;

  /// 本数据源能解析的链接模式。
  final List<UrlPattern> matches;
  final SourceLogin login;

  /// 两次网络请求之间的最小间隔，毫秒。
  final int intervalMs;
  final Uri? updateUrl;

  /// 是否不限城市。
  bool get allCities => cities.isEmpty;

  /// 是否覆盖 [cityCode] 这个城市。
  bool coversCity(String cityCode) => allCities || cities.contains(cityCode);

  /// 能不能解析 [url] 这条链接。
  bool matchesUrl(String url) => matches.any((p) => p.matches(url));

  /// 数据源能不能访问 [url]。
  bool allowsUrl(Uri url) => urlAllowed(url, domains);

  /// 交给脚本的 `jujian.source`。
  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'version': version.text,
    'protocol': protocol,
    if (author != null) 'author': author,
    if (description != null) 'description': description,
    'cities': allCities ? ['*'] : cities,
    'domains': domains,
    'match': [for (final p in matches) p.pattern],
    'login': login.code,
    'interval': intervalMs,
    if (updateUrl != null) 'updateUrl': updateUrl.toString(),
  };
}

/// 解析说明信息的结果。有错误时 [meta] 为空。
class SourceMetaResult {
  SourceMetaResult(this.meta, this.errors, this.warnings);

  final SourceMeta? meta;

  /// 不合格的地方，有任何一条数据源就不能导入。
  final List<String> errors;

  /// 不影响导入的问题。
  final List<String> warnings;

  bool get ok => meta != null;
}

final _idPattern = RegExp(r'^[a-z0-9][a-z0-9_-]*(\.[a-z0-9][a-z0-9_-]*)+$');
final _linePattern = RegExp(r'^//\s*@([A-Za-z]+)(?:\s+(.*))?$');
final _cityPattern = RegExp(r'^\d{6}$');

const _single = {
  'id',
  'name',
  'version',
  'protocol',
  'author',
  'description',
  'cities',
  'domains',
  'login',
  'interval',
  'updateUrl',
};

/// 从脚本文件的内容里解析说明信息。
SourceMetaResult parseSourceMeta(String script) {
  final errors = <String>[];
  final warnings = <String>[];
  SourceMetaResult fail(String message) =>
      SourceMetaResult(null, [...errors, message], warnings);

  if (script.length > sourceScriptLimit) {
    return fail(tr('脚本文件超过 2 MB', 'The script file is larger than 2 MB'));
  }
  var text = script;
  if (text.startsWith('\uFEFF')) text = text.substring(1);
  final lines = text.split(RegExp(r'\r\n|\r|\n'));

  // 说明信息在文件开头：它前面只能有空行和注释。
  var start = -1;
  for (var i = 0; i < lines.length; i++) {
    final line = lines[i].trim();
    if (line.isEmpty) continue;
    if (!line.startsWith('//')) break;
    if (line.substring(2).trim() == _startMark) {
      start = i;
      break;
    }
  }
  if (start < 0) {
    return fail(
      tr(
        '文件开头没有说明信息（以 // ==JujianSource== 开始的注释块）',
        'No source header at the top of the file '
            '(a comment block starting with // ==JujianSource==)',
      ),
    );
  }

  final values = <String, String>{};
  final matchLines = <String>[];
  var closed = false;
  for (var i = start + 1; i < lines.length; i++) {
    final line = lines[i].trim();
    if (line.isEmpty) continue;
    if (!line.startsWith('//')) break;
    final body = line.substring(2).trim();
    if (body == _endMark) {
      closed = true;
      break;
    }
    if (body.isEmpty) continue;
    final m = _linePattern.firstMatch(line);
    if (m == null) {
      warnings.add(
        tr(
          '第 ${i + 1} 行不是“// @项 内容”的写法，已忽略',
          'Line ${i + 1} is not in the form "// @key value"; ignored',
        ),
      );
      continue;
    }
    final key = m.group(1)!;
    final value = (m.group(2) ?? '').trim();
    if (key == 'match') {
      if (value.isNotEmpty) matchLines.add(value);
    } else if (!_single.contains(key)) {
      warnings.add(tr('不认识的项 @$key，已忽略', 'Unknown key @$key; ignored'));
    } else if (values.containsKey(key)) {
      errors.add(tr('@$key 写了不止一次', '@$key appears more than once'));
    } else {
      values[key] = value;
    }
  }
  if (!closed) {
    return fail(
      tr(
        '说明信息没有以 // ==/JujianSource== 结束',
        'The source header is not closed with // ==/JujianSource==',
      ),
    );
  }

  String? required(String key) {
    final value = values[key];
    if (value == null || value.isEmpty) {
      errors.add(tr('缺少必填的 @$key', 'Missing required @$key'));
      return null;
    }
    return value;
  }

  String? limited(String key, String? value, int limit) {
    if (value == null || value.isEmpty) return null;
    if (value.length > limit) {
      errors.add(
        tr('@$key 超过 $limit 个字', '@$key is longer than $limit characters'),
      );
      return null;
    }
    return value;
  }

  List<String> listOf(String value) => [
    for (final part in value.split(','))
      if (part.trim().isNotEmpty) part.trim(),
  ];

  final id = required('id');
  if (id != null && (id.length > 100 || !_idPattern.hasMatch(id))) {
    errors.add(
      tr(
        '@id 要写成反向域名的形式，只用小写字母、数字、短横线和下划线，例如 com.example.demo',
        '@id must be a reverse domain name using lowercase letters, digits, '
            'hyphens and underscores, e.g. com.example.demo',
      ),
    );
  }

  final name = limited('name', required('name'), 100);

  final versionText = required('version');
  final version = versionText == null ? null : SourceVersion.parse(versionText);
  if (versionText != null && version == null) {
    errors.add(
      tr(
        '@version 要写成语义化版本号，例如 1.0.0',
        '@version must be a semantic version, e.g. 1.0.0',
      ),
    );
  }

  final protocolText = required('protocol');
  final protocol = protocolText == null ? null : int.tryParse(protocolText);
  if (protocolText != null) {
    if (protocol == null || protocol < 1) {
      errors.add(tr('@protocol 要写成整数', '@protocol must be an integer'));
    } else if (protocol > sourceProtocolVersion) {
      errors.add(
        tr(
          '这个数据源使用协议版本 $protocol，当前的居见只支持到 $sourceProtocolVersion，'
              '需要更新居见',
          'This source uses protocol $protocol; this version of Jujian '
              'supports up to $sourceProtocolVersion. Update Jujian',
        ),
      );
    }
  }

  final citiesText = required('cities');
  final cities = <String>[];
  if (citiesText != null) {
    final parts = listOf(citiesText);
    if (parts.isEmpty) {
      errors.add(tr('缺少必填的 @cities', 'Missing required @cities'));
    } else if (parts.contains('*')) {
      if (parts.length > 1) {
        errors.add(
          tr(
            '@cities 写了 * 就不要再写城市代码',
            '@cities must not list city codes together with *',
          ),
        );
      }
    } else {
      for (final part in parts) {
        if (!_cityPattern.hasMatch(part)) {
          errors.add(
            tr(
              '@cities 里的“$part”不是 6 位的行政区划代码',
              '"$part" in @cities is not a 6-digit region code',
            ),
          );
        } else if (!cities.contains(part)) {
          cities.add(part);
        }
      }
    }
  }

  final domainsText = required('domains');
  final domains = <String>[];
  if (domainsText != null) {
    final parts = listOf(domainsText);
    if (parts.isEmpty) {
      errors.add(tr('缺少必填的 @domains', 'Missing required @domains'));
    }
    for (final part in parts) {
      final domain = cleanDomain(part);
      if (domain == null) {
        errors.add(
          tr(
            '@domains 里的“$part”不是域名；只写域名本身，例如 example.com',
            '"$part" in @domains is not a domain name; write the bare domain, '
                'e.g. example.com',
          ),
        );
      } else if (!domains.contains(domain)) {
        domains.add(domain);
      }
    }
  }

  final matches = <UrlPattern>[];
  for (final line in matchLines) {
    final pattern = UrlPattern.parse(line);
    if (pattern == null) {
      errors.add(
        tr(
          '@match 的“$line”不是合格的链接模式；要写完整的网址，主机名里不能用 *',
          '"$line" in @match is not a valid URL pattern; write a full URL '
              'with no * in the host name',
        ),
      );
    } else {
      matches.add(pattern);
    }
  }

  final loginText = required('login');
  SourceLogin? login;
  if (loginText != null) {
    login = SourceLogin.values.where((v) => v.code == loginText).firstOrNull;
    if (login == null) {
      errors.add(
        tr(
          '@login 只能是 none、optional 或 required',
          '@login must be none, optional or required',
        ),
      );
    }
  }

  var intervalMs = defaultSourceIntervalMs;
  final intervalText = values['interval'];
  if (intervalText != null && intervalText.isNotEmpty) {
    final parsed = int.tryParse(intervalText);
    if (parsed == null || parsed < 0 || parsed > 3600000) {
      errors.add(
        tr(
          '@interval 要写成毫秒数，不超过 3600000',
          '@interval must be a number of milliseconds, at most 3600000',
        ),
      );
    } else if (parsed < minSourceIntervalMs) {
      intervalMs = minSourceIntervalMs;
      warnings.add(
        tr(
          '@interval 小于 $minSourceIntervalMs，按 $minSourceIntervalMs 毫秒执行',
          '@interval is below $minSourceIntervalMs; '
              '$minSourceIntervalMs ms is used',
        ),
      );
    } else {
      intervalMs = parsed;
    }
  }

  Uri? updateUrl;
  final updateText = values['updateUrl'];
  if (updateText != null && updateText.isNotEmpty) {
    final uri = updateText.length > 2000 ? null : Uri.tryParse(updateText);
    if (uri == null ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        (uri.scheme != 'http' && uri.scheme != 'https')) {
      errors.add(
        tr(
          '@updateUrl 要写成 http 或 https 的网址',
          '@updateUrl must be an http or https URL',
        ),
      );
    } else {
      updateUrl = uri;
    }
  }

  final author = limited('author', values['author'], 100);
  final description = limited('description', values['description'], 500);

  if (errors.isNotEmpty) return SourceMetaResult(null, errors, warnings);
  return SourceMetaResult(
    SourceMeta(
      id: id!,
      name: name!,
      version: version!,
      protocol: protocol!,
      author: author,
      description: description,
      cities: List.unmodifiable(cities),
      domains: List.unmodifiable(domains),
      matches: List.unmodifiable(matches),
      login: login!,
      intervalMs: intervalMs,
      updateUrl: updateUrl,
    ),
    errors,
    warnings,
  );
}
