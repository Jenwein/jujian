import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:jujian_ai/jujian_ai.dart';
import 'package:jujian_core/jujian_core.dart';
import 'package:jujian_map/jujian_map.dart';
import 'package:jujian_mcp/jujian_mcp.dart';
import 'package:jujian_source_runtime/jujian_source_runtime.dart';
import 'package:jujian_store/jujian_store.dart';
import 'package:path/path.dart' as p;

import 'ai_controller.dart';
import 'fonts.dart';
import 'image_fetch.dart';
import 'browser.dart';
import 'map_controller.dart';
import 'settings.dart';
import 'theme.dart';

const _tokenKey = 'mcp_token';

/// MCP 服务的运行状态。
class McpState {
  const McpState({
    required this.enabled,
    required this.port,
    required this.running,
    this.token,
    this.error,
    this.noSecretStore = false,
  });

  final bool enabled;
  final int port;
  final bool running;
  final String? token;

  /// 启动失败的原因。
  final String? error;

  /// 系统凭据存储不可用，令牌没有地方保存。
  final bool noSecretStore;
}

/// 应用里的 MCP 服务：按设置启停，管理访问令牌。
class McpController {
  McpController(
    this._workbench,
    this._settings,
    this._secrets, {
    this.sources,
    this.onListingSaved,
  });

  final Workbench _workbench;

  /// 数据源的总入口，交给 MCP 的数据源工具组。
  final SourceHub? sources;

  /// AI 客户端收藏候选之后调用。
  final void Function(String listingId)? onListingSaved;
  final AppSettings _settings;
  final SecretStore _secrets;
  final _states = StreamController<McpState>.broadcast();
  JujianMcpServer? _server;
  String? _token;
  String? _error;
  bool _noSecretStore = false;

  Stream<McpState> get states => _states.stream;

  McpState get state => McpState(
    enabled: _settings.mcpEnabled,
    port: _settings.mcpPort,
    running: _server?.isRunning ?? false,
    token: _token,
    error: _error,
    noSecretStore: _noSecretStore,
  );

  void _emit() => _states.add(state);

  /// 应用启动时调用：读出令牌，设置里开启了就启动服务。
  Future<void> init() async {
    try {
      _token = await _secrets.read(_tokenKey);
    } on Object {
      _token = null;
    }
    if (_settings.mcpEnabled) await _start();
    _emit();
  }

  Future<void> _start() async {
    await _stop();
    _error = null;
    if (_token == null && !await _newToken()) return;
    final server = JujianMcpServer(
      workbench: _workbench,
      token: _token!,
      port: _settings.mcpPort,
      sources: sources,
      onListingSaved: onListingSaved,
    );
    try {
      await server.start();
      _server = server;
    } on SocketException catch (e) {
      _error = e.osError?.message ?? e.message;
    }
  }

  /// 生成并保存一个新令牌；没有地方保存时返回 false，令牌保持原样。
  Future<bool> _newToken() async {
    final token = generateToken();
    try {
      await _secrets.write(_tokenKey, token);
    } on SecretStoreUnavailable {
      _noSecretStore = true;
      return false;
    }
    _noSecretStore = false;
    _token = token;
    return true;
  }

  Future<void> _stop() async {
    final server = _server;
    _server = null;
    await server?.stop();
  }

  Future<void> setEnabled(bool enabled) async {
    _settings.mcpEnabled = enabled;
    if (enabled) {
      await _start();
    } else {
      await _stop();
      _error = null;
      _noSecretStore = false;
    }
    _emit();
  }

  Future<void> setPort(int port) async {
    _settings.mcpPort = port;
    if (_settings.mcpEnabled) await _start();
    _emit();
  }

  /// 换一个新令牌；旧令牌立即失效。
  Future<void> resetToken() async {
    if (await _newToken() && _settings.mcpEnabled) await _start();
    _emit();
  }

  Future<void> dispose() async {
    await _stop();
    await _states.close();
  }
}

/// 应用运行所需的全部部件。
class AppServices {
  AppServices({
    required this.data,
    required this.store,
    required this.settings,
    required SecretStore secrets,
    ImageFetch? fetchImage,
    HttpTransport? sourceHttp,
    BrowserHost? browser,
    MapService Function(String key)? mapService,
    AiProvider Function(String baseUrl, String model, String key)? aiProvider,
  }) : workbench = Workbench(store) {
    map = MapController(workbench, secrets, create: mapService);
    ai = AiController(settings, secrets, create: aiProvider);
    sources = SourceHub(
      directory: Directory(p.join(data.root.path, 'sources')),
      http: sourceHttp,
      browser: browser,
    );
    images = ImageSaver(workbench, data, fetch: fetchImage);
    mcp = McpController(
      workbench,
      settings,
      secrets,
      sources: sources,
      onListingSaved: (id) => unawaited(images.saveMissing(id)),
    );
  }

