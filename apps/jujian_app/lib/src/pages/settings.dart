import 'dart:convert';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:jujian_core/jujian_core.dart';
import 'package:jujian_mcp/jujian_mcp.dart';
import 'package:jujian_store/jujian_store.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:url_launcher/url_launcher.dart';

import '../fonts.dart';
import '../services.dart';
import '../strings/common.dart';
import '../strings/settings.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/field_input.dart';
import 'settings_sources.dart';

class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return PageBody(
      title: S.navSettings,
      children: const [
        SectionColumns(
          columns: [
            [_AppearanceSection(), SourcesSection()],
            [_McpSection(), _AiSection(), _MapSection(), _DataSection()],
          ],
        ),
      ],
    );
  }
}

class _AppearanceSection extends ConsumerWidget {
  const _AppearanceSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final look = ref.watch(appearanceProvider);
    final control = ref.read(appearanceProvider.notifier);
    final theme = Theme.of(context);

    Widget row(String label, Widget child) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          SizedBox(
            width: 132,
            child: Text(
              label,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Expanded(
            child: Align(alignment: Alignment.centerLeft, child: child),
          ),
        ],
      ),
    );

    return SectionCard(
      title: SSettings.appearance,
      child: Column(
        children: [
          row(
            SSettings.theme,
            Wrap(
              spacing: 12,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SegmentedButton<String>(
                  showSelectedIcon: false,
                  segments: [
                    ButtonSegment(
                      value: 'system',
                      icon: const Icon(
                        Icons.brightness_auto_outlined,
                        size: 18,
                      ),
                      label: Text(SSettings.themeSystem),
                    ),
                    ButtonSegment(
                      value: 'light',
                      icon: const Icon(Icons.light_mode_outlined, size: 18),
                      label: Text(SSettings.themeLight),
                    ),
                    ButtonSegment(
                      value: 'dark',
                      icon: const Icon(Icons.dark_mode_outlined, size: 18),
                      label: Text(SSettings.themeDark),
                    ),
                  ],
                  selected: {look.themeMode},
                  onSelectionChanged: (s) => control.setThemeMode(s.first),
                ),

                if (look.themeMode == 'system')
                  Text(
                    SSettings.themeNow(
                      dark:
                          MediaQuery.platformBrightnessOf(context) ==
                          Brightness.dark,
                    ),
                    style: theme.textTheme.bodySmall,
                  ),
              ],
            ),
          ),
          row(
            SSettings.palette,
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final p in palettes)
                  ChoiceChip(
                    showCheckmark: false,
                    avatar: CircleAvatar(
                      backgroundColor: schemeOf(p, theme.brightness).primary,
                    ),
                    label: Text(SSettings.paletteName(p.code)),
                    selected: look.palette == p,
                    onSelected: (_) => control.setPalette(p),
                  ),
              ],
            ),
          ),
          row(
            SSettings.language,
            SegmentedButton<String>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(
                  value: 'system',
                  label: Text(SSettings.themeSystem),
                ),
                const ButtonSegment(
                  value: 'zh',
                  label: Text(SSettings.languageZh),
                ),
                const ButtonSegment(
                  value: 'en',
                  label: Text(SSettings.languageEn),
                ),
              ],
              selected: {look.language},
              onSelectionChanged: (s) => control.setLanguage(s.first),
            ),
          ),
          row(
            SSettings.font,
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  look.fontFamily == null
                      ? SSettings.fontSystem
                      : look.fontLabel ?? look.fontFamily!,
                ),
                const SizedBox(width: 12),
                OutlinedButton(
                  onPressed: () => _pickFont(context, ref),
                  child: Text(SSettings.fontPick),
                ),
              ],
            ),
          ),
          row(
            SSettings.textSize,
            SegmentedButton<double>(
              showSelectedIcon: false,
              segments: [
                for (final (scale, label) in SSettings.textSizes)
                  ButtonSegment(value: scale, label: Text(label)),
              ],
              selected: {
                SSettings.textSizes
                    .map((e) => e.$1)
                    .reduce(
                      (a, b) =>
                          (a - look.textScale).abs() <=
                              (b - look.textScale).abs()
                          ? a
                          : b,
                    ),
              },
              onSelectionChanged: (s) => control.setTextScale(s.first),
            ),
          ),
        ],
      ),
    );
  }
}

