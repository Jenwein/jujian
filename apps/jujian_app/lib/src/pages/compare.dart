import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:jujian_ai/jujian_ai.dart';
import 'package:jujian_core/jujian_core.dart';
import 'package:material_ui/material_ui.dart';

import '../services.dart';
import '../strings/common.dart';
import '../strings/compare.dart';
import '../strings/images.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'detail_images.dart';

class ComparePage extends ConsumerStatefulWidget {
  const ComparePage({super.key});

  @override
  ConsumerState<ComparePage> createState() => _ComparePageState();
}

class _ComparePageState extends ConsumerState<ComparePage> {
  bool _onlyDiff = false;

  @override
  Widget build(BuildContext context) {
    final all = ref.watch(evaluationsProvider);
    final ids = ref.watch(compareSelectionProvider);
    final selection = ref.read(compareSelectionProvider.notifier);
    final byId = {for (final e in all) e.listing.id: e};
    final picked = [for (final id in ids) ?byId[id]];
    final rest = [
      for (final e in all)
        if (!ids.contains(e.listing.id)) e,
    ];
    final theme = Theme.of(context);

    final picker = Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final e in picked)
          InputChip(
            label: Text(e.listing.title),
            onDeleted: () => selection.toggle(e.listing.id),
          ),
        if (picked.length < compareMax)
          MenuAnchor(
            useRootOverlay: true,
            builder: (context, controller, _) => ActionChip(
              avatar: const Icon(Icons.add, size: 18),
              label: Text(SCompare.addListing),
              onPressed: () =>
                  controller.isOpen ? controller.close() : controller.open(),
            ),
            menuChildren: [
              if (rest.isEmpty) MenuItemButton(child: Text(SCompare.noneLeft)),
              for (final e in rest)
                MenuItemButton(
                  onPressed: () => selection.toggle(e.listing.id),
                  child: Text(
                    tr(
                      '${e.listing.title}（${e.listing.status.label}）',
                      '${e.listing.title} (${e.listing.status.label})',
                    ),
                  ),
                ),
            ],
          ),
      ],
    );

    final ready = picked.length >= compareMin;
    final cmp = ready ? compareListings(picked) : null;
    return PageBody(
      title: S.navCompare,
      maxWidth: 240 + 560.0 * (picked.length < 2 ? 3 : picked.length),
      actions: [
        if (ready)
          FilterChip(
            label: Text(SCompare.onlyDiff),
            selected: _onlyDiff,
            onSelected: (v) => setState(() => _onlyDiff = v),
          ),
      ],
      pinned: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(padding: const EdgeInsets.only(bottom: 12), child: picker),
          if (cmp != null) _header(context, cmp),
        ],
      ),
      children: [
        if (cmp == null)
          Padding(
            padding: const EdgeInsets.only(top: 24),
            child: Text(
              SCompare.pickHint,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          )
        else ...[
          if (cmp.listings.any((e) => e.bundle.cover != null))
            _covers(context, cmp),
          ..._comparison(context, cmp),
        ],
      ],
    );
  }

  /// 每套房源的封面图，点击放大查看这套房源的全部图片。
  Widget _covers(BuildContext context, Comparison cmp) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Table(
        columnWidths: _widths,
        border: TableBorder.all(color: scheme.outlineVariant),
        defaultVerticalAlignment: TableCellVerticalAlignment.middle,
        children: [
          TableRow(
            children: [
              Padding(
                padding: EdgeInsets.all(8),
                child: Text(SImages.compareRow, style: TextStyle(fontSize: 13)),
              ),
              for (final e in cmp.listings)
                Padding(
                  padding: const EdgeInsets.all(6),
                  child: e.bundle.cover == null
                      ? const SizedBox(height: 96)
                      : TapArea(
                          onTap: () => showImageViewer(
                            context,
                            listingId: e.listing.id,
                            initialId: e.bundle.cover!.id,
                          ),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: CoverThumb(
                              bundle: e.bundle,
                              width: 160,
                              height: 96,
                            ),
                          ),
                        ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  static const _widths = <int, TableColumnWidth>{0: FixedColumnWidth(200)};

  /// 每列的房源标题。固定在页面顶部，表格滚动时始终看得到。
  Widget _header(BuildContext context, Comparison cmp) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Table(
      columnWidths: _widths,
      border: TableBorder.all(color: scheme.outlineVariant),
      children: [
        TableRow(
          decoration: BoxDecoration(color: scheme.surfaceContainerHigh),
          children: [
            Padding(padding: EdgeInsets.all(8), child: Text(SCompare.field)),
            for (final e in cmp.listings)
              TapArea(
                onTap: () => context.go('/library/${e.listing.id}'),
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Text(
                    e.listing.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: scheme.primary,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }

  void _showDetails(BuildContext context, String title, CompareCell c) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(c.fullText),
                const SizedBox(height: 8),
                for (final d in c.details)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Text('· $d'),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(S.close),
          ),
        ],
      ),
    );
  }

  List<Widget> _comparison(BuildContext context, Comparison cmp) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final (cautionBg, cautionFg) = cautionColors(scheme);

    Widget cell(CompareRow row, int index) {
      final c = row.cells[index];
      final (Color? bg, Color? fg) = c.bad
          ? (scheme.errorContainer, scheme.onErrorContainer)
          : c.unknown
          ? (scheme.tertiaryContainer, scheme.onTertiaryContainer)
          : c.caution
          ? (cautionBg, cautionFg)
          : c.notApplicable
          ? (null, scheme.onSurfaceVariant)
          : (null, null);
      final text = Text(c.text, style: TextStyle(fontSize: 13, color: fg));
      final Widget main = bg == null
          ? text
          : Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(4),
              ),
              child: text,
            );
      Widget? note;
      if (c.note != null) {
        final hasDetails = c.details.isNotEmpty;
        note = Text(
          c.note!,
          style: TextStyle(
            fontSize: 12,
            color: hasDetails ? scheme.tertiary : scheme.onSurfaceVariant,
            decoration: hasDetails ? TextDecoration.underline : null,
            decorationStyle: TextDecorationStyle.dotted,
          ),
        );
        if (hasDetails) {
          note = HoverLines(
            lines: c.details,
            child: TapArea(
              onTap: () => _showDetails(
                context,
                '${cmp.listings[index].listing.title} · ${row.label}',
                c,
              ),
              child: note,
            ),
          );
        }
      }
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        child: Wrap(
          spacing: 6,
          runSpacing: 2,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [main, ?note],
        ),
      );
    }

    final out = <Widget>[];
    for (final section in cmp.sections) {
      final rows = [
        for (final r in section.rows)
          if (!_onlyDiff || r.differs) r,
      ];
      if (section.rows.isEmpty) continue;
      out.add(
        Padding(
          padding: const EdgeInsets.only(top: 16, bottom: 6),
          child: Text(section.title, style: theme.textTheme.titleMedium),
        ),
      );
      if (rows.isEmpty) {
        out.add(
          Text(SCompare.sameEverywhere, style: theme.textTheme.bodySmall),
        );
        continue;
      }
      out.add(
        Table(
          columnWidths: _widths,
          defaultVerticalAlignment: TableCellVerticalAlignment.middle,
          border: TableBorder.all(color: scheme.outlineVariant),
          children: [
            for (final r in rows)
              TableRow(
                decoration: BoxDecoration(
                  color: r.differs && !_onlyDiff
                      ? scheme.secondaryContainer.withValues(alpha: 0.45)
                      : null,
                ),
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 6,
                    ),
                    child: Text(
                      r.label,
                      style: TextStyle(
                        fontSize: 13,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  for (var i = 0; i < r.cells.length; i++) cell(r, i),
                ],
              ),
          ],
        ),
      );
    }

    Widget dimension(DimensionResult d) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            d.residentName == null
                ? d.title
                : SCompare.forResident(d.title, d.residentName!),
            style: theme.textTheme.titleSmall,
          ),
          Text(
            d.basis,
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 4),
          for (final e in d.entries)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 52,
                    child: Text(
                      d.ranked && e.rank != null
                          ? SCompare.rank(e.rank!)
                          : SCompare.noRank,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: e.rank == 1 && d.ranked ? scheme.primary : null,
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 220,
                    child: Text(e.title, overflow: TextOverflow.ellipsis),
                  ),
                  Expanded(
                    child: Text(e.detail, style: theme.textTheme.bodySmall),
                  ),
                ],
              ),
            ),
        ],
      ),
    );

    out.add(const SizedBox(height: 24));
    out.add(
      SectionCard(
        title: SCompare.conclusions,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [for (final d in cmp.conclusions) dimension(d)],
        ),
      ),
    );
    if (cmp.weighted.isNotEmpty) {
      out.add(
        Card(
          child: ExpansionTile(
            title: Text(SCompare.weighted),
            shape: const Border(),
            expandedCrossAxisAlignment: CrossAxisAlignment.start,
            childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            children: [for (final d in cmp.weighted) dimension(d)],
          ),
        ),
      );
    }
    if (ref.watch(aiReadyProvider)) {
      out.add(
        _AiSummary(
          key: ValueKey([for (final e in cmp.listings) e.listing.id].join(',')),
          comparison: cmp,
        ),
      );
    }
    return out;
  }
}

