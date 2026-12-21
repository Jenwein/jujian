import 'package:material_ui/material_ui.dart';

import 'src/strings.dart';

void main() {
  runApp(const JujianApp());
}

class JujianApp extends StatelessWidget {
  const JujianApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: S.appName,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF2F6F5E)),
      ),
      home: const Scaffold(body: Center(child: Text(S.appTagline))),
    );
  }
}
