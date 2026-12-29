import 'dart:async';

import 'package:flutter/services.dart';
import 'package:jujian_store/jujian_store.dart';
import 'package:material_ui/material_ui.dart';

import '../strings/common.dart';

/// 带标题的内容区块。
class SectionCard extends StatelessWidget {
  const SectionCard({
    super.key,
    required this.title,
    required this.child,
    this.actions = const [],
    this.subtitle,
  });

  final String title;
  final String? subtitle;
  final List<Widget> actions;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: theme.textTheme.titleMedium),
                      if (subtitle != null)
                        Text(
                          subtitle!,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                    ],
                  ),
                ),
                ...actions,
              ],
            ),
            const SizedBox(height: 12),
            child,
          ],
        ),
      ),
    );
  }
}

/// “标签：内容”的一行；内容为空时显示“未知”。
class InfoRow extends StatelessWidget {
  const InfoRow(this.label, this.value, {super.key, this.trailing});

  final String label;
  final String? value;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final missing = value == null || value!.isEmpty || value == S.unknown;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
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
            child: missing
                ? const UnknownText()
                : SelectableText(value!, style: theme.textTheme.bodyMedium),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// 未知内容的统一样式。
class UnknownText extends StatelessWidget {
  const UnknownText({super.key, this.text});

  /// 为空时写“未知”。
  final String? text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
        decoration: BoxDecoration(
          color: scheme.tertiaryContainer,
          borderRadius: BorderRadius.circular(4),
        ),
        child: Text(
          text ?? S.unknown,
          style: TextStyle(color: scheme.onTertiaryContainer, fontSize: 13),
        ),
      ),
    );
  }
}

/// 鼠标悬停时显示多行说明；[lines] 为空时不加说明。
class HoverLines extends StatelessWidget {
  const HoverLines({super.key, required this.lines, required this.child});

  final List<String> lines;
  final Widget child;

  @override
  Widget build(BuildContext context) => lines.isEmpty
      ? child
      : Tooltip(
          message: lines.join('\n'),
          waitDuration: const Duration(milliseconds: 250),
          child: child,
        );
}

/// 小标签。
class Tag extends StatelessWidget {
  const Tag(this.text, {super.key, this.color, this.onColor, this.icon});

  final String text;
  final Color? color;
  final Color? onColor;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final fg = onColor ?? scheme.onSecondaryContainer;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color ?? scheme.secondaryContainer,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: fg),
            const SizedBox(width: 3),
          ],
          Flexible(
            child: Text(text, style: TextStyle(color: fg, fontSize: 12)),
          ),
        ],
      ),
    );
  }
}

/// 页面的标题栏和可滚动的内容。
class PageBody extends StatelessWidget {
  const PageBody({
    super.key,
    required this.title,
    required this.children,
    this.actions = const [],
    this.leading,
    this.pinned,
    this.maxWidth = 2600,
  });

  final String title;
  final List<Widget> children;
  final List<Widget> actions;
  final Widget? leading;

  /// 固定在标题栏下方、不随内容滚动的部分，宽度与内容对齐。
  final Widget? pinned;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 12),
          child: Row(
            children: [
              ?leading,
              Expanded(
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.headlineSmall,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              ...actions,
            ],
          ),
        ),
        if (pinned != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Align(
              alignment: Alignment.topLeft,
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: maxWidth),
                child: pinned,
              ),
            ),
          ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
            child: Align(
              alignment: Alignment.topLeft,
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: maxWidth),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: children,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// 把区块排成几栏：宽度不小于 [breakpoint] 时按 [columns] 并排，否则依次
/// 排成一栏。[flex] 是各栏的宽度比例。
class SectionColumns extends StatelessWidget {
  const SectionColumns({
    super.key,
    required this.columns,
    this.flex,
    this.breakpoint = 1000,
  });

  final List<List<Widget>> columns;
  final List<int>? flex;
  final double breakpoint;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      if (box.maxWidth < breakpoint) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [for (final c in columns) ...c],
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (i, c) in columns.indexed) ...[
            if (i > 0) const SizedBox(width: 16),
            Expanded(
              flex: flex?[i] ?? 1,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: c,
              ),
            ),
          ],
        ],
      );
    },
  );
}