/// 内置 AI 写的对比小结。换了对比的房源就重新开始。
class _AiSummary extends ConsumerStatefulWidget {
  const _AiSummary({super.key, required this.comparison});

  final Comparison comparison;

  @override
  ConsumerState<_AiSummary> createState() => _AiSummaryState();
}

class _AiSummaryState extends ConsumerState<_AiSummary> {
  String? _text;
  String? _error;
  bool _busy = false;

  Future<void> _make() async {
    final ai = ref.read(servicesProvider).ai.features;
    if (ai == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final text = await ai.compareSummary(widget.comparison);
      if (mounted) setState(() => _text = text);
    } on AiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: SectionCard(
        title: SCompare.aiSummary,
        subtitle: SCompare.aiSummaryHint,
        actions: [
          if (_text != null)
            TextButton(
              onPressed: () => copyText(context, _text!),
              child: Text(S.copy),
            ),
          FilledButton.tonalIcon(
            icon: _busy
                ? const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.auto_awesome, size: 16),
            label: Text(
              _busy
                  ? SCompare.aiSummaryBusy
                  : _text == null
                  ? SCompare.aiSummaryMake
                  : SCompare.aiSummaryRedo,
            ),
            onPressed: _busy ? null : _make,
          ),
        ],
        child: _error != null
            ? Text(
                SCompare.aiSummaryFailed(_error!),
                style: TextStyle(color: theme.colorScheme.error),
              )
            : _text == null
            ? const SizedBox.shrink()
            : SelectableText(_text!),
      ),
    );
  }
}
