import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:jujian_core/jujian_core.dart';
import 'package:jujian_store/jujian_store.dart';
import 'package:material_ui/material_ui.dart';

import '../services.dart';
import '../strings/common.dart';
import '../strings/listings.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/field_input.dart';
import 'detail_images.dart';
import 'ingest.dart';

/// 一种结论对应的底色和文字色。
(Color, Color) verdictColors(Verdict verdict, ColorScheme scheme) =>
    switch (verdict) {
      Verdict.satisfied => okColors(scheme),
      Verdict.satisfiedSoFar => cautionColors(scheme),
      Verdict.violated => (scheme.errorContainer, scheme.onErrorContainer),
      Verdict.unknown => (scheme.tertiaryContainer, scheme.onTertiaryContainer),
    };

/// 硬性条件结论对应的文字和颜色。不满足时写明是哪位居住者。
(String, Color, Color) hardVerdictStyle(ListingEval e, ColorScheme scheme) {
  if (!e.hasHardCriteria) {
    return (
      SLib.noHardCriteria,
      scheme.surfaceContainerHighest,
      scheme.onSurfaceVariant,
    );
  }
  final (color, on) = verdictColors(e.hardVerdict, scheme);
  final text = switch (e.hardVerdict) {
    Verdict.satisfied => SLib.hardOk,
    Verdict.satisfiedSoFar => SLib.hardSoFar,
    Verdict.violated => SLib.hardViolatedBy([
      for (final c in e.checks)
        if (c.hardVerdict == Verdict.violated) c.resident.name,
    ]),
    Verdict.unknown => SLib.hardUnknown,
  };
  return (text, color, on);
}

/// 没有完全满足的硬性条件，每条一行，写明是谁的哪一条和实际情况。
List<String> hardDetailLines(ListingEval e) => [
  for (final c in e.checks)
    for (final r in c.hard)
      if (r.verdict != Verdict.satisfied)
        SLib.hardLine(
          c.resident.name,
          describeCriterion(r.criterion),
          r.verdict.label,
          r.actualText,
        ),
  if (e.hardVerdict == Verdict.satisfiedSoFar) SLib.hardSoFarHint,
];

/// 还不知道的关键信息的名称。
List<String> keyUnknownLabels(ListingEval e) => [
  for (final u in e.unknowns)
    if (u.kind == UnknownKind.field && keyFieldKeys.contains(u.key)) u.label,
];

String monthlyText(ListingEval e) {
  final m = e.cost.monthlyTotal;
  return m.hasBasis ? '${formatYuan(m.total)} ${S.yuan}' : SLib.costUnknown;
}

int _verdictRank(ListingEval e) => switch (e.hardVerdict) {
  Verdict.satisfied => 0,
  Verdict.satisfiedSoFar => 1,
  Verdict.unknown => 2,
  Verdict.violated => 3,
};

/// 每位居住者到各目的地的通勤时长，写成“小王 35 分钟”。
List<String> commuteTexts(ListingEval e) => [
  for (final c in e.checks)
    for (var i = 0; i < c.resident.destinations.length; i++)
      SLib.commuteOf(
        c.resident.destinations.length == 1
            ? c.resident.name
            : '${c.resident.name}→${c.resident.destinations[i].name}',
        switch (e.bundle.commuteOf(c.resident.id, i)?.minutes) {
          final int m => SLib.minutes(m),
          null => SLib.commuteUnknown,
        },
      ),
];

int? _commuteSum(ListingEval e) {
  var sum = 0;
  for (final c in e.checks) {
    for (var i = 0; i < c.resident.destinations.length; i++) {
      final m = e.bundle.commuteOf(c.resident.id, i)?.minutes;
      if (m == null) return null;
      sum += m;
    }
  }
  return sum;
}

class LibraryPage extends ConsumerStatefulWidget {
  const LibraryPage({super.key});

