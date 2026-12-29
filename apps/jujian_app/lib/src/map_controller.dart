import 'dart:async';

import 'package:jujian_core/jujian_core.dart';
import 'package:jujian_map/jujian_map.dart';
import 'package:jujian_store/jujian_store.dart';

import 'settings.dart';

const _keyName = 'amap_key';

/// 地图服务在应用里的状态。
class MapState {
  const MapState({
    required this.configured,
    this.running = false,
    this.error,
    this.notes = const [],
    this.noSecretStore = false,
  });

  /// 是否填了密钥。
  final bool configured;

  /// 是否正在计算。
  final bool running;

  /// 最近一次计算遇到的错误，给用户看的说明。
  final String? error;

  /// 最近一次计算里没有算出来的项。
  final List<String> notes;

  /// 系统凭据存储不可用，密钥没有地方保存。
  final bool noSecretStore;
}

/// 应用里的地图服务：保管密钥，在数据变化后自动补全位置、地铁站和通勤时长。
class MapController {
  MapController(
    this._workbench,
    this._secrets, {
    MapService Function(String key)? create,
    this.debounce = const Duration(milliseconds: 800),
  }) : _create = create ?? AmapService.new;

  final Workbench _workbench;
  final SecretStore _secrets;
  final MapService Function(String key) _create;

  /// 数据变化之后等多久开始计算，把连续的修改合成一次。
  final Duration debounce;

  final _states = StreamController<MapState>.broadcast();
  StreamSubscription<void>? _changes;
  Timer? _timer;
  MapService? _service;
  MapAutomation? _automation;
  Future<void>? _current;
  bool _again = false;
  bool _disposed = false;

  /// 密钥无效或用量超限之后停下自动计算，等用户换密钥或者手动重试。
  bool _halted = false;
  String? _error;
  List<String> _notes = const [];
  bool _noSecretStore = false;

  Stream<MapState> get states => _states.stream;

  MapState get state => MapState(
    configured: _automation != null,
    running: _current != null,
    error: _error,
    notes: _notes,
    noSecretStore: _noSecretStore,
  );

  void _emit() {
    if (!_disposed) _states.add(state);
  }

  /// 应用启动时调用：读出密钥，有密钥就开始自动补全。
  Future<void> init() async {
    String? key;
    try {
      key = await _secrets.read(_keyName);
    } on Object {
      key = null;
    }
    _use(key);
    _changes = _workbench.store.changes.listen((_) => _schedule());
    _schedule();
    _emit();
  }

  void _use(String? key) {
    final old = _service;
    if (old is AmapService) old.close();
    final trimmed = key?.trim() ?? '';
    _service = trimmed.isEmpty ? null : _create(trimmed);
    _automation = _service == null
        ? null
        : MapAutomation(_workbench, _service!);
    _halted = false;
    _error = null;
    _notes = const [];
  }

  /// 保存密钥并立即试用；[key] 为空时清除。返回密钥是否保存下来。
  Future<bool> setKey(String? key) async {
    final trimmed = key?.trim() ?? '';
    try {
      await _secrets.write(_keyName, trimmed);
    } on SecretStoreUnavailable {
      _noSecretStore = true;
      _emit();
      return false;
    }
    _noSecretStore = false;
    _use(trimmed);
    _emit();
    await retry();
    return true;
  }

  void _schedule() {
    if (_automation == null || _halted || _disposed) return;
    _timer?.cancel();
    _timer = Timer(debounce, () => unawaited(_runAll()));
  }

  /// 立即把进行中的项目全部补全一遍，出过错的也重新试。
  Future<void> retry() {
    _halted = false;
    _timer?.cancel();
    return _runAll();
  }

  Future<void> _runAll() async {
    final automation = _automation;
    if (automation == null || _disposed) return;
    if (_current != null) {
      _again = true;
      return _current;
    }
    final run = _guard(() async {
      final notes = <String>[];
      for (final project in _workbench.projects()) {
        if (project.status != ProjectStatus.active) continue;
        final report = await automation.refreshProject(project.id);
        notes.addAll(report.notes);
        if (_absorb(report)) break;
      }
      if (automation == _automation) _notes = notes;
    });
    await run;
    if (_again && !_halted) {
      _again = false;
      return _runAll();
    }
    _again = false;
  }

  /// 重新定位一套房源，并重算它的地铁站和地图算出的通勤时长。
  Future<MapRunReport?> recompute(String listingId) async {
    final automation = _automation;
    if (automation == null) return null;
    while (_current != null) {
      await _current;
    }
    MapRunReport? report;
    _halted = false;
    await _guard(() async {
      report = await automation.refreshListing(listingId, force: true);
      _absorb(report!);
    });
    return report;
  }

  /// 记下一次运行的错误；返回是否应当停下。
  bool _absorb(MapRunReport report) {
    final e = report.error;
    _error = e?.message;
    if (e == null) return false;
    if (e.kind == MapErrorKind.invalidKey || e.kind == MapErrorKind.quota) {
      _halted = true;
    }
    return true;
  }

  Future<void> _guard(Future<void> Function() body) {
    final done = Completer<void>();
    _current = done.future;
    _emit();
    () async {
      try {
        await body();
      } on StoreException catch (e) {
        // 计算期间记录被删掉之类的情况，下次变化时再补。
        _error = e.message;
      } finally {
        _current = null;
        _emit();
        done.complete();
      }
    }();
    return done.future;
  }

  Future<void> dispose() async {
    _disposed = true;
    _timer?.cancel();
    await _changes?.cancel();
    final service = _service;
    if (service is AmapService) service.close();
    await _states.close();
  }
}