  /// 打开数据目录里的数据库并装配各部件。
  factory AppServices.open(
    Directory root, {
    SecretStore? secrets,
    ImageFetch? fetchImage,
    HttpTransport? sourceHttp,
    BrowserHost? browser,
    MapService Function(String key)? mapService,
    AiProvider Function(String baseUrl, String model, String key)? aiProvider,
  }) {
    final data = DataDirectory(root)..ensure();
    return AppServices(
      data: data,
      store: Store.open(data.database.path),
      settings: AppSettings(File(p.join(root.path, 'settings.json'))),
      secrets: secrets ?? SystemSecretStore(),
      fetchImage: fetchImage,
      sourceHttp: sourceHttp,
      browser: browser,
      mapService: mapService,
      aiProvider: aiProvider,
    );
  }

  final DataDirectory data;
  final Store store;
  final Workbench workbench;
  final AppSettings settings;
  late final McpController mcp;

  /// 地图服务：自动补全位置、最近地铁站和通勤时长。
  late final MapController map;

  /// 内置 AI：整理房源、生成要问的问题、撰写对比小结。
  late final AiController ai;

  /// 数据源：已导入的脚本、搜索和候选。
  late final SourceHub sources;

  /// 把平台上的图片保存到本地。
  late final ImageSaver images;

  /// 导入备份前自动保存当前数据的位置。
  File autoBackupFile(DateTime now) {
    String two(int n) => n.toString().padLeft(2, '0');
    final stamp =
        '${now.year}${two(now.month)}${two(now.day)}-'
        '${two(now.hour)}${two(now.minute)}${two(now.second)}';
    return File(p.join(data.root.path, 'backups', 'before-import-$stamp.zip'));
  }

  Future<void> dispose() async {
    await mcp.dispose();
    await map.dispose();
    await ai.dispose();
    final browser = sources.browser;
    if (browser is WebviewBrowserHost) await browser.dispose();
    await sources.dispose();
    images.dispose();
    store.close();
  }
}

final servicesProvider = Provider<AppServices>(
  (ref) => throw StateError('没有提供 AppServices'),
);

final workbenchProvider = Provider<Workbench>(
  (ref) => ref.watch(servicesProvider).workbench,
);

/// 数据每变一次加一，读取数据的 provider 监听它来刷新。
class Revision extends Notifier<int> {
  @override
  int build() {
    final sub = ref
        .watch(servicesProvider)
        .store
        .changes
        .listen((_) => state = state + 1);
    ref.onDispose(sub.cancel);
    return 0;
  }
}

final revisionProvider = NotifierProvider<Revision, int>(Revision.new);

final projectsProvider = Provider<List<Project>>((ref) {
  ref.watch(revisionProvider);
  return ref.watch(workbenchProvider).projects();
});

/// 当前打开的找房项目。
class CurrentProject extends Notifier<String?> {
  @override
  String? build() {
    final projects = ref.watch(projectsProvider);
    final last = ref.read(servicesProvider).settings.lastProjectId;
    if (projects.any((p) => p.id == last)) return last;
    return projects.isEmpty ? null : projects.first.id;
  }

  void select(String id) {
    ref.read(servicesProvider).settings.lastProjectId = id;
    state = id;
  }
}

final currentProjectIdProvider = NotifierProvider<CurrentProject, String?>(
  CurrentProject.new,
);

final projectContextProvider = Provider<ProjectContext?>((ref) {
  ref.watch(revisionProvider);
  final id = ref.watch(currentProjectIdProvider);
  return id == null ? null : ref.watch(workbenchProvider).context(id);
});

/// 当前项目里全部房源的评估结果，新建的在前。
final evaluationsProvider = Provider<List<ListingEval>>((ref) {
  ref.watch(languageProvider);
  ref.watch(revisionProvider);
  final id = ref.watch(currentProjectIdProvider);
  return id == null ? const [] : ref.watch(workbenchProvider).evaluations(id);
});

final duplicateHintsProvider = Provider<Map<String, List<DuplicateFinding>>>((
  ref,
) {
  ref.watch(languageProvider);
  ref.watch(revisionProvider);
  final id = ref.watch(currentProjectIdProvider);
  return id == null
      ? const {}
      : ref.watch(workbenchProvider).duplicateHints(id);
});

/// 界面的外观设置。
class Appearance {
  const Appearance({
    required this.themeMode,
    required this.palette,
    required this.language,
    required this.textScale,
    this.fontFamily,
    this.fontLabel,
  });

  /// `system`、`light` 或 `dark`。
  final String themeMode;
  final Palette palette;

  /// `system`、`zh` 或 `en`。
  final String language;
  final double textScale;
  final String? fontFamily;
  final String? fontLabel;
}

class AppearanceController extends Notifier<Appearance> {
  AppSettings get _settings => ref.read(servicesProvider).settings;

  @override
  Appearance build() {
    final s = ref.watch(servicesProvider).settings;
    return Appearance(
      themeMode: s.themeMode,
      palette: paletteOf(s.palette ?? ''),
      language: s.language,
      textScale: s.textScale,
      fontFamily: s.fontFamily,
      fontLabel: s.fontLabel,
    );
  }

  void setThemeMode(String mode) {
    _settings.themeMode = mode;
    ref.invalidateSelf();
  }

