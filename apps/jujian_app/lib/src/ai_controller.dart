import 'dart:async';

import 'package:jujian_ai/jujian_ai.dart';

import 'settings.dart';

const _keyName = 'ai_key';

/// 内置 AI 在应用里的状态。
class AiState {
  const AiState({
    required this.configured,
    required this.baseUrl,
    required this.model,
    this.noSecretStore = false,
  });

  /// 地址、模型和密钥是否都填了。
  final bool configured;
  final String baseUrl;
  final String model;

  /// 系统凭据存储不可用，密钥没有地方保存。
  final bool noSecretStore;
}

/// 应用里的内置 AI：保管地址、模型和密钥，按配置建立服务商。
class AiController {
  AiController(
    this._settings,
    this._secrets, {
    AiProvider Function(String baseUrl, String model, String key)? create,
  }) : _create =
           create ??
           ((baseUrl, model, key) => OpenAiCompatibleProvider(
             baseUrl: baseUrl,
             model: model,
             apiKey: key,
           ));

  final AppSettings _settings;
  final SecretStore _secrets;
  final AiProvider Function(String baseUrl, String model, String key) _create;
  final _states = StreamController<AiState>.broadcast();
  AiProvider? _provider;
  String? _key;
  bool _noSecretStore = false;

  Stream<AiState> get states => _states.stream;

  AiState get state => AiState(
    configured: _provider != null,
    baseUrl: _settings.aiBaseUrl,
    model: _settings.aiModel,
    noSecretStore: _noSecretStore,
  );

  /// 三个功能；没有配置好时为空。
  AiFeatures? get features => _provider == null ? null : AiFeatures(_provider!);

  /// 应用启动时调用：读出密钥。
  Future<void> init() async {
    try {
      _key = await _secrets.read(_keyName);
    } on Object {
      _key = null;
    }
    _rebuild();
  }

  void _rebuild() {
    final old = _provider;
    if (old is OpenAiCompatibleProvider) old.close();
    _provider = null;
    final key = _key?.trim() ?? '';
    final base = _settings.aiBaseUrl;
    final model = _settings.aiModel;
    if (key.isNotEmpty && base.isNotEmpty && model.isNotEmpty) {
      try {
        _provider = _create(base, model, key);
      } on AiException {
        // 地址写得不对时按没有配置处理，保存时已经提示过。
      }
    }
    if (!_states.isClosed) _states.add(state);
  }

  /// 保存地址和模型；[key] 不为空时一并换掉密钥。返回出了什么问题，
  /// 没有问题时为空。
  Future<String?> save({
    required String baseUrl,
    required String model,
    String? key,
  }) async {
    final base = baseUrl.trim();
    try {
      OpenAiCompatibleProvider.endpointOf(base);
    } on AiException catch (e) {
      return e.message;
    }
    final newKey = key?.trim() ?? '';
    if (newKey.isNotEmpty) {
      try {
        await _secrets.write(_keyName, newKey);
      } on SecretStoreUnavailable {
        _noSecretStore = true;
        _rebuild();
        return null;
      }
      _noSecretStore = false;
      _key = newKey;
    }
    _settings.setAi(base, model.trim());
    _rebuild();
    return null;
  }

  /// 清除密钥，地址和模型保留。
  Future<void> clearKey() async {
    try {
      await _secrets.write(_keyName, '');
    } on SecretStoreUnavailable {
      // 本来就没有保存下来。
    }
    _key = null;
    _rebuild();
  }

  /// 发一个最小的请求确认配置可用。返回出了什么问题，没有问题时为空。
  Future<String?> test() async {
    final ai = features;
    if (ai == null) return null;
    try {
      await ai.ping();
      return null;
    } on AiException catch (e) {
      return e.message;
    }
  }

  Future<void> dispose() async {
    final old = _provider;
    if (old is OpenAiCompatibleProvider) old.close();
    await _states.close();
  }
}
