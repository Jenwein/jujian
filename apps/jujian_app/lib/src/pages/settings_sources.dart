import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:jujian_core/jujian_core.dart';
import 'package:jujian_source_runtime/jujian_source_runtime.dart';
import 'package:material_ui/material_ui.dart';

import '../services.dart';
import '../strings/common.dart';
import '../strings/sources.dart';
import '../widgets/common.dart';
import 'source_debug.dart';

/// 城市代码对应的名称；清单里没有时就写代码。
String cityNameOf(String code) {
  for (final c in cities) {
    if (c.code == code) return c.name;
  }
  return code;
}

/// 数据源的登录状态；数据源没有实现检查时为空。
final sourceLoginProvider = FutureProvider.autoDispose
    .family<SourceLoginState?, String>((ref, id) async {
      ref.watch(sourceRevisionProvider);
      try {
        return await ref.watch(servicesProvider).sources.loginState(id);
      } on SourceException {
        return null;
      }
    });

/// 导入或更新之前显示说明信息，用户确认后返回真。[readOnly] 时只看不导入。
Future<bool> showSourcePreview(
  BuildContext context,
  SourcePreview preview, {
  bool readOnly = false,
  String? origin,
}) async {
  final meta = preview.meta;
  final old = preview.installed?.meta;
  final theme = Theme.of(context);
  final title = readOnly
      ? SSrc.details
      : !preview.isUpdate
      ? SSrc.previewNew
      : preview.versionChange > 0
      ? SSrc.previewUpdate
      : preview.versionChange == 0
      ? SSrc.previewSame
      : SSrc.previewOlder;
  final result = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              InfoRow(SSrc.fieldName, meta.name),
              InfoRow(SSrc.fieldId, meta.id),
              InfoRow(
                SSrc.fieldVersion,
                !readOnly && old != null && old.version != meta.version
                    ? SSrc.versionChange(old.version.text, meta.version.text)
                    : meta.version.text,
              ),
              if (meta.author != null) InfoRow(SSrc.fieldAuthor, meta.author),
              if (meta.description != null)
                InfoRow(SSrc.fieldDescription, meta.description),
              InfoRow(
                SSrc.fieldCities,
                meta.allCities
                    ? SSrc.allCities
                    : meta.cities.map(cityNameOf).join('、'),
              ),
              InfoRow(SSrc.fieldLogin, SSrc.loginNeed(meta.login.code)),
              InfoRow(SSrc.fieldDomains, meta.domains.join('\n')),
              if (origin != null) InfoRow(SSrc.fieldOrigin, origin),
              if (!readOnly && preview.isUpdate) ...[
                if (preview.addedDomains.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      SSrc.domainsAdded(preview.addedDomains.join('、')),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.error,
                      ),
                    ),
                  ),
                if (preview.removedDomains.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      SSrc.domainsRemoved(preview.removedDomains.join('、')),
                    ),
                  ),
              ],
              const SizedBox(height: 12),
              Text(
                SSrc.trustNote,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
      actions: readOnly
          ? [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: Text(S.close),
              ),
            ]
          : [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: Text(S.cancel),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: Text(preview.isUpdate ? SSrc.doUpdate : SSrc.doImport),
              ),
            ],
    ),
  );
  return result ?? false;
}

/// 设置页里的数据源区块。
class SourcesSection extends ConsumerWidget {
  const SourcesSection({super.key});

  /// 执行一次数据源操作；失败时提示原因并返回空。
  static Future<T?> _try<T>(
    BuildContext context,
    Future<T> Function() action,
  ) async {
    try {
      return await action();
    } on SourceRejected catch (e) {
      if (context.mounted) showMessage(context, SSrc.rejected(e.toString()));
    } on SourceException catch (e) {
      if (context.mounted) {
        showMessage(context, SSrc.failure(e.code, e.message));
      }
    } on FileSystemException {
      if (context.mounted) showMessage(context, SSrc.notText);
    }
    return null;
  }