  void setPalette(Palette palette) {
    _settings.palette = palette.code;
    ref.invalidateSelf();
  }

  void setLanguage(String language) {
    _settings.language = language;
    ref.invalidateSelf();
  }

  void setTextScale(double scale) {
    _settings.textScale = scale;
    ref.invalidateSelf();
  }

  /// [font] 为空表示跟随系统。
  void setFont(SystemFont? font) {
    _settings.setFont(font?.family, font?.label);
    ref.invalidateSelf();
  }
}

final appearanceProvider = NotifierProvider<AppearanceController, Appearance>(
  AppearanceController.new,
);

/// 界面现在用的语言。选“跟随系统”时，系统语言是中文用中文，否则用英文，
/// 系统语言改变时跟着变。
class UiLanguage extends Notifier<AppLanguage> with WidgetsBindingObserver {
  @override
  AppLanguage build() {
    final binding = WidgetsBinding.instance..addObserver(this);
    ref.onDispose(() => binding.removeObserver(this));
    final chosen = ref.watch(appearanceProvider.select((a) => a.language));
    final code = chosen == 'system'
        ? binding.platformDispatcher.locale.languageCode
        : chosen;
    return uiLanguage = code == 'zh' ? AppLanguage.zh : AppLanguage.en;
  }

  @override
  void didChangeLocales(List<Locale>? locales) => ref.invalidateSelf();
}

final languageProvider = NotifierProvider<UiLanguage, AppLanguage>(
  UiLanguage.new,
);

/// 系统已安装的字体，第一次用到时才去查。
final systemFontsProvider = FutureProvider<List<SystemFont>>(
  (ref) async => usableFonts(await listSystemFonts()),
);

/// 只留下界面确实能用上的字体。按名称排版试一次：排出来和“没有这种字体”
/// 一模一样的（界面不认这个名称，或字体里没有文字字形）去掉；同一种字体的
/// 粗细、宽窄变体排出来和本体一样的也去掉。全都分辨不出时原样返回。
List<SystemFont> usableFonts(List<SystemFont> fonts) {
  (double, double) measure(String family) {
    final painter = TextPainter(
      text: TextSpan(
        text: 'Ag 0123 居见',
        style: TextStyle(fontFamily: family, fontSize: 40),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final size = (painter.width, painter.height);
    painter.dispose();
    return size;
  }

  final missing = measure('jujian-no-such-font');
  final sizes = {for (final f in fonts) f.family: measure(f.family)};
  final kept = [
    for (final f in fonts)
      if (sizes[f.family] != missing &&
          !fonts.any(
            (base) =>
                f.family.startsWith('${base.family} ') &&
                sizes[base.family] == sizes[f.family],
          ))
        f,
  ];
  return kept.isEmpty ? fonts : kept;
}

/// 数据源的清单或状态每变一次加一。
class SourceRevision extends Notifier<int> {
  @override
  int build() {
    final sub = ref
        .watch(servicesProvider)
        .sources
        .changes
        .listen((_) => state = state + 1);
    ref.onDispose(sub.cancel);
    return 0;
  }
}

final sourceRevisionProvider = NotifierProvider<SourceRevision, int>(
  SourceRevision.new,
);

/// 全部已导入的数据源。
final sourcesProvider = Provider<List<InstalledSource>>((ref) {
  ref.watch(sourceRevisionProvider);
  return ref.watch(servicesProvider).sources.sources();
});

/// 当前项目里已经从数据源收藏的房源，键的写法见 [Workbench.sourceKey]。
final savedFromSourcesProvider = Provider<Map<String, String>>((ref) {
  ref.watch(revisionProvider);
  final id = ref.watch(currentProjectIdProvider);
  return id == null
      ? const {}
      : ref.watch(workbenchProvider).savedFromSources(id);
});

final mcpStateProvider = StreamProvider<McpState>((ref) async* {
  final mcp = ref.watch(servicesProvider).mcp;
  yield mcp.state;
  yield* mcp.states;
});

final mapStateProvider = StreamProvider<MapState>((ref) async* {
  final map = ref.watch(servicesProvider).map;
  yield map.state;
  yield* map.states;
});

final aiStateProvider = StreamProvider<AiState>((ref) async* {
  final ai = ref.watch(servicesProvider).ai;
  yield ai.state;
  yield* ai.states;
});

/// 内置 AI 是否配置好了；界面据此显示或隐藏入口。
final aiReadyProvider = Provider<bool>(
  (ref) =>
      (ref.watch(aiStateProvider).value ?? ref.watch(servicesProvider).ai.state)
          .configured,
);

/// 对比页里选中的房源。
class CompareSelection extends Notifier<List<String>> {
  @override
  List<String> build() => const [];

  void toggle(String id) {
    if (state.contains(id)) {
      state = [
        for (final x in state)
          if (x != id) x,
      ];
    } else if (state.length < compareMax) {
      state = [...state, id];
    }
  }

  void set(List<String> ids) => state = ids.take(compareMax).toList();
  void clear() => state = const [];
}

final compareSelectionProvider =
    NotifierProvider<CompareSelection, List<String>>(CompareSelection.new);
