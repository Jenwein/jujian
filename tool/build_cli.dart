// 构建命令行工具 jujian-source。
// 在仓库根目录运行：dart run tool/build_cli.dart
// 产物在 build/jujian-source/：bin/ 里是可执行文件，lib/ 里是它要用的脚本引擎，
// 两个目录要放在一起分发。
import 'dart:io';

const _output = 'build/jujian-source';

Future<void> main() async {
  final out = Directory(_output);
  if (out.existsSync()) out.deleteSync(recursive: true);
  final p = await Process.start(
    'dart',
    [
      'build',
      'cli',
      '--target',
      'bin/jujian_source.dart',
      '-o',
      '../../$_output/work',
    ],
    workingDirectory: 'tools/jujian_source_cli',
    runInShell: true,
    mode: ProcessStartMode.inheritStdio,
  );
  if (await p.exitCode != 0) {
    exitCode = 1;
    return;
  }
  final bundle = Directory('$_output/work/bundle');
  for (final dir in bundle.listSync().whereType<Directory>()) {
    dir.renameSync(
      '$_output/${dir.uri.pathSegments.lastWhere((s) => s.isNotEmpty)}',
    );
  }
  Directory('$_output/work').deleteSync(recursive: true);
  final suffix = Platform.isWindows ? '.exe' : '';
  File('$_output/bin/jujian_source$suffix')
      .renameSync('$_output/bin/jujian-source$suffix');
  stdout.writeln('构建完成：$_output/bin/jujian-source$suffix');
}
