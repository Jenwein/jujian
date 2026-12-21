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

import '../services.dart';
import '../strings/common.dart';
import '../strings/settings.dart';
import '../widgets/common.dart';
import '../widgets/field_input.dart';

class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return const PageBody(
      title: S.navSettings,
      children: [_McpSection(), _DataSection()],
    );
  }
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
            title: const Text(SSettings.mcpEnable),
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
                child: const Text(SSettings.apply),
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
                    child: const Text(S.copy),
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
                  child: const Text(SSettings.tokenReset),
                ),
              ],
            ),
          ),
          const Divider(height: 24),
          Text(SSettings.connect, style: theme.textTheme.titleSmall),
          const SizedBox(height: 6),
          if (!state.enabled || token == null)
            const Text(SSettings.connectNeedOn)
          else ...[
            const Text(SSettings.connectHttp),
            code(
              '$endpoint\n'
              '${SSettings.authHeader(_showToken ? token : '<${SSettings.token}>')}',
            ),
            const SizedBox(height: 6),
            const Text(SSettings.connectStdio),
            code(
              _showToken
                  ? stdioConfig
                  : stdioConfig.replaceAll(token, '<${SSettings.token}>'),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                icon: const Icon(Icons.copy, size: 16),
                label: const Text(SSettings.copyConfig),
                onPressed: () => copyText(context, stdioConfig),
              ),
            ),
          ],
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
        acceptedTypeGroups: const [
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
        acceptedTypeGroups: const [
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
                  child: const Text(S.copy),
                ),
                TextButton(
                  onPressed: () => launchUrl(Uri.directory(root)),
                  child: const Text(SSettings.openDir),
                ),
              ],
            ),
          ),
          const Divider(height: 24),
          action(SSettings.exportAllHint, [
            OutlinedButton(
              onPressed: exportAll,
              child: const Text(SSettings.exportAll),
            ),
          ]),
          action(SSettings.importHint, [
            OutlinedButton(
              onPressed: importBackup,
              child: const Text(SSettings.importBackup),
            ),
          ]),
          action('${SSettings.exchange}：${SSettings.exchangeHint}', [
            OutlinedButton(
              onPressed: () => exportListings(false),
              child: const Text(SSettings.exportJson),
            ),
            const SizedBox(width: 8),
            OutlinedButton(
              onPressed: () => exportListings(true),
              child: const Text(SSettings.exportCsv),
            ),
          ]),
        ],
      ),
    );
  }
}
