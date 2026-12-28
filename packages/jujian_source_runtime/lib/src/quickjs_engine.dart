/// 用 QuickJS 实现的脚本引擎。
library;

import 'package:gg_quickjs/gg_quickjs.dart';

import 'script_engine.dart';

/// 基于 QuickJS 的 [ScriptEngine]。脚本环境里没有文件、网络、定时器和控制台。
class QuickJsEngine implements ScriptEngine {
  const QuickJsEngine();

  @override
  ScriptContext createContext({
    required int memoryLimit,
    required Duration sliceTimeout,
  }) => _QuickJsContext(
    JsRuntime(
      options: JsRuntimeOptions(
        memoryLimit: memoryLimit,
        timeout: sliceTimeout,
      ),
    ),
  );
}

ScriptException _convert(JsException e) => ScriptException(
  switch (e) {
    JsSyntaxError() => ScriptErrorKind.syntax,
    JsInterruptedError() => ScriptErrorKind.interrupted,
    JsOutOfMemoryError() => ScriptErrorKind.outOfMemory,
    JsStackOverflowError() => ScriptErrorKind.stackOverflow,
    _ => ScriptErrorKind.runtime,
  },
  e.name == 'Error' || e.message.isEmpty
      ? (e.message.isEmpty ? e.name : e.message)
      : '${e.name}: ${e.message}',
  stack: e.stack,
  line: e.line,
);

class _QuickJsContext implements ScriptContext {
  _QuickJsContext(this._runtime);

  final JsRuntime _runtime;

  @override
  void register(String name, HostFunction function) {
    _runtime.registerFunction(name, function);
  }

  @override
  Object? evaluate(String code, {String sourceUrl = 'script.js'}) {
    final Object? value;
    try {
      value = _runtime.evaluate(code, sourceUrl: sourceUrl);
    } on JsException catch (e) {
      throw _convert(e);
    }
    if (value is Future<Object?>) {
      return value.onError<JsException>((e, _) => throw _convert(e));
    }
    return value;
  }

  @override
  void interrupt() {
    if (!_runtime.isDisposed) _runtime.interrupt();
  }

  @override
  void dispose() {
    if (!_runtime.isDisposed) _runtime.dispose();
  }
}
