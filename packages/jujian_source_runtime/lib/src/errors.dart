/// 数据源调用失败时的错误。
library;

/// 错误代码。前七个由数据源脚本通过 `jujian.Error` 报告，其余由居见报告。
abstract final class SourceErrorCode {
  static const needLogin = 'NEED_LOGIN';
  static const needVerification = 'NEED_VERIFICATION';
  static const rateLimited = 'RATE_LIMITED';
  static const notFound = 'NOT_FOUND';
  static const parseError = 'PARSE_ERROR';
  static const network = 'NETWORK';
  static const unsupported = 'UNSUPPORTED';

  /// 调用超过了时间上限。
  static const timeout = 'TIMEOUT';

  /// 脚本自身出错：语法错误、没有捕获的异常、内存超限。
  static const scriptError = 'SCRIPT_ERROR';

  /// 脚本返回的内容不符合协议。
  static const badResult = 'BAD_RESULT';

  /// 脚本可以报告的代码。
  static const fromScript = {
    needLogin,
    needVerification,
    rateLimited,
    notFound,
    parseError,
    network,
    unsupported,
  };
}

/// 一次数据源调用的失败。
class SourceException implements Exception {
  SourceException(this.code, this.message, {this.stack});

  /// [SourceErrorCode] 里的一个代码。
  final String code;
  final String message;

  /// 脚本里的调用栈，有的话。
  final String? stack;

  @override
  String toString() => '$code: $message';
}
