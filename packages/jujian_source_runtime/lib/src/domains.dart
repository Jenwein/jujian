/// 域名限制和链接匹配：数据源只能访问声明的域名，粘贴的链接按 `@match` 找数据源。
library;

final _label = RegExp(r'^[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?$');

/// 把一个声明的域名写成统一形式；不是合格的域名时返回空。
///
/// 合格的域名是至少两段的主机名，不带协议、端口、路径和通配符。
String? cleanDomain(String value) {
  final text = value.trim().toLowerCase();
  if (text.isEmpty || text.length > 253) return null;
  final labels = text.split('.');
  if (labels.length < 2) return null;
  for (final label in labels) {
    if (!_label.hasMatch(label)) return null;
  }
  // 最后一段全是数字的是 IP 地址，不算域名。
  if (RegExp(r'^\d+$').hasMatch(labels.last)) return null;
  return text;
}

/// [host] 是否在 [domains] 声明的范围里：等于其中一个域名，或是它的子域名。
bool hostAllowed(String host, Iterable<String> domains) {
  var h = host.toLowerCase();
  if (h.endsWith('.')) h = h.substring(0, h.length - 1);
  if (h.isEmpty) return false;
  for (final domain in domains) {
    if (h == domain || h.endsWith('.$domain')) return true;
  }
  return false;
}

/// 数据源能不能访问 [url]：只允许 http 和 https，主机在声明的域名里，
/// 网址里不带用户名和密码。
bool urlAllowed(Uri url, Iterable<String> domains) {
  if (url.scheme != 'http' && url.scheme != 'https') return false;
  if (url.userInfo.isNotEmpty) return false;
  return hostAllowed(url.host, domains);
}

/// `@match` 里的一条链接模式，`*` 匹配任意一段字符。
class UrlPattern {
  UrlPattern._(this.pattern, this._regex, this.host);

  /// 解析一条模式；写法不合格时返回空。
  ///
  /// 模式是完整的 http 或 https 网址，主机名里不能有通配符。
  static UrlPattern? parse(String value) {
    final text = value.trim();
    if (text.isEmpty || text.length > 2000) return null;
    final m = RegExp(r'^(https?)://([^/?#*]+)(.*)$').firstMatch(text);
    if (m == null) return null;
    final host = cleanDomain(m.group(2)!);
    if (host == null) return null;
    final rest = m.group(3)!;
    final tail = rest.isEmpty ? '/' : rest;
    final body = tail.split('*').map(RegExp.escape).join('.*');
    final regex = RegExp(
      '^${m.group(1)}://${RegExp.escape(host)}$body\$',
      caseSensitive: true,
    );
    return UrlPattern._(text, regex, host);
  }

  /// 模式的原文。
  final String pattern;

  /// 模式里的主机名。
  final String host;

  final RegExp _regex;

  /// [url] 是否符合这条模式。协议和主机名不分大小写，其余部分区分。
  bool matches(String url) {
    final uri = Uri.tryParse(url.trim());
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) return false;
    if (uri.userInfo.isNotEmpty || uri.hasPort) return false;
    final path = uri.path.isEmpty ? '/' : uri.path;
    final query = uri.hasQuery ? '?${uri.query}' : '';
    final fragment = uri.hasFragment ? '#${uri.fragment}' : '';
    return _regex.hasMatch(
      '${uri.scheme}://${uri.host.toLowerCase()}$path$query$fragment',
    );
  }

  @override
  String toString() => pattern;
}
