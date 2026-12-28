/// 内置浏览器的接口。登录窗口和后台页面由它管理，每个数据源的登录状态互相独立。
library;

/// 登录窗口的参数。
class BrowserLoginRequest {
  BrowserLoginRequest({required this.url, this.successUrlPattern});

  /// 登录页的网址。
  final Uri url;

  /// 网址符合这个模式时算登录成功，`*` 匹配任意一段字符。
  final String? successUrlPattern;
}

/// 后台页面加载网址的参数。
class BrowserPageRequest {
  BrowserPageRequest({
    required this.url,
    this.waitFor,
    this.evaluate,
    required this.timeout,
  });

  final Uri url;

  /// 等这个 CSS 选择器对应的元素出现。
  final String? waitFor;

  /// 元素出现后在页面内执行的代码，结果要是字符串。
  final String? evaluate;
  final Duration timeout;
}

/// 在后台页面的环境里发请求的参数。
class BrowserFetchRequest {
  BrowserFetchRequest({
    required this.pageUrl,
    required this.url,
    required this.method,
    this.headers = const {},
    this.body,
    required this.timeout,
  });

  /// 先加载的页面。
  final Uri pageUrl;
  final Uri url;
  final String method;
  final Map<String, String> headers;
  final String? body;
  final Duration timeout;
}

/// 内置浏览器。各方法里的 [sourceId] 决定使用哪个数据源的登录状态；
/// [allow] 判断一个网址是否在数据源声明的域名里，不允许的网址不加载。
abstract interface class BrowserHost {
  /// 打开登录窗口，用户自己登录。登录成功返回真，用户关掉窗口返回假。
  Future<bool> login(
    String sourceId,
    BrowserLoginRequest request, {
    required bool Function(Uri url) allow,
  });

  /// 在后台页面里加载网址，返回 [BrowserPageRequest.evaluate] 的结果；
  /// 没有写 `evaluate` 时返回页面的 HTML。
  Future<String> fetchPage(
    String sourceId,
    BrowserPageRequest request, {
    required bool Function(Uri url) allow,
  });

  /// 在后台页面的环境里发请求，返回响应的状态码和正文。
  Future<({int status, String body})> pageRequest(
    String sourceId,
    BrowserFetchRequest request, {
    required bool Function(Uri url) allow,
  });

  /// 把后台页面显示出来让用户完成人机验证。完成返回真，用户关掉返回假。
  Future<bool> verify(String sourceId, {required bool Function(Uri url) allow});

  /// 清除 [sourceId] 在内置浏览器里的登录状态和缓存。
  Future<void> clearData(String sourceId);
}
