import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:jujian_app/src/services.dart';
import 'package:jujian_app/src/settings.dart';

/// 系统凭据存储不可用的机器。
class _NoSecretStore implements SecretStore {
  @override
  Future<String?> read(String key) => throw const SecretStoreUnavailable();

  @override
  Future<void> write(String key, String value) =>
      throw const SecretStoreUnavailable();
}

void main() {
  late Directory root;
  late AppServices services;

  setUp(() {
    root = Directory.systemTemp.createTempSync('jujian_mcp_test');
    services = AppServices.open(root, secrets: _NoSecretStore());
  });

  tearDown(() async {
    await services.dispose();
    root.deleteSync(recursive: true);
  });

  test('令牌没有地方保存时，服务不启动并说明原因', () async {
    await services.mcp.init();
    await services.mcp.setEnabled(true);

    final state = services.mcp.state;
    expect(state.running, isFalse);
    expect(state.noSecretStore, isTrue);
    expect(state.token, isNull);

    await services.mcp.setEnabled(false);
    expect(services.mcp.state.noSecretStore, isFalse);
  });
}
