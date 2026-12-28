import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:jujian_source_runtime/jujian_source_runtime.dart';
import 'package:material_ui/material_ui.dart';

import '../services.dart';
import '../strings/common.dart';
import '../strings/sources.dart';
import '../widgets/common.dart';

/// 打开数据源的调试面板：列出每次调用的参数、耗时、日志、网络请求、
/// 被丢弃的字段和错误，新的在前。
Future<void> showSourceDebug(BuildContext context) =>
    showDialog<void>(context: context, builder: (_) => const _DebugDialog());

class _DebugDialog extends ConsumerStatefulWidget {
  const _DebugDialog();

  @override
  ConsumerState<_DebugDialog> createState() => _DebugDialogState();
}

class _DebugDialogState extends ConsumerState<_DebugDialog> {
  StreamSubscription<SourceCallRecord>? _sub;

  @override
  void initState() {
    super.initState();
    _sub = ref.read(servicesProvider).sources.recordAdded.listen((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hub = ref.watch(servicesProvider).sources;
    final names = {
      for (final s in ref.watch(sourcesProvider)) s.meta.id: s.meta.name,
    };
    final records = hub.records.reversed.toList();
    final theme = Theme.of(context);
    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 860, maxHeight: 720),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      SSrc.debugTitle,
                      style: theme.textTheme.titleLarge,
                    ),
                  ),
                  TextButton(
                    onPressed: records.isEmpty
                        ? null
                        : () => setState(hub.clearRecords),
                    child: Text(SSrc.debugClear),
                  ),
                  IconButton(
                    tooltip: S.close,
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                SSrc.debugHint(callRecordLimit),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: records.isEmpty
                    ? Center(child: Text(SSrc.debugEmpty))
                    : ListView.builder(
                        itemCount: records.length,
                        itemBuilder: (context, i) => _RecordTile(
                          key: ObjectKey(records[i]),
                          record: records[i],
                          sourceName:
                              names[records[i].sourceId] ?? records[i].sourceId,
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 调试面板里一次调用的全文，也是“复制”得到的内容。
String describeCallRecord(SourceCallRecord r, String sourceName) {
  final out = StringBuffer()
    ..writeln('$sourceName · ${r.function}')
    ..writeln(
      '${SSrc.debugStarted}: ${_clock(r.startedAt)}'
      ' · ${SSrc.debugDuration(r.duration.inMilliseconds)}',
    )
    ..writeln('${SSrc.debugArgs}: ${_json(r.args)}');
  final error = r.error;
  if (error != null) {
    out.writeln('${SSrc.debugError}: ${error.code} ${error.message}');
    if (error.stack != null) out.writeln(error.stack);
  }
  if (r.requests.isNotEmpty) {
    out.writeln('${SSrc.debugRequests}:');
    for (final q in r.requests) {
      out.writeln('  ${_requestLine(q)}');
    }
  }
  if (r.dropped.isNotEmpty) {
    out.writeln('${SSrc.debugDropped}:');
    for (final d in r.dropped) {
      out.writeln('  $d');
    }
  }
  if (r.logs.isNotEmpty) {
    out.writeln('${SSrc.debugLogs}:');
    for (final l in r.logs) {
      out.writeln('  $l');
    }
  }
  return out.toString().trimRight();
}

/// 精确到秒的本地时间。
String _clock(DateTime t) {
  final l = t.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${formatLocalDate(t)} ${two(l.hour)}:${two(l.minute)}:${two(l.second)}';
}

String _json(Object? value) {
  try {
    return const JsonEncoder.withIndent('  ').convert(value);
  } on JsonUnsupportedObjectError {
    return '$value';
  }
}

String _requestLine(SourceRequestLog q) {
  final result = q.error ?? '${q.status ?? '-'}';
  final size = q.bytes == null ? '' : ' · ${SSrc.debugBytes(q.bytes!)}';
  return '[${q.via}] ${q.method} ${q.url} → $result'
      ' · ${SSrc.debugDuration(q.duration.inMilliseconds)}$size';
}

class _RecordTile extends StatelessWidget {
  const _RecordTile({
    super.key,
    required this.record,
    required this.sourceName,
  });

  final SourceCallRecord record;
  final String sourceName;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final r = record;
    final error = r.error;
    final mono = theme.textTheme.bodySmall?.copyWith(
      fontFamily: 'monospace',
      fontFamilyFallback: const ['Consolas', 'Menlo', 'DejaVu Sans Mono'],
    );

    Widget section(String title, List<String> lines) => Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: theme.textTheme.labelMedium?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 2),
          SelectableText(lines.join('\n'), style: mono),
        ],
      ),
    );

    final counts = [
      if (r.requests.isNotEmpty) SSrc.debugRequestCount(r.requests.length),
      if (r.logs.isNotEmpty) SSrc.debugLogCount(r.logs.length),
      if (r.dropped.isNotEmpty) SSrc.debugDroppedCount(r.dropped.length),
    ];
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ExpansionTile(
        shape: const Border(),
        collapsedShape: const Border(),
        leading: Icon(
          error == null ? Icons.check_circle_outline : Icons.error_outline,
          color: error == null ? scheme.primary : scheme.error,
        ),
        title: Text('$sourceName · ${r.function}'),
        subtitle: Text(
          [
            _clock(r.startedAt),
            SSrc.debugDuration(r.duration.inMilliseconds),
            if (error != null) error.code,
            ...counts,
          ].join(' · '),
        ),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              icon: const Icon(Icons.copy, size: 16),
              label: Text(S.copy),
              onPressed: () {
                Clipboard.setData(
                  ClipboardData(text: describeCallRecord(r, sourceName)),
                );
                showMessage(context, S.copied);
              },
            ),
          ),
          if (error != null)
            section(SSrc.debugError, [
              '${error.code} ${error.message}',
              if (error.stack != null) error.stack!,
            ]),
          section(SSrc.debugArgs, [_json(r.args)]),
          if (r.requests.isNotEmpty)
            section(SSrc.debugRequests, [
              for (final q in r.requests) _requestLine(q),
            ]),
          if (r.dropped.isNotEmpty) section(SSrc.debugDropped, r.dropped),
          if (r.logs.isNotEmpty) section(SSrc.debugLogs, r.logs),
        ],
      ),
    );
  }
}