/// 从系统已安装的字体里选一种；选中后立即生效。
Future<void> _pickFont(BuildContext context, WidgetRef ref) {
  var keyword = '';
  return showDialog<void>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) => Consumer(
        builder: (context, ref, _) {
          final fonts = ref.watch(systemFontsProvider);
          final current = ref.watch(appearanceProvider).fontFamily;
          final control = ref.read(appearanceProvider.notifier);
          final theme = Theme.of(context);

          Widget tile(SystemFont? font) => ListTile(
            dense: true,
            selected: font?.family == current,
            leading: Icon(
              font?.family == current ? Icons.check : null,
              size: 18,
            ),
            title: Text(font?.label ?? SSettings.fontSystem),
            subtitle: font == null
                ? null
                : Text(
                    SSettings.fontSample,
                    style: TextStyle(fontFamily: font.family, fontSize: 15),
                  ),
            onTap: () => control.setFont(font),
          );

          final Widget body = fonts.when(
            loading: () => Padding(
              padding: EdgeInsets.all(24),
              child: Text(SSettings.fontLoading),
            ),
            error: (_, _) => Text(SSettings.fontNone),
            data: (all) {
              final k = keyword.toLowerCase();
              final shown = [
                for (final f in all)
                  if (k.isEmpty ||
                      f.label.toLowerCase().contains(k) ||
                      f.family.toLowerCase().contains(k))
                    f,
              ];
              return ListView.builder(
                itemCount: shown.length + 1,
                itemBuilder: (context, i) {
                  if (i > 0) return tile(shown[i - 1]);
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      tile(null),
                      if (all.isEmpty || shown.isEmpty)
                        Padding(
                          padding: const EdgeInsets.all(16),
                          child: Text(
                            all.isEmpty
                                ? SSettings.fontNone
                                : SSettings.fontNoMatch,
                            style: theme.textTheme.bodySmall,
                          ),
                        ),
                    ],
                  );
                },
              );
            },
          );

          return AlertDialog(
            title: Text(SSettings.fontPick),
            content: SizedBox(
              width: 460,
              height: 480,
              child: Column(
                children: [
                  TextField(
                    autofocus: true,
                    decoration: InputDecoration(
                      prefixIcon: Icon(Icons.search, size: 18),
                      hintText: SSettings.fontSearch,
                    ),
                    onChanged: (v) => setState(() => keyword = v.trim()),
                  ),
                  const SizedBox(height: 8),
                  Expanded(child: body),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(S.close),
              ),
            ],
          );
        },
      ),
    ),
  );
}

/// 随应用一起分发的转接程序的位置。
String bridgePath() => p.join(
  File(Platform.resolvedExecutable).parent.path,
  Platform.isWindows ? 'jujian-mcp.exe' : 'jujian-mcp',
);

class _McpSection extends ConsumerStatefulWidget {
  const _McpSection();

  @override
  ConsumerState<_McpSection> createState() => _McpSectionState();
}

class _McpSectionState extends ConsumerState<_McpSection> {
  bool _showToken = false;
  int? _port;

