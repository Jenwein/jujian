// 构建桌面应用，并把转接程序 jujian-mcp 放到应用可执行文件旁边。
// 在仓库根目录运行：dart run tool/build_app.dart <windows|linux|macos>
import 'dart:io';

const _app = 'apps/jujian_app';

/// 各系统上应用可执行文件所在的目录，相对于应用目录。
const _bundleDirs = {
  'windows': 'build/windows/x64/runner/Release',
  'linux': 'build/linux/x64/release/bundle',
  'macos': 'build/macos/Build/Products/Release/jujian_app.app/Contents/MacOS',
};

Future<bool> _run(String exe, List<String> args, {String? dir}) async {
  final p = await Process.start(
    exe,
    args,
    workingDirectory: dir,
    runInShell: true,
    mode: ProcessStartMode.inheritStdio,
  );
  return await p.exitCode == 0;
}

Future<void> main(List<String> args) async {
  final platform = args.isEmpty ? '' : args.first;
  final bundle = _bundleDirs[platform];
  if (bundle == null) {
    stderr.writeln('用法：dart run tool/build_app.dart <windows|linux|macos>');
    exitCode = 64;
    return;
  }
  if (!await _run('flutter', ['build', platform, '--release'], dir: _app)) {
    exitCode = 1;
    return;
  }
  final name = platform == 'windows' ? 'jujian-mcp.exe' : 'jujian-mcp';
  final target = '$_app/$bundle/$name';
  final compiled = await _run('dart', [
    'compile',
    'exe',
    'tools/jujian_mcp_bridge/bin/jujian_mcp.dart',
    '-o',
    target,
  ]);
  if (!compiled) {
    exitCode = 1;
    return;
  }
  stdout.writeln('构建完成：$_app/$bundle');
}
