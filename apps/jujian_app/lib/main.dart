import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import 'src/app.dart';
import 'src/browser.dart';
import 'src/services.dart';
import 'src/settings.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final root = defaultDataRoot();
  final services = AppServices.open(
    root,
    browser: WebviewBrowserHost(Directory(p.join(root.path, 'sources'))),
  );
  await services.mcp.init();
  unawaited(services.map.init());
  await services.ai.init();
  for (final project in services.workbench.projects()) {
    unawaited(services.images.hashProject(project.id));
  }
  runApp(
    ProviderScope(
      overrides: [servicesProvider.overrideWithValue(services)],
      child: const JujianApp(),
    ),
  );
}
