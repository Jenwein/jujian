import 'dart:io';

import 'package:jujian_source_cli/jujian_source_cli.dart';

Future<void> main(List<String> arguments) async {
  exitCode = await runCli(arguments, out: stdout, err: stderr);
  await stdout.flush();
}