  @override
  ConsumerState<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends ConsumerState<LibraryPage> {
  String _keyword = '';
  String? _status;
  String? _rentalType;
  String? _tag;
  int? _priceMin;
  int? _priceMax;
  bool _onlyHardOk = false;
  bool _showRejected = false;
  int _sortColumn = 0;
  bool _sortAscending = true;
  int _filterEpoch = 0;

  bool get _filtering =>
      _keyword.isNotEmpty ||
      _status != null ||
      _rentalType != null ||
      _tag != null ||
      _priceMin != null ||
      _priceMax != null ||
      _onlyHardOk;

  bool _matches(ListingEval e) {
    final l = e.listing;
    if (_status != null && l.status.code != _status) return false;
    if (_rentalType != null && l.rentalType?.code != _rentalType) return false;
    if (_tag != null && !l.tags.contains(_tag)) return false;
    final rent = e.bundle.lease.monthlyRent;
    if (_priceMin != null && (rent == null || rent < _priceMin!)) return false;
    if (_priceMax != null && (rent == null || rent > _priceMax!)) return false;
    if (_onlyHardOk && !e.hardVerdict.isSatisfied) return false;
    if (_keyword.isNotEmpty) {
      final c = e.bundle.community;
      final text = [
        l.title,
        l.notes,
        l.addressText,
        l.subwayStation,
        c?.name,
        c?.districtName,
        c?.businessArea,
        ...l.tags,
      ].whereType<String>().join('\n').toLowerCase();
      if (!text.contains(_keyword.toLowerCase())) return false;
    }
    return true;
  }

  void _clear() => setState(() {
    _keyword = '';
    _status = _rentalType = _tag = null;
    _priceMin = _priceMax = null;
    _onlyHardOk = false;
    _filterEpoch++;
  });

  Future<void> _create(Future<Object?> Function() run) async {
    final result = await run();
    if (!mounted) return;
    if (result case IngestResult(:final listingId)) {
      context.go('/library/$listingId');
    }
  }

  Widget _newButton() => MenuAnchor(
    useRootOverlay: true,
    builder: (context, controller, _) => FilledButton.icon(
      icon: const Icon(Icons.add),
      label: Text(SLib.newListing),
      onPressed: () =>
          controller.isOpen ? controller.close() : controller.open(),
    ),
    menuChildren: [
      MenuItemButton(
        leadingIcon: const Icon(Icons.edit_note),
        onPressed: () => _create(() => createFromForm(context, ref)),
        child: Text(SLib.manual),
      ),
      MenuItemButton(
        leadingIcon: const Icon(Icons.content_paste),
        onPressed: () => _create(() => createFromPaste(context, ref)),
        child: Text(SLib.paste),
      ),
      MenuItemButton(
        leadingIcon: const Icon(Icons.upload_file),
        onPressed: () => importExchangeFile(context, ref),
        child: Text(SLib.importFile),
      ),
    ],
  );

  Widget _filters(List<ListingEval> all) {
    final tags = {for (final e in all) ...e.listing.tags}.toList()..sort();
    Widget dropdown(
      String allLabel,
      String? value,
      List<(String, String)> options,
      void Function(String?) onChanged,
    ) => DropdownButtonHideUnderline(
      child: DropdownButton<String?>(
        value: value,
        isDense: true,
        items: [
          DropdownMenuItem(child: Text(allLabel)),
          for (final (code, label) in options)
            DropdownMenuItem(value: code, child: Text(label)),
        ],
        onChanged: (v) => setState(() => onChanged(v)),
      ),
    );
    return Wrap(
      key: ValueKey(_filterEpoch),
      spacing: 16,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        SizedBox(
          width: 200,
          child: TextField(
            decoration: InputDecoration(
              isDense: true,
              prefixIcon: Icon(Icons.search, size: 18),
              hintText: SLib.keyword,
              border: OutlineInputBorder(),
            ),
            onChanged: (v) => setState(() => _keyword = v.trim()),
          ),
        ),
        dropdown(SLib.allStatuses, _status, [
          for (final s in ListingStatus.values) (s.code, s.label),
        ], (v) => _status = v),
        dropdown(SLib.allTypes, _rentalType, [
          for (final t in RentalType.values) (t.code, t.label),
        ], (v) => _rentalType = v),
        if (tags.isNotEmpty)
          dropdown(SLib.allTags, _tag, [
            for (final t in tags) (t, t),
          ], (v) => _tag = v),
        ValueTextField<int>(
          width: 130,
          label: SLib.priceMin,
          value: _priceMin,
          format: formatYuan,
          parse: parseYuan,
          errorText: S.invalidMoney,
          onChanged: (v) => setState(() => _priceMin = v),
        ),
        ValueTextField<int>(
          width: 130,
          label: SLib.priceMax,
          value: _priceMax,
          format: formatYuan,
          parse: parseYuan,
          errorText: S.invalidMoney,
          onChanged: (v) => setState(() => _priceMax = v),
        ),
        FilterChip(
          label: Text(SLib.onlyHardOk),
          selected: _onlyHardOk,
          onSelected: (v) => setState(() => _onlyHardOk = v),
        ),
        if (_filtering)
          TextButton(onPressed: _clear, child: Text(SLib.clearFilters)),
      ],
    );
  }

