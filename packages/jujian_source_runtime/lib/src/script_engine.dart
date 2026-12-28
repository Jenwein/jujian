/// 脚本引擎的接口。数据源运行环境只通过它执行脚本，底层组件可以更换。
library;

import 'dart:async';

/// 宿主提供给脚本的函数。返回 [Future] 时脚本得到一个 promise。
///
/// 参数和返回值只用 JSON 能表示的内容，以及字节数组。
typedef HostFunction = FutureOr<Object?> Function(List<Object?> args);

/// 脚本出错的种类。
enum ScriptErrorKind {
  /// 脚本的语法不对。
  syntax,

  /// 脚本执行时抛出了错误。
  runtime,

  /// 脚本连续占用处理器太久，被中断。
  interrupted,

  /// 脚本用掉的内存超过上限。
  outOfMemory,

  /// 调用层数太深。
  stackOverflow,
}

/// 脚本执行时出的错。
class ScriptException implements Exception {
  ScriptException(this.kind, this.message, {this.stack, this.line});

  final ScriptErrorKind kind;
  final String message;
  final String? stack;
  final int? line;

  @override
  String toString() => line == null ? message : '$message（第 $line 行）';
}

/// 创建脚本环境的工厂。
abstract interface class ScriptEngine {
  /// 新建一个独立的脚本环境。环境之间互相看不到对方的任何内容。
  ///
  /// [memoryLimit] 是内存上限，字节；[sliceTimeout] 是脚本一次连续执行
  /// 最多占用处理器的时间，等待宿主函数的时间不算在内。
  ScriptContext createContext({
    required int memoryLimit,
    required Duration sliceTimeout,
  });
}

/// 一个独立的脚本环境。除了 [register] 登记的函数，脚本接触不到外界。
abstract interface class ScriptContext {
  /// 在脚本的全局里登记一个宿主函数。
  void register(String name, HostFunction function);

  /// 执行一段代码并返回结果。结果是 promise 时返回 [Future]。
  ///
  /// 出错时抛出 [ScriptException]。
  Object? evaluate(String code, {String sourceUrl});

  /// 中断正在执行的脚本。
  void interrupt();

  /// 释放环境。之后不能再使用。
  void dispose();
}