  static Future<void> _confirmAndInstall(
    BuildContext context,
    WidgetRef ref,
    SourcePreview preview, {
    String? origin,
  }) async {
    if (!await showSourcePreview(context, preview) || !context.mounted) return;
    final hub = ref.read(servicesProvider).sources;
    final source = await _try(
      context,
      () async => hub.install(preview, origin: origin),
    );
    if (source == null || !context.mounted) return;
    showMessage(
      context,
      preview.isUpdate
          ? SSrc.updated(source.meta.name, source.meta.version.text)
          : SSrc.imported(source.meta.name),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hub = ref.read(servicesProvider).sources;
    final sources = ref.watch(sourcesProvider);
    final theme = Theme.of(context);

    Future<void> importFile() async {
      final file = await openFile(
        acceptedTypeGroups: [
          XTypeGroup(label: SSrc.scriptType, extensions: ['js']),
        ],
      );
      if (file == null || !context.mounted) return;
      final preview = await _try(
        context,
        () async => hub.preview(File(file.path).readAsStringSync()),
      );
      if (preview == null || !context.mounted) return;
      await _confirmAndInstall(context, ref, preview, origin: file.path);
    }

    Future<void> importUrl() async {
      final text = await promptText(
        context,
        title: SSrc.importUrlTitle,
        label: SSrc.importUrlLabel,
      );
      if (text == null || !context.mounted) return;
      final url = Uri.tryParse(text.trim());
      showMessage(context, SSrc.downloading);
      final preview = await _try(context, () => hub.previewUrl(url ?? Uri()));
      if (preview == null || !context.mounted) return;
      await _confirmAndInstall(context, ref, preview, origin: text.trim());
    }

    Future<void> checkUpdate(InstalledSource s) async {
      if (s.meta.updateUrl == null) {
        showMessage(context, SSrc.noUpdateUrl);
        return;
      }
      SourcePreview? preview;
      var failed = false;
      try {
        preview = await hub.checkUpdate(s.meta.id);
      } on SourceRejected catch (e) {
        failed = true;
        if (context.mounted) showMessage(context, SSrc.rejected(e.toString()));
      } on SourceException catch (e) {
        failed = true;
        if (context.mounted) {
          showMessage(context, SSrc.failure(e.code, e.message));
        }
      }
      if (failed || !context.mounted) return;
      if (preview == null) {
        showMessage(context, SSrc.upToDate);
        return;
      }
      await _confirmAndInstall(
        context,
        ref,
        preview,
        origin: '${s.meta.updateUrl}',
      );
    }

    Future<void> login(InstalledSource s) async {
      final functions = await _try(context, () => hub.functions(s.meta.id));
      if (functions == null || !context.mounted) return;
      if (!functions.contains('login')) {
        showMessage(context, SSrc.noLoginFunction);
        return;
      }
      final ok = await _try(context, () => hub.login(s.meta.id));
      if (ok == null || !context.mounted) return;
      showMessage(context, ok ? SSrc.loginDone : SSrc.loginCancelled);
    }

    Future<void> remove(InstalledSource s) async {
      if (!await confirmDialog(
        context,
        title: SSrc.removeTitle,
        message: SSrc.removeConfirm(s.meta.name),
        confirmLabel: SSrc.remove,
      )) {
        return;
      }
      await hub.remove(s.meta.id);
    }

    Widget row(InstalledSource s) {
      final meta = s.meta;
      final loginState = s.enabled && meta.login != SourceLogin.none
          ? ref.watch(sourceLoginProvider(meta.id)).value
          : null;
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${meta.name}  ${meta.version}',
                    style: theme.textTheme.bodyLarge,
                  ),
                  Text(
                    [
                      meta.domains.join('、'),
                      if (meta.login != SourceLogin.none && s.enabled)
                        loginState == null
                            ? SSrc.loginNeed(meta.login.code)
                            : loginState.loggedIn
                            ? SSrc.loggedInAs(loginState.account)
                            : SSrc.notLoggedIn,
                    ].join(' · '),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            Tooltip(
              message: SSrc.enabled,
              child: Switch(
                value: s.enabled,
                onChanged: (v) => hub.setEnabled(meta.id, v),
              ),
            ),
            PopupMenuButton<String>(
              tooltip: SSrc.more,
              onSelected: (action) async {
                switch (action) {
                  case 'details':
                    await showSourcePreview(
                      context,
                      SourcePreview(meta: meta, script: s.script),
                      readOnly: true,
                      origin: s.origin,
                    );
                  case 'login':
                    await login(s);
                  case 'logout':
                    await hub.logout(meta.id);
                    if (context.mounted) showMessage(context, SSrc.loggedOut);
                  case 'update':
                    await checkUpdate(s);
                  case 'storage':
                    await hub.clearStorage(meta.id);
                    if (context.mounted) {
                      showMessage(context, SSrc.storageCleared);
                    }
                  case 'remove':
                    await remove(s);
                }
              },
              itemBuilder: (context) => [
                PopupMenuItem(value: 'details', child: Text(SSrc.details)),
                if (meta.login != SourceLogin.none) ...[
                  PopupMenuItem(
                    value: 'login',
                    enabled: s.enabled,
                    child: Text(SSrc.login),
                  ),
                  PopupMenuItem(value: 'logout', child: Text(SSrc.logout)),
                ],
                PopupMenuItem(value: 'update', child: Text(SSrc.checkUpdate)),
                PopupMenuItem(value: 'storage', child: Text(SSrc.clearStorage)),
                PopupMenuItem(value: 'remove', child: Text(SSrc.remove)),
              ],
            ),
          ],
        ),
      );
    }

    return SectionCard(
      title: SSrc.section,
      subtitle: SSrc.sectionHint,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (sources.isEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                SSrc.none,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          for (final s in sources) row(s),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton(
                onPressed: importFile,
                child: Text(SSrc.importFile),
              ),
              OutlinedButton(onPressed: importUrl, child: Text(SSrc.importUrl)),
              TextButton.icon(
                icon: const Icon(Icons.bug_report_outlined),
                label: Text(SSrc.debugOpen),
                onPressed: () => showSourceDebug(context),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