  Widget _board(List<ListingEval> shown) {
    final theme = Theme.of(context);
    final rejected = [
      for (final e in shown)
        if (e.listing.status == ListingStatus.rejected) e,
    ];
    final columns = ListingStatus.values.length - (_showRejected ? 0 : 1);
    Widget column(
      ListingStatus status,
      List<ListingEval> items,
      double width,
    ) => Container(
      width: width,
      margin: const EdgeInsets.only(right: 12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 8, 6),
            child: Row(
              children: [
                Text(status.label, style: theme.textTheme.titleSmall),
                const SizedBox(width: 6),
                Text('${items.length}', style: theme.textTheme.bodySmall),
                const Spacer(),
                if (status == ListingStatus.rejected)
                  TextButton(
                    onPressed: () => setState(() => _showRejected = false),
                    child: Text(SLib.foldRejected),
                  ),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
              children: [for (final e in items) _ListingCard(eval: e)],
            ),
          ),
        ],
      ),
    );
    return LayoutBuilder(
      builder: (context, box) {
        // 各栏平分窗口的宽度，放不下时保持最小宽度并横向滚动。
        final folded = rejected.isNotEmpty && !_showRejected;
        final space = box.maxWidth - 36 - (folded ? 180 : 0);
        final width = max(292.0, space / columns - 12);
        return ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(24, 0, 12, 24),
          children: [
            for (final s in ListingStatus.values)
              if (s != ListingStatus.rejected)
                column(s, [
                  for (final e in shown)
                    if (e.listing.status == s) e,
                ], width),
            if (_showRejected)
              column(ListingStatus.rejected, rejected, width)
            else if (rejected.isNotEmpty)
              Align(
                alignment: Alignment.topLeft,
                child: OutlinedButton(
                  onPressed: () => setState(() => _showRejected = true),
                  child: Text(SLib.rejectedFolded(rejected.length)),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _table(List<ListingEval> shown) {
    final theme = Theme.of(context);
    final rejectedCount = shown
        .where((e) => e.listing.status == ListingStatus.rejected)
        .length;
    final rows = [
      for (final e in shown)
        if (_showRejected ||
            _status == ListingStatus.rejected.code ||
            e.listing.status != ListingStatus.rejected)
          e,
    ];
    int compare(ListingEval a, ListingEval b) {
      int nulls(Comparable<Object>? x, Comparable<Object>? y) {
        if (x == null && y == null) return 0;
        if (x == null) return 1;
        if (y == null) return -1;
        return _sortAscending ? x.compareTo(y) : y.compareTo(x);
      }

      return switch (_sortColumn) {
        1 => nulls(a.bundle.community?.name, b.bundle.community?.name),
        2 => nulls(a.listing.status.index, b.listing.status.index),
        3 => nulls(
          a.cost.monthlyTotal.hasBasis ? a.cost.monthlyTotal.total : null,
          b.cost.monthlyTotal.hasBasis ? b.cost.monthlyTotal.total : null,
        ),
        4 => nulls(_commuteSum(a), _commuteSum(b)),
        5 => nulls(_verdictRank(a), _verdictRank(b)),
        6 => nulls(
          a.keyUnknownCount * 1000 + a.riskUnknownCount,
          b.keyUnknownCount * 1000 + b.riskUnknownCount,
        ),
        7 => nulls(a.listing.availability.index, b.listing.availability.index),
        _ => nulls(a.listing.title, b.listing.title),
      };
    }

    rows.sort(compare);
    final anyCover = rows.any((e) => e.bundle.cover != null);
    final selection = ref.watch(compareSelectionProvider);
    DataColumn col(String label, {bool numeric = false, String? tooltip}) =>
        DataColumn(
          label: Text(label),
          columnWidth: const IntrinsicColumnWidth(flex: 1),
          numeric: numeric,
          tooltip: tooltip,
          onSort: (i, asc) => setState(() {
            _sortColumn = i;
            _sortAscending = asc;
          }),
        );
    return LayoutBuilder(
      builder: (context, box) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minWidth: max(0, box.maxWidth - 48),
                ),
                child: DataTable(
                  columnSpacing: 28,
                  horizontalMargin: 12,
                  sortColumnIndex: _sortColumn,
                  sortAscending: _sortAscending,
                  showCheckboxColumn: true,
                  columns: [
                    col(SLib.colTitle),
                    col(SLib.colCommunity),
                    col(SLib.colStatus),
                    col(SLib.colMonthly, numeric: true),
                    col(SLib.colCommute),
                    col(SLib.colHard),
                    col(SLib.colUnknown, tooltip: SLib.colUnknownHint),
                    col(SLib.colAvailability),
                  ],
                  rows: [
                    for (final e in rows)
                      DataRow(
                        selected: selection.contains(e.listing.id),
                        onSelectChanged: (_) => ref
                            .read(compareSelectionProvider.notifier)
                            .toggle(e.listing.id),
                        cells: [
                          DataCell(
                            TapArea(
                              onTap: () =>
                                  context.go('/library/${e.listing.id}'),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (anyCover)
                                    Padding(
                                      padding: const EdgeInsets.only(right: 8),
                                      child: SizedBox(
                                        width: 52,
                                        height: 39,
                                        child: CoverThumb(
                                          bundle: e.bundle,
                                          width: 52,
                                          height: 39,
                                          radius: 4,
                                        ),
                                      ),
                                    ),
                                  ConstrainedBox(
                                    constraints: const BoxConstraints(
                                      maxWidth: 260,
                                    ),
                                    child: Text(
                                      e.listing.title,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color:
                                            e.listing.availability ==
                                                Availability.gone
                                            ? theme.colorScheme.onSurfaceVariant
                                            : theme.colorScheme.primary,
                                        decoration:
                                            e.listing.availability ==
                                                Availability.gone
                                            ? TextDecoration.lineThrough
                                            : null,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          DataCell(
                            Text(e.bundle.community?.name ?? SLib.noCommunity),
                          ),
                          DataCell(Text(e.listing.status.label)),
                          DataCell(_monthlyCell(e, theme)),
                          DataCell(Text(commuteTexts(e).join(tr('；', '; ')))),
                          DataCell(
                            HoverLines(
                              lines: hardDetailLines(e),
                              child: Text(
                                hardVerdictStyle(e, theme.colorScheme).$1,
                              ),
                            ),
                          ),
                          DataCell(
                            HoverLines(
                              lines: keyUnknownLabels(e),
                              child: Text(
                                SLib.unknownBrief(
                                  e.keyUnknownCount,
                                  e.riskUnknownCount,
                                ),
                              ),
                            ),
                          ),
                          DataCell(
                            Text(
                              e.listing.availability.label,
                              style: e.listing.availability == Availability.gone
                                  ? TextStyle(
                                      color: theme.colorScheme.error,
                                      fontWeight: FontWeight.w600,
                                    )
                                  : null,
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
            if (!_showRejected &&
                rejectedCount > 0 &&
                _status != ListingStatus.rejected.code)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: OutlinedButton(
                  onPressed: () => setState(() => _showRejected = true),
                  child: Text(SLib.rejectedFolded(rejectedCount)),
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// 列表里的月均总成本：数字后面带“不含 N 项”，悬停看是哪几项。
  Widget _monthlyCell(ListingEval e, ThemeData theme) {
    final m = e.cost.monthlyTotal;
    if (!m.hasBasis || m.isComplete) return Text(monthlyText(e));
    return HoverLines(
      lines: m.excluded,
      child: Text.rich(
        TextSpan(
          text: monthlyText(e),
          children: [
            TextSpan(
              text: '  ${SLib.excludedCount(m.excluded.length)}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.tertiary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final all = ref.watch(evaluationsProvider);
    final settings = ref.watch(servicesProvider).settings;
    final asBoard = settings.libraryAsBoard;
    final selection = ref.watch(compareSelectionProvider);
    final theme = Theme.of(context);
    final shown = [
      for (final e in all)
        if (_matches(e)) e,
    ];

    final Widget content;
    if (all.isEmpty) {
      content = EmptyHint(
        icon: Icons.home_outlined,
        title: SLib.emptyTitle,
        lines: [
          tr(
            '${SLib.manual}：${SLib.manualHint}',
            '${SLib.manual}: ${SLib.manualHint}',
          ),
          tr(
            '${SLib.paste}：${SLib.pasteHint}',
            '${SLib.paste}: ${SLib.pasteHint}',
          ),
          tr(
            '${SLib.importFile}：${SLib.importHint}',
            '${SLib.importFile}: ${SLib.importHint}',
          ),
        ],
      );
    } else if (shown.isEmpty) {
      content = EmptyHint(title: SLib.noMatch);
    } else {
      content = asBoard ? _board(shown) : _table(shown);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 12),
          child: Row(
            children: [
              Text(S.navLibrary, style: theme.textTheme.headlineSmall),
              const Spacer(),
              if (selection.isNotEmpty) ...[
                Text(SLib.compareSelected(selection.length)),
                TextButton(
                  onPressed: () =>
                      ref.read(compareSelectionProvider.notifier).clear(),
                  child: Text(SLib.clearSelection),
                ),
                FilledButton.tonal(
                  onPressed: selection.length >= compareMin
                      ? () => context.go('/compare')
                      : null,
                  child: Text(SLib.goCompare),
                ),
                const SizedBox(width: 16),
              ],
              SegmentedButton<bool>(
                showSelectedIcon: false,
                segments: [
                  ButtonSegment(
                    value: true,
                    icon: Icon(Icons.view_kanban_outlined, size: 18),
                    label: Text(SLib.board),
                  ),
                  ButtonSegment(
                    value: false,
                    icon: Icon(Icons.table_rows_outlined, size: 18),
                    label: Text(SLib.list),
                  ),
                ],
                selected: {asBoard},
                onSelectionChanged: (s) =>
                    setState(() => settings.libraryAsBoard = s.first),
              ),
              const SizedBox(width: 16),
              _newButton(),
            ],
          ),
        ),
        if (all.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
            child: _filters(all),
          ),
        Expanded(child: content),
      ],
    );
  }
}

class _ListingCard extends ConsumerWidget {
  const _ListingCard({required this.eval});

  final ListingEval eval;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final e = eval;
    final l = e.listing;
    final selected = ref.watch(compareSelectionProvider).contains(l.id);
    final hints = ref.watch(duplicateHintsProvider)[l.id] ?? const [];
    final (hardText, hardColor, hardOn) = hardVerdictStyle(e, scheme);
    final m = e.cost.monthlyTotal;
    final commutes = commuteTexts(e);
    final gone = l.availability == Availability.gone;
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      clipBehavior: Clip.antiAlias,
      child: TapArea(
        onTap: () => context.go('/library/${l.id}'),
        child: Opacity(
          opacity: gone ? 0.55 : 1,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (e.bundle.cover != null)
                LayoutBuilder(
                  builder: (context, box) => CoverThumb(
                    bundle: e.bundle,
                    width: box.maxWidth,
                    height: 120,
                    radius: 0,
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 4, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            l.title,
                            style: theme.textTheme.titleSmall,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        Tooltip(
                          message: SLib.compareCheck,
                          child: Checkbox(
                            visualDensity: VisualDensity.compact,
                            value: selected,
                            onChanged: (_) => ref
                                .read(compareSelectionProvider.notifier)
                                .toggle(l.id),
                          ),
                        ),
                      ],
                    ),
                    Text(
                      e.bundle.community?.name ?? SLib.noCommunity,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.end,
                      children: [
                        Text(
                          m.hasBasis ? formatYuan(m.total) : SLib.costUnknown,
                          style: theme.textTheme.titleMedium,
                        ),
                        if (m.hasBasis) ...[
                          Text(
                            ' ${S.yuan}${SLib.perMonth}',
                            style: theme.textTheme.bodySmall,
                          ),
                          if (m.excluded.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(left: 6),
                              child: HoverLines(
                                lines: m.excluded,
                                child: Text(
                                  SLib.excludedCount(m.excluded.length),
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: scheme.tertiary,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ],
                    ),
                    if (commutes.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 2, right: 8),
                        child: Text(
                          commutes.join(tr('；', '; ')),
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                    const SizedBox(height: 8),
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          HoverLines(
                            lines: hardDetailLines(e),
                            child: Tag(
                              hardText,
                              color: hardColor,
                              onColor: hardOn,
                            ),
                          ),
                          if (e.keyUnknownCount > 0)
                            HoverLines(
                              lines: keyUnknownLabels(e),
                              child: Tag(
                                SLib.keyUnknownCount(e.keyUnknownCount),
                                color: scheme.tertiaryContainer,
                                onColor: scheme.onTertiaryContainer,
                              ),
                            ),
                          if (e.riskUnknownCount > 0)
                            Tag(
                              SLib.riskUnknownCount(e.riskUnknownCount),
                              color: scheme.surfaceContainerHighest,
                              onColor: scheme.onSurfaceVariant,
                            ),
                          Tag(
                            l.availability.label,
                            icon: gone ? Icons.block : null,
                            color: gone
                                ? scheme.errorContainer
                                : scheme.surfaceContainerHighest,
                            onColor: gone
                                ? scheme.onErrorContainer
                                : scheme.onSurfaceVariant,
                          ),
                          if (hints.isNotEmpty)
                            TapArea(
                              onTap: () => showMergeDialog(
                                context,
                                ref,
                                listingId: l.id,
                                finding: hints.first,
                              ),
                              child: Tag(
                                SLib.maybeDuplicate,
                                icon: Icons.copy_all_outlined,
                                color: scheme.errorContainer,
                                onColor: scheme.onErrorContainer,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