  @override
  Widget build(BuildContext context) {
    final mcp = ref.read(servicesProvider).mcp;
    final state = ref.watch(mcpStateProvider).value ?? mcp.state;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final token = state.token;
    final endpoint = 'http://127.0.0.1:${state.port}/mcp';
    final stdioConfig = const JsonEncoder.withIndent('  ').convert({
      'mcpServers': {
        'jujian': {
          'command': bridgePath(),
          'env': {
            'JUJIAN_MCP_TOKEN': token ?? '',
            if (state.port != defaultMcpPort) 'JUJIAN_MCP_URL': endpoint,
          },
        },
      },
    });

    Widget code(String text) => Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(6),
      ),
      child: SelectableText(
        text,
        style: const TextStyle(fontFamily: 'monospace', fontSize: 12.5),
      ),
    );

    return SectionCard(
      title: SSettings.mcp,
      subtitle: SSettings.mcpHint,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(SSettings.mcpEnable),
            subtitle: Text(
              state.noSecretStore
                  ? SSettings.mcpNoSecretStore
                  : state.error != null
                  ? SSettings.mcpFailed(state.port, state.error!)
                  : state.running
                  ? SSettings.mcpRunning
                  : SSettings.mcpStopped,
              style: TextStyle(
                color: state.error != null || state.noSecretStore
                    ? scheme.error
                    : null,
              ),
            ),
            value: state.enabled,
            onChanged: mcp.setEnabled,
          ),
          Row(
            children: [
              ValueTextField<int>(
                width: 140,
                label: SSettings.port,
                value: _port ?? state.port,
                format: (v) => '$v',
                parse: (s) {
                  final n = int.tryParse(s);
                  return n == null || n < 1024 || n > 65535 ? null : n;
                },
                errorText: SSettings.portInvalid,
                onChanged: (v) => setState(() => _port = v),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                onPressed: _port != null && _port != state.port
                    ? () => mcp.setPort(_port!)
                    : null,
                child: Text(SSettings.apply),
              ),
            ],
          ),
          const SizedBox(height: 12),
          InfoRow(
            SSettings.token,
            token == null
                ? SSettings.tokenNone
                : _showToken
                ? token
                : '•' * 24,
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (token != null) ...[
                  TextButton(
                    onPressed: () => setState(() => _showToken = !_showToken),
                    child: Text(
                      _showToken ? SSettings.tokenHide : SSettings.tokenShow,
                    ),
                  ),
                  TextButton(
                    onPressed: () => copyText(context, token),
                    child: Text(S.copy),
                  ),
                ],
                TextButton(
                  onPressed: () async {
                    if (token == null ||
                        await confirmDialog(
                          context,
                          title: SSettings.tokenReset,
                          message: SSettings.tokenResetConfirm,
                        )) {
                      await mcp.resetToken();
                    }
                  },
                  child: Text(SSettings.tokenReset),
                ),
              ],
            ),
          ),
          const Divider(height: 24),
          Text(SSettings.connect, style: theme.textTheme.titleSmall),
          const SizedBox(height: 6),
          if (!state.enabled || token == null)
            Text(SSettings.connectNeedOn)
          else ...[
            Text(SSettings.connectHttp),
            code(
              '$endpoint\n'
              '${SSettings.authHeader(_showToken ? token : '<${SSettings.token}>')}',
            ),
            const SizedBox(height: 6),
            Text(SSettings.connectStdio),
            code(
              _showToken
                  ? stdioConfig
                  : stdioConfig.replaceAll(token, '<${SSettings.token}>'),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                icon: const Icon(Icons.copy, size: 16),
                label: Text(SSettings.copyConfig),
                onPressed: () => copyText(context, stdioConfig),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _AiSection extends ConsumerStatefulWidget {
  const _AiSection();

  @override
  ConsumerState<_AiSection> createState() => _AiSectionState();
}

class _AiSectionState extends ConsumerState<_AiSection> {
  late final _base = TextEditingController(
    text: ref.read(servicesProvider).ai.state.baseUrl,
  );
  late final _model = TextEditingController(
    text: ref.read(servicesProvider).ai.state.model,
  );
  final _key = TextEditingController();
  String? _message;
  bool _failed = false;
  bool _busy = false;

  @override
  void dispose() {
    _base.dispose();
    _model.dispose();
    _key.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final ai = ref.read(servicesProvider).ai;
    final hasKey = ai.state.configured || _key.text.trim().isNotEmpty;
    if (_base.text.trim().isEmpty || _model.text.trim().isEmpty || !hasKey) {
      setState(() {
        _message = SSettings.aiNeedAll;
        _failed = true;
      });
      return;
    }
    final problem = await ai.save(
      baseUrl: _base.text,
      model: _model.text,
      key: _key.text,
    );
    if (!mounted) return;
    setState(() {
      _message = problem;
      _failed = problem != null;
      if (problem == null) _key.clear();
    });
    if (problem == null && ai.state.configured) await _test();
  }

  /// 输入框里的内容与已保存的不一样。
  bool get _edited {
    final state = ref.read(servicesProvider).ai.state;
    return _base.text.trim() != state.baseUrl ||
        _model.text.trim() != state.model ||
        _key.text.trim().isNotEmpty;
  }

  /// 输入一改，上一次保存或测试的结果就不再适用。
  void _onEdited() {
    if (_busy || _message == null) return;
    setState(() {
      _message = null;
      _failed = false;
    });
  }

  Future<void> _test() async {
    // 测试的是输入框里现在填的内容：改过就先保存，保存成功后会接着测试。
    if (_edited) return _save();
    setState(() {
      _busy = true;
      _message = SSettings.aiTesting;
      _failed = false;
    });
    final problem = await ref.read(servicesProvider).ai.test();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _message = problem ?? SSettings.aiTestOk;
      _failed = problem != null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final ai = ref.read(servicesProvider).ai;
    final state = ref.watch(aiStateProvider).value ?? ai.state;
    final scheme = Theme.of(context).colorScheme;
    final message = state.noSecretStore ? SSettings.aiNoSecretStore : _message;
    Widget field(
      TextEditingController controller,
      String label,
      String hint, {
      bool secret = false,
    }) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TextField(
        controller: controller,
        obscureText: secret,
        onChanged: (_) => _onEdited(),
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          isDense: true,
        ),
      ),
    );
    return SectionCard(
      title: SSettings.ai,
      subtitle: SSettings.aiHint,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InfoRow(
            SSettings.aiProvider,
            '${SSettings.aiProviderOpenAi} · '
            '${state.configured ? SSettings.aiOn : SSettings.aiOff}',
            trailing: state.configured
                ? TextButton(
                    onPressed: () async {
                      await ai.clearKey();
                      if (mounted) setState(() => _message = null);
                    },
                    child: Text(SSettings.aiClear),
                  )
                : null,
          ),
          field(_base, SSettings.aiBaseUrl, SSettings.aiBaseUrlHint),
          field(_model, SSettings.aiModel, SSettings.aiModelHint),
          field(
            _key,
            SSettings.aiKey,
            state.configured ? SSettings.aiKeyKeep : '',
            secret: true,
          ),
          if (message != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                message,
                style: TextStyle(
                  color: _failed || state.noSecretStore ? scheme.error : null,
                ),
              ),
            ),
          Row(
            children: [
              FilledButton.tonal(
                onPressed: _busy ? null : _save,
                child: Text(SSettings.aiSave),
              ),
              const SizedBox(width: 8),
              if (state.configured)
                OutlinedButton(
                  onPressed: _busy ? null : _test,
                  child: Text(SSettings.aiTest),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MapSection extends ConsumerStatefulWidget {
  const _MapSection();

  @override
  ConsumerState<_MapSection> createState() => _MapSectionState();
}

class _MapSectionState extends ConsumerState<_MapSection> {
  final _key = TextEditingController();

  @override
  void dispose() {
    _key.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final map = ref.read(servicesProvider).map;
    final state = ref.watch(mapStateProvider).value ?? map.state;
    final scheme = Theme.of(context).colorScheme;
    final problem = state.noSecretStore
        ? SSettings.mapNoSecretStore
        : state.error;
    return SectionCard(
      title: SSettings.map,
      subtitle: SSettings.mapHint,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InfoRow(
            SSettings.mapKey,
            state.running
                ? SSettings.mapRunning
                : state.configured
                ? SSettings.mapOn
                : SSettings.mapOff,
            trailing: state.configured
                ? Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (state.error != null)
                        TextButton(
                          onPressed: state.running ? null : map.retry,
                          child: Text(SSettings.mapRetry),
                        ),
                      TextButton(
                        onPressed: () => map.setKey(null),
                        child: Text(SSettings.mapClear),
                      ),
                    ],
                  )
                : null,
          ),
          if (problem != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(problem, style: TextStyle(color: scheme.error)),
            ),
          if (state.notes.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                [
                  SSettings.mapNotes(state.notes.length),
                  ...state.notes.take(5),
                ].join('\n'),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _key,
                  obscureText: true,
                  decoration: InputDecoration(
                    labelText: SSettings.mapKey,
                    isDense: true,
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                onPressed: _key.text.trim().isEmpty
                    ? null
                    : () async {
                        if (await map.setKey(_key.text)) _key.clear();
                        if (mounted) setState(() {});
                      },
                child: Text(SSettings.mapSave),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

String _stamp(DateTime now) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${now.year}${two(now.month)}${two(now.day)}';
}

class _DataSection extends ConsumerWidget {
  const _DataSection();

  /// 执行一次文件操作；失败时提示原因。
  bool _run(BuildContext context, void Function() action) {
    try {
      action();
      return true;
    } on StoreException catch (e) {
      showMessage(context, S.failed(e.message));
    } on FileSystemException catch (e) {
      showMessage(context, S.failed(e.message));
    } on FormatException catch (e) {
      showMessage(context, S.failed(e.message));
    }
    return false;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final services = ref.read(servicesProvider);
    final projectId = ref.watch(currentProjectIdProvider);
    final theme = Theme.of(context);
    final root = services.data.root.path;

    Future<void> exportAll() async {
      final target = await getSaveLocation(
        suggestedName: '${SSettings.backupName}-${_stamp(DateTime.now())}.zip',
        acceptedTypeGroups: [
          XTypeGroup(label: SSettings.backupType, extensions: ['zip']),
        ],
      );
      if (target == null || !context.mounted) return;
      if (_run(
        context,
        () => services.data.exportAll(services.store, File(target.path)),
      )) {
        showMessage(context, SSettings.exportDone);
      }
    }

    Future<void> importBackup() async {
      final file = await openFile(
        acceptedTypeGroups: [
          XTypeGroup(label: SSettings.backupType, extensions: ['zip']),
        ],
      );
      if (file == null || !context.mounted) return;
      final auto = services.autoBackupFile(DateTime.now());
      if (!await confirmDialog(
            context,
            title: SSettings.importConfirmTitle,
            message: SSettings.importConfirm(auto.path),
            confirmLabel: SSettings.importDo,
          ) ||
          !context.mounted) {
        return;
      }
      if (_run(context, () {
        services.data.exportAll(services.store, auto);
        services.data.importBackup(services.store, File(file.path));
      })) {
        ref.read(compareSelectionProvider.notifier).clear();
        showMessage(context, SSettings.importDone);
      }
    }

    Future<void> exportListings(bool csv) async {
      if (projectId == null) {
        showMessage(context, SSettings.noProject);
        return;
      }
      final ext = csv ? 'csv' : 'json';
      final target = await getSaveLocation(
        suggestedName:
            '${SSettings.exchangeName}-${_stamp(DateTime.now())}.$ext',
        acceptedTypeGroups: [
          XTypeGroup(label: ext.toUpperCase(), extensions: [ext]),
        ],
      );
      if (target == null || !context.mounted) return;
      if (_run(context, () {
        final bundles = services.workbench.bundles(projectId);
        final text = csv
            ? encodeExchangeCsv(bundles)
            : encodeExchangeJson(bundles);
        File(target.path).writeAsStringSync(text, encoding: utf8, flush: true);
      })) {
        showMessage(context, SSettings.exportDone);
      }
    }

    Widget action(String hint, List<Widget> buttons) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(child: Text(hint, style: theme.textTheme.bodyMedium)),
          const SizedBox(width: 12),
          ...buttons,
        ],
      ),
    );

    return SectionCard(
      title: SSettings.data,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InfoRow(
            SSettings.dataDir,
            root,
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextButton(
                  onPressed: () => copyText(context, root),
                  child: Text(S.copy),
                ),
                TextButton(
                  onPressed: () => launchUrl(Uri.directory(root)),
                  child: Text(SSettings.openDir),
                ),
              ],
            ),
          ),
          const Divider(height: 24),
          action(SSettings.exportAllHint, [
            OutlinedButton(
              onPressed: exportAll,
              child: Text(SSettings.exportAll),
            ),
          ]),
          action(SSettings.importHint, [
            OutlinedButton(
              onPressed: importBackup,
              child: Text(SSettings.importBackup),
            ),
          ]),
          action(
            tr(
              '${SSettings.exchange}：${SSettings.exchangeHint}',
              '${SSettings.exchange}: ${SSettings.exchangeHint}',
            ),
            [
              OutlinedButton(
                onPressed: () => exportListings(false),
                child: Text(SSettings.exportJson),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                onPressed: () => exportListings(true),
                child: Text(SSettings.exportCsv),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
