// 提交前的检查：格式、静态分析和各个包的测试。
// 在仓库根目录运行：dart run tool/verify.dart
import 'dart:io';

/// 有测试的包，以及各自用哪个命令跑测试。
const _packages = {
  'packages/jujian_core': 'dart',
  'packages/jujian_store': 'dart',
  'packages/jujian_ai': 'dart',
  'packages/jujian_map': 'dart',
  'packages/jujian_mcp': 'dart',
  'packages/jujian_source_runtime': 'dart',
  'tools/jujian_mcp_bridge': 'dart',
  'tools/jujian_source_cli': 'dart',
  'apps/jujian_app': 'flutter',
};

Future<bool> _run(
  String title,
  String exe,
  List<String> args, {
  String? dir,
}) async {
  stdout.writeln('== $title');
  final p = await Process.start(
    exe,
    args,
    workingDirectory: dir,
    runInShell: true,
    mode: ProcessStartMode.inheritStdio,
  );
  return await p.exitCode == 0;
}

Future<void> main() async {
  final failed = <String>[];
  Future<void> step(
    String title,
    String exe,
    List<String> args, {
    String? dir,
  }) async {
    if (!await _run(title, exe, args, dir: dir)) failed.add(title);
  }

  await step('格式', 'dart', [
    'format',
    '--output=none',
    '--set-exit-if-changed',
    '.',
  ]);
  await step('静态分析', 'flutter', ['analyze']);
  for (final e in _packages.entries) {
    await step('测试 ${e.key}', e.value, [
      'test',
      '--reporter=failures-only',
    ], dir: e.key);
  }
  if (failed.isEmpty) {
    stdout.writeln('全部通过');
  } else {
    stdout.writeln('没有通过：${failed.join('、')}');
    exitCode = 1;
  }
}
