import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:jujian_core/jujian_core.dart';
import 'package:material_ui/material_ui.dart';

import '../services.dart';
import '../strings/common.dart';
import '../strings/compare.dart';
import '../widgets/common.dart';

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
            builder: (context, controller, _) => ActionChip(
              avatar: const Icon(Icons.add, size: 18),
              label: const Text(SCompare.addListing),
              onPressed: () =>
                  controller.isOpen ? controller.close() : controller.open(),
            ),
            menuChildren: [
              if (rest.isEmpty)
                const MenuItemButton(child: Text(SCompare.noneLeft)),
              for (final e in rest)
                MenuItemButton(
                  onPressed: () => selection.toggle(e.listing.id),
                  child: Text('${e.listing.title}（${e.listing.status.label}）'),
                ),
            ],
          ),
      ],
    );

    return PageBody(
      title: S.navCompare,
      maxWidth: 240 + 240.0 * (picked.length < 2 ? 3 : picked.length),
      actions: [
        if (picked.length >= compareMin)
          FilterChip(
            label: const Text(SCompare.onlyDiff),
            selected: _onlyDiff,
            onSelected: (v) => setState(() => _onlyDiff = v),
          ),
      ],
      children: [
        Padding(padding: const EdgeInsets.only(bottom: 16), child: picker),
        if (picked.length < compareMin)
          Padding(
            padding: const EdgeInsets.only(top: 24),
            child: Text(
              SCompare.pickHint,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          )
        else
          ..._comparison(context, compareListings(picked)),
      ],
    );
  }

  List<Widget> _comparison(BuildContext context, Comparison cmp) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final widths = <int, TableColumnWidth>{0: const FixedColumnWidth(200)};

    Widget cell(CompareCell c) {
      final text = Text(
        c.text,
        style: TextStyle(
          fontSize: 13,
          color: c.bad
              ? scheme.onErrorContainer
              : c.unknown
              ? scheme.onTertiaryContainer
              : null,
        ),
      );
      if (!c.bad && !c.unknown) {
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: text,
        );
      }
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
        child: Align(
          alignment: Alignment.centerLeft,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
            decoration: BoxDecoration(
              color: c.bad ? scheme.errorContainer : scheme.tertiaryContainer,
              borderRadius: BorderRadius.circular(4),
            ),
            child: text,
          ),
        ),
      );
    }

    final header = TableRow(
      decoration: BoxDecoration(color: scheme.surfaceContainerHigh),
      children: [
        const Padding(padding: EdgeInsets.all(8), child: Text(SCompare.field)),
        for (final e in cmp.listings)
          TapArea(
            onTap: () => context.go('/library/${e.listing.id}'),
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Text(
                e.listing.title,
                style: theme.textTheme.titleSmall?.copyWith(
                  color: scheme.primary,
                ),
              ),
            ),
          ),
      ],
    );

    final out = <Widget>[
      Table(
        columnWidths: widths,
        border: TableBorder.all(color: scheme.outlineVariant),
        children: [header],
      ),
    ];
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
          columnWidths: widths,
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
                  for (final c in r.cells) cell(c),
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
            title: const Text(SCompare.weighted),
            shape: const Border(),
            expandedCrossAxisAlignment: CrossAxisAlignment.start,
            childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            children: [for (final d in cmp.weighted) dimension(d)],
          ),
        ),
      );
    }
    return out;
  }
}
