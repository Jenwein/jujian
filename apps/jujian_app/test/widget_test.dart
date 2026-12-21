import 'package:flutter_test/flutter_test.dart';
import 'package:jujian_app/main.dart';
import 'package:jujian_app/src/strings.dart';

void main() {
  testWidgets('应用可以启动', (tester) async {
    await tester.pumpWidget(const JujianApp());
    expect(find.text(S.appTagline), findsOneWidget);
  });
}