/// 空状态的说明。
class EmptyHint extends StatelessWidget {
  const EmptyHint({
    super.key,
    required this.title,
    this.lines = const [],
    this.action,
    this.icon = Icons.inbox_outlined,
  });

  final String title;
  final List<String> lines;
  final Widget? action;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 48, color: theme.colorScheme.outline),
            const SizedBox(height: 12),
            Text(title, style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            for (final l in lines)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  l,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            if (action != null) ...[const SizedBox(height: 12), action!],
          ],
        ),
      ),
    );
  }
}

void showMessage(BuildContext context, String text) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
}

/// 执行一次写入；数据不合法或操作不被允许时提示原因。成功时返回真。
bool runAction(BuildContext context, void Function() action) {
  try {
    action();
    return true;
  } on StoreException catch (e) {
    showMessage(context, S.failed(e.message));
  } on FormatException catch (e) {
    showMessage(context, S.failed(e.message));
  }
  return false;
}

/// 等 [work] 完成，期间显示一个不能关掉的提示。
Future<T> withProgress<T>(
  BuildContext context,
  String message,
  Future<T> work,
) async {
  final navigator = Navigator.of(context, rootNavigator: true);
  unawaited(
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => PopScope(
        canPop: false,
        child: AlertDialog(
          content: Row(
            children: [
              const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2.5),
              ),
              const SizedBox(width: 16),
              Flexible(child: Text(message)),
            ],
          ),
        ),
      ),
    ),
  );
  try {
    return await work;
  } finally {
    navigator.pop();
  }
}

Future<bool> confirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  String? confirmLabel,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(S.cancel),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: Text(confirmLabel ?? S.confirm),
        ),
      ],
    ),
  );
  return ok ?? false;
}

/// 让用户填一段文字；取消时返回空。
Future<String?> promptText(
  BuildContext context, {
  required String title,
  String? label,
  String initial = '',
  int maxLines = 1,
  bool allowEmpty = false,
}) {
  final controller = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: SizedBox(
        width: 420,
        child: TextField(
          controller: controller,
          autofocus: true,
          maxLines: maxLines,
          decoration: InputDecoration(labelText: label),
          onSubmitted: maxLines == 1
              ? (v) => Navigator.pop(context, v.trim())
              : null,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(S.cancel),
        ),
        FilledButton(
          onPressed: () {
            final v = controller.text.trim();
            if (v.isEmpty && !allowEmpty) return;
            Navigator.pop(context, v);
          },
          child: Text(S.confirm),
        ),
      ],
    ),
  );
}

Future<void> copyText(BuildContext context, String text) async {
  await Clipboard.setData(ClipboardData(text: text));
  if (context.mounted) showMessage(context, S.copied);
}

/// 本地时间写成“2026-12-21 16:00”。
String formatLocalTime(DateTime? t) {
  if (t == null) return S.unknown;
  final l = t.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${l.year}-${two(l.month)}-${two(l.day)} ${two(l.hour)}:${two(l.minute)}';
}

String formatLocalDate(DateTime t) {
  final l = t.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${l.year}-${two(l.month)}-${two(l.day)}';
}

final _localTime = RegExp(
  r'^(\d{4})-(\d{1,2})-(\d{1,2})(?:[ T](\d{1,2}):(\d{2}))?$',
);

/// 把“2027-01-10 14:00”或“2027-01-10”读成本地时间；写法不对时返回空。
DateTime? parseLocalTime(String text) {
  final m = _localTime.firstMatch(text.trim());
  if (m == null) return null;
  final month = int.parse(m.group(2)!);
  final day = int.parse(m.group(3)!);
  final hour = int.parse(m.group(4) ?? '0');
  final minute = int.parse(m.group(5) ?? '0');
  if (month < 1 || month > 12 || day < 1 || day > 31) return null;
  if (hour > 23 || minute > 59) return null;
  return DateTime(int.parse(m.group(1)!), month, day, hour, minute);
}

/// 可以点击的一块内容，读屏软件把它当作按钮。
class TapArea extends StatelessWidget {
  const TapArea({super.key, required this.onTap, required this.child});

  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: InkWell(onTap: onTap, child: child),
  );
}
