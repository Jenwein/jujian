import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:jujian_core/jujian_core.dart';
import 'package:jujian_source_runtime/jujian_source_runtime.dart';
import 'package:jujian_store/jujian_store.dart';
import 'package:material_ui/material_ui.dart';

import '../services.dart';
import '../strings/common.dart';
import '../strings/detail.dart';
import '../strings/listings.dart';
import '../strings/sources.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'detail_images.dart';
import 'detail_records.dart';
import 'ingest.dart';
import 'library.dart' show hardDetailLines, hardVerdictStyle, verdictColors;
import 'listing_form.dart';

class DetailPage extends ConsumerWidget {
  const DetailPage({super.key, required this.listingId});

  final String listingId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(revisionProvider);
    final wb = ref.read(workbenchProvider);
    final eval = wb.evaluation(listingId);
    final ctx = ref.watch(projectContextProvider);
    if (eval == null || ctx == null) {
      return EmptyHint(
        title: SDetail.notFound,
        action: FilledButton(
          onPressed: () => context.go('/library'),
          child: Text(SDetail.backToLibrary),
        ),
      );
    }
    final bundle = eval.bundle;
    final l = bundle.listing;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final hints = ref.watch(duplicateHintsProvider)[listingId] ?? const [];
    ref.watch(sourcesProvider);
    final checkable = ref.read(servicesProvider).sources.checkTarget(bundle);

    Future<void> setStatus(ListingStatus status) async {
      String? reason;
      if (status == ListingStatus.rejected) {
        reason = await promptText(
          context,
          title: SDetail.rejectTitle,
          label: SDetail.rejectReason,
          initial: l.rejectReason ?? '',
          maxLines: 3,
        );
        if (reason == null || !context.mounted) return;
      }
      runAction(
        context,
        () => wb.setStatus(listingId, status, rejectReason: reason),
      );
    }

    Future<void> edit(List<FieldGroup> groups) async {
      final before = listingValues(bundle);
      final form = await showListingForm(
        context,
        title: SLib.formEditTitle,
        groups: groups,
        initial: before,
        withClaim: groups.any(
          (g) => listingFields.any((f) => f.group == g && f.isKey),
        ),
        contacts: bundle.contacts,
      );
      if (form == null || !context.mounted) return;
      final changed = form.changedFrom(before);
      if (changed.isEmpty) {
        showNothingChanged(context);
        return;
      }
      runAction(
        context,
        () => wb.updateListing(
          listingId,
          changed,
          claim: ClaimInfo(statedBy: form.statedBy, verified: form.verified),
        ),
      );
    }

    Widget editButton(List<FieldGroup> groups) => TextButton.icon(
      icon: const Icon(Icons.edit_outlined, size: 16),
      label: Text(S.edit),
      onPressed: () => edit(groups),
    );

    final values = listingValues(bundle);
    final claims = claimsByField(bundle.claims);

    Widget? fieldMark(FieldSpec f) {
      final own = claims[f.key] ?? const <FieldClaim>[];
      final conflict = eval.conflicts.contains(f.key);
      if (own.isEmpty && !conflict) return null;
      final current = currentClaim(own);
      final (text, color, on) = current == null
          ? (SDetail.conflict, scheme.errorContainer, scheme.onErrorContainer)
          : current.verified
          ? (SDetail.markVerified, okColors(scheme).$1, okColors(scheme).$2)
          : current.origin == ClaimOrigin.ai
          ? (
              SDetail.markAi,
              scheme.tertiaryContainer,
              scheme.onTertiaryContainer,
            )
          : (
              SDetail.markStated,
              scheme.surfaceContainerHighest,
              scheme.onSurfaceVariant,
            );
      return TapArea(
        onTap: () => showClaimsDialog(context, listingId: listingId, spec: f),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (conflict && current != null)
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: Tag(
                  SDetail.conflict,
                  icon: Icons.warning_amber,
                  color: scheme.errorContainer,
                  onColor: scheme.onErrorContainer,
                ),
              ),
            Tag(text, color: color, onColor: on),
          ],
        ),
      );
    }

    List<Widget> fieldRows(List<FieldGroup> groups) => [
      for (final f in listingFields)
        if (groups.contains(f.group) && f.appliesTo(l))
          InfoRow(
            f.label,
            values[f.key] == null ? null : f.format(values[f.key]),
            trailing: fieldMark(f),
          ),
    ];

    final c = bundle.community;

    final Widget overviewSection = SectionCard(
      title: SDetail.overview,
      actions: [
        editButton(const [FieldGroup.overview, FieldGroup.location]),
      ],
      child: Column(
        children: [
          ...fieldRows(const [FieldGroup.overview]),
          InfoRow(
            SDetail.community,
            c == null
                ? null
                : [c.name, ?c.districtName, ?c.businessArea].join(' · '),
            trailing: TextButton(
              onPressed: () =>
                  showCommunityDialog(context, ref, bundle: bundle),
              child: Text(SDetail.communityEdit),
            ),
          ),
          ...fieldRows(const [FieldGroup.location]),
          InfoRow(
            SDetail.availability,
            l.availabilityCheckedAt == null
                ? l.availability.label
                : SDetail.availabilityChecked(
                    formatLocalDate(l.availabilityCheckedAt!),
                    l.availability.label,
                  ),
          ),
        ],
      ),
    );
    final Widget houseSection = SectionCard(
      title: SDetail.house,
      actions: [
        editButton(const [FieldGroup.house, FieldGroup.shared]),
      ],
      child: Column(
        children: fieldRows(const [FieldGroup.house, FieldGroup.shared]),
      ),
    );
    final Widget leaseSection = SectionCard(
      title: SDetail.lease,
      actions: [
        editButton(const [FieldGroup.terms, FieldGroup.fees]),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _CostBox(
                  title: SDetail.monthlyTotal,
                  summary: eval.cost.monthlyTotal,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _CostBox(
                  title: SDetail.moveInCost,
                  summary: eval.cost.moveInCost,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ...fieldRows(const [FieldGroup.terms, FieldGroup.fees]),
        ],
      ),
    );
    final Widget hardSection = SectionCard(
      title: SDetail.hardCriteria,
      child: _HardCriteria(eval: eval),
    );
    final mapState =
        ref.watch(mapStateProvider).value ??
        ref.read(servicesProvider).map.state;
    final Widget commuteSection = SectionCard(
      title: SDetail.commute,
      actions: [
        if (mapState.configured)
          Tooltip(
            message: SDetail.commuteRecomputeTip,
            child: TextButton(
              onPressed: mapState.running
                  ? null
                  : () async {
                      final report = await ref
                          .read(servicesProvider)
                          .map
                          .recompute(bundle.listing.id);
                      if (report == null || !context.mounted) return;
                      showMessage(
                        context,
                        report.error?.message ??
                            (report.notes.isNotEmpty
                                ? report.notes.join('\n')
                                : bundle.listing.lng == null &&
                                      !report.changedAnything
                                ? SDetail.commuteNoAddress
                                : SDetail.commuteRecomputed),
                      );
                    },
              child: Text(
                mapState.running
                    ? SDetail.commuteComputing
                    : SDetail.commuteRecompute,
              ),
            ),
          ),
      ],
      child: _Commutes(bundle: bundle, ctx: ctx),
    );
    final Widget risksSection = SectionCard(
      title: SDetail.risks,
      subtitle: SDetail.riskSummary(
        eval.riskProblemCount,
        eval.riskUnknownCount,
      ),
      child: _Risks(eval: eval),
    );
    final Widget sourcesSection = SourcesSection(bundle: bundle);
    final Widget viewingsSection = ViewingsSection(bundle: bundle);
    final Widget contactsSection = ContactsSection(bundle: bundle);
    final Widget notesSection = SectionCard(
      title: SDetail.reviewNotes,
      actions: [
        TextButton.icon(
          icon: const Icon(Icons.add_comment_outlined, size: 16),
          label: Text(SDetail.appendNote),
          onPressed: () async {
            final text = await promptText(
              context,
              title: SDetail.appendNote,
              maxLines: 4,
            );
            if (text == null || !context.mounted) return;
            runAction(context, () => wb.addNote(listingId, text));
          },
        ),
        editButton(const [FieldGroup.review]),
      ],
      child: Column(children: fieldRows(const [FieldGroup.review])),
    );

    return ImageDropArea(
      listingId: listingId,
      child: PageBody(
        title: l.title,
        leading: IconButton(
          tooltip: S.back,
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.go('/library'),
        ),
        actions: [
          FilledButton.tonalIcon(
            icon: const Icon(Icons.help_outline, size: 18),
            label: Text(SDetail.questions),
            onPressed: () {
              final ai = ref.read(aiReadyProvider)
                  ? ref.read(servicesProvider).ai.features
                  : null;
              showQuestionsDialog(
                context,
                eval.questions,
                organize: ai == null ? null : () => ai.viewingQuestions(eval),
              );
            },
          ),
          const SizedBox(width: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              border: Border.all(color: scheme.outline),
              borderRadius: BorderRadius.circular(8),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<ListingStatus>(
                value: l.status,
                items: [
                  for (final s in ListingStatus.values)
                    DropdownMenuItem(value: s, child: Text(s.label)),
                ],
                onChanged: (s) {
                  if (s != null && s != l.status) setStatus(s);
                },
              ),
            ),
          ),
          PopupMenuButton<String>(
            tooltip: S.moreActions,
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'delete',
                child: Text(SDetail.deleteListing),
              ),
            ],
            onSelected: (_) async {
              if (await confirmDialog(
                    context,
                    title: SDetail.deleteListing,
                    message: S.deleteConfirm(SDetail.listingWord),
                    confirmLabel: S.delete,
                  ) &&
                  context.mounted) {
                if (runAction(context, () => wb.deleteListing(listingId))) {
                  context.go('/library');
                }
              }
            },
          ),
        ],
        children: [
          for (final h in hints)
            Card(
              color: scheme.errorContainer,
              margin: const EdgeInsets.only(bottom: 12),
              child: ListTile(
                leading: Icon(
                  Icons.copy_all_outlined,
                  color: scheme.onErrorContainer,
                ),
                title: Text(
                  SDetail.duplicateHint(
                    wb.bundle(h.listingId)?.listing.title ?? '',
                    h.tier.label,
                    h.reasonText,
                  ),
                  style: TextStyle(color: scheme.onErrorContainer),
                ),
                trailing: FilledButton.tonal(
                  onPressed: () async {
                    final kept = await showMergeDialog(
                      context,
                      ref,
                      listingId: listingId,
                      finding: h,
                    );
                    if (kept != null && kept != listingId && context.mounted) {
                      context.go('/library/$kept');
                    }
                  },
                  child: Text(SDetail.review),
                ),
              ),
            ),
          if (l.status == ListingStatus.rejected && l.rejectReason != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                SDetail.rejectedBecause(l.rejectReason!),
                style: TextStyle(color: scheme.error),
              ),
            ),
          _Summary(
            eval: eval,
            onAvailability: (a) =>
                runAction(context, () => wb.setAvailability(listingId, a)),
            checkLabel: checkable == null
                ? null
                : SSrc.checkWith(checkable.$1.meta.name),
            onCheck: checkable == null
                ? null
                : () => _checkAvailability(
                    context,
                    ref,
                    listingId,
                    checkable.$1,
                    checkable.$2,
                  ),
          ),
          ImagesSection(bundle: bundle),
          LayoutBuilder(
            builder: (context, constraints) {
              final left = [
                overviewSection,
                houseSection,
                leaseSection,
                sourcesSection,
                notesSection,
              ];
              final right = [
                hardSection,
                commuteSection,
                risksSection,
                viewingsSection,
                contactsSection,
              ];
              if (constraints.maxWidth < 1040) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    overviewSection,
                    houseSection,
                    leaseSection,
                    hardSection,
                    commuteSection,
                    risksSection,
                    sourcesSection,
                    viewingsSection,
                    contactsSection,
                    notesSection,
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: left,
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: right,
                    ),
                  ),
                ],
              );
            },
          ),
          HistorySection(listingId: listingId),
        ],
      ),
    );
  }
}

class _CostBox extends StatelessWidget {
  const _CostBox({required this.title, required this.summary});

  final String title;
  final CostSummary summary;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: theme.textTheme.bodySmall),
          const SizedBox(height: 2),
          if (summary.hasBasis)
            Text(
              formatMoney(summary.total),
              style: theme.textTheme.headlineSmall,
            )
          else ...[
            UnknownText(text: SDetail.costNoBasis),
            Text(summary.unknownReason ?? '', style: theme.textTheme.bodySmall),
          ],
          const SizedBox(height: 8),
          for (final line in summary.lines)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 1),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      line.detail == null
                          ? line.label
                          : tr(
                              '${line.label}（${line.detail}）',
                              '${line.label} (${line.detail})',
                            ),
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                  Text(
                    formatMoney(line.amount),
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          if (summary.excluded.isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: scheme.tertiaryContainer,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                tr(
                  '${SDetail.excluded}：${summary.excluded.join('、')}',
                  '${SDetail.excluded}: ${summary.excluded.join(', ')}',
                ),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onTertiaryContainer,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _HardCriteria extends StatelessWidget {
  const _HardCriteria({required this.eval});

  final ListingEval eval;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    if (eval.checks.isEmpty) return Text(SDetail.noResidents);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final check in eval.checks) ...[
          Padding(
            padding: const EdgeInsets.only(top: 4, bottom: 4),
            child: Text(check.resident.name, style: theme.textTheme.titleSmall),
          ),
          if (check.hard.isEmpty)
            Text(SDetail.noCriteria, style: theme.textTheme.bodySmall),
          for (final r in check.hard)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                children: [
                  SizedBox(
                    width: 116,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: HoverLines(
                        lines: [
                          if (r.verdict == Verdict.satisfiedSoFar)
                            SLib.hardSoFarHint,
                        ],
                        child: Tag(
                          r.verdict.label,
                          color: verdictColors(r.verdict, scheme).$1,
                          onColor: verdictColors(r.verdict, scheme).$2,
                        ),
                      ),
                    ),
                  ),
                  Expanded(child: Text(describeCriterion(r.criterion))),
                  Text(
                    SDetail.actual(r.actualText),
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
        ],
      ],
    );
  }
}

class _Commutes extends ConsumerWidget {
  const _Commutes({required this.bundle, required this.ctx});

  final ListingBundle bundle;
  final ProjectContext ctx;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final wb = ref.read(workbenchProvider);
    final rows = <Widget>[];
    for (final r in ctx.residents) {
      for (var i = 0; i < r.destinations.length; i++) {
        final d = r.destinations[i];
        final result = bundle.commuteOf(r.id, i);
        final minutes = result?.minutes;
        rows.add(
          InfoRow(
            '${r.name} → ${d.name}',
            minutes == null
                ? null
                : [
                    SDetail.minutes(minutes),
                    d.mode.label,
                    if (result?.origin == CommuteOrigin.map)
                      SDetail.commuteByMap,
                    if (d.maxMinutes != null && minutes > d.maxMinutes!)
                      SLib.overLimit,
                  ].join(' · '),
            trailing: TextButton(
              onPressed: () async {
                final text = await promptText(
                  context,
                  title: '${r.name} → ${d.name}',
                  label: SDetail.commuteMinutes,
                  initial: minutes?.toString() ?? '',
                  allowEmpty: true,
                );
                if (text == null || !context.mounted) return;
                final value = text.isEmpty ? null : int.tryParse(text);
                if (text.isNotEmpty && value == null) {
                  showMessage(context, S.invalidNumber);
                  return;
                }
                runAction(
                  context,
                  () => wb.setCommute(bundle.listing.id, r.id, i, value),
                );
              },
              child: Text(minutes == null ? SDetail.fill : SDetail.modify),
            ),
          ),
        );
      }
    }
    if (rows.isEmpty) return Text(SDetail.noDestinations);
    return Column(children: rows);
  }
}

class _Risks extends ConsumerWidget {
  const _Risks({required this.eval});

  final ListingEval eval;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final wb = ref.read(workbenchProvider);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final (_, cautionFg) = cautionColors(scheme);
    final id = eval.listing.id;
    return Column(
      children: [
        for (final (item, state, note) in eval.risks)
          Container(
            padding: const EdgeInsets.only(left: 6),
            decoration: BoxDecoration(
              color: state == RiskState.problem
                  ? scheme.errorContainer.withValues(alpha: 0.55)
                  : null,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Row(
              children: [
                Icon(
                  switch (state) {
                    RiskState.problem => Icons.error,
                    RiskState.unknown => Icons.help_outline,
                    RiskState.ok => Icons.check_circle_outline,
                  },
                  size: 16,
                  color: switch (state) {
                    RiskState.problem => scheme.error,
                    RiskState.unknown => cautionFg,
                    RiskState.ok => okColors(scheme).$2,
                  },
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      text: item.label,
                      style: TextStyle(
                        fontWeight: state == RiskState.problem
                            ? FontWeight.w600
                            : null,
                        color: state == RiskState.ok
                            ? scheme.onSurfaceVariant
                            : null,
                      ),
                      children: [
                        if (note != null && note.isNotEmpty)
                          TextSpan(
                            text: tr('　$note', '  $note'),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                              fontWeight: FontWeight.normal,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                IconButton(
                  tooltip: SDetail.riskNote,
                  visualDensity: const VisualDensity(
                    horizontal: -4,
                    vertical: -4,
                  ),
                  icon: const Icon(Icons.sticky_note_2_outlined, size: 16),
                  onPressed: () async {
                    final text = await promptText(
                      context,
                      title: item.label,
                      label: SDetail.riskNote,
                      initial: note ?? '',
                      maxLines: 3,
                      allowEmpty: true,
                    );
                    if (text == null || !context.mounted) return;
                    runAction(
                      context,
                      () => wb.setRisk(
                        id,
                        item.key,
                        state,
                        note: text.isEmpty ? null : text,
                      ),
                    );
                  },
                ),
                SegmentedButton<RiskState>(
                  showSelectedIcon: false,
                  style: ButtonStyle(
                    backgroundColor: WidgetStateProperty.resolveWith(
                      (s) => s.contains(WidgetState.selected)
                          ? _riskColors(state, scheme).$1
                          : null,
                    ),
                    foregroundColor: WidgetStateProperty.resolveWith(
                      (s) => s.contains(WidgetState.selected)
                          ? _riskColors(state, scheme).$2
                          : null,
                    ),
                    visualDensity: const VisualDensity(
                      horizontal: -4,
                      vertical: -4,
                    ),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    textStyle: const WidgetStatePropertyAll(
                      TextStyle(fontSize: 12),
                    ),
                    padding: const WidgetStatePropertyAll(
                      EdgeInsets.symmetric(horizontal: 8),
                    ),
                  ),
                  segments: [
                    for (final s in RiskState.values)
                      ButtonSegment(value: s, label: Text(s.label)),
                  ],
                  selected: {state},
                  onSelectionChanged: (s) => runAction(
                    context,
                    () => wb.setRisk(id, item.key, s.first, keepNote: true),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// 风险项当前状态在按钮上的底色和文字色。
(Color, Color) _riskColors(RiskState state, ColorScheme scheme) =>
    switch (state) {
      RiskState.problem => (scheme.error, scheme.onError),
      RiskState.ok => okColors(scheme),
      RiskState.unknown => (
        scheme.tertiaryContainer,
        scheme.onTertiaryContainer,
      ),
    };

/// 页面顶部的摘要：两个汇总数字、通勤、硬性条件结论和未知项数量。
/// 向数据源检查是否还在出租，并把结果记到房源上。
Future<void> _checkAvailability(
  BuildContext context,
  WidgetRef ref,
  String listingId,
  InstalledSource source,
  SourceRef target,
) async {
  final hub = ref.read(servicesProvider).sources;
  showMessage(context, SSrc.checking);
  final String state;
  try {
    state = await hub.checkAvailability(source.meta.id, target);
  } on SourceException catch (e) {
    if (context.mounted) showMessage(context, SSrc.failure(e.code, e.message));
    return;
  }
  if (!context.mounted) return;
  final availability = decodeCoded(Availability.values, state);
  if (availability == null || availability == Availability.unknown) {
    showMessage(context, SSrc.checkUnknown);
    return;
  }
  runAction(
    context,
    () => ref
        .read(workbenchProvider)
        .setAvailability(
          listingId,
          availability,
          actor: Actor.dataSource(source.meta.id),
        ),
  );
  showMessage(context, SSrc.checked(availability.label));
}

class _Summary extends StatelessWidget {
  const _Summary({
    required this.eval,
    required this.onAvailability,
    this.checkLabel,
    this.onCheck,
  });

  final ListingEval eval;
  final void Function(Availability availability) onAvailability;

  /// 向数据源检查是否还在出租的按钮文字；不能检查时为空。
  final String? checkLabel;
  final VoidCallback? onCheck;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: scheme.onSurfaceVariant,
    );

    Widget stat(String title, List<Widget> body) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(title, style: muted),
        const SizedBox(height: 4),
        ...body,
      ],
    );

    Widget cost(String title, CostSummary s) => stat(title, [
      if (!s.hasBasis) ...[
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [UnknownText(text: SDetail.costNoBasis)],
        ),
        Text(s.unknownReason ?? '', style: muted),
      ] else ...[
        Text(formatMoney(s.total), style: theme.textTheme.titleLarge),
        if (!s.isComplete)
          HoverLines(
            lines: s.excluded,
            child: Text(
              SLib.excludedCount(s.excluded.length),
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.tertiary,
              ),
            ),
          ),
      ],
    ]);

    final commutes = <Widget>[
      for (final c in eval.checks)
        for (var i = 0; i < c.resident.destinations.length; i++)
          () {
            final d = c.resident.destinations[i];
            final m = eval.bundle.commuteOf(c.resident.id, i)?.minutes;
            final over = m != null && d.maxMinutes != null && m > d.maxMinutes!;
            return Padding(
              padding: const EdgeInsets.only(bottom: 2),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    tr(
                      '${c.resident.name} → ${d.name}　',
                      '${c.resident.name} → ${d.name}  ',
                    ),
                  ),
                  if (m == null)
                    const UnknownText()
                  else
                    Text(
                      SDetail.minutes(m),
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: over ? scheme.error : null,
                      ),
                    ),
                ],
              ),
            );
          }(),
    ];
    final (hardText, hardColor, hardOn) = hardVerdictStyle(eval, scheme);
    final listing = eval.listing;
    final otherUnknown =
        eval.unknowns.length - eval.keyUnknownCount - eval.riskUnknownCount;

    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      color: scheme.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Wrap(
          spacing: 40,
          runSpacing: 16,
          children: [
            cost(SDetail.monthlyTotal, eval.cost.monthlyTotal),
            cost(SDetail.moveInCost, eval.cost.moveInCost),
            stat(SDetail.commute, [
              if (commutes.isEmpty)
                Text(SDetail.summaryNoCommute, style: muted)
              else
                ...commutes,
            ]),
            stat(SDetail.hardCriteria, [
              HoverLines(
                lines: hardDetailLines(eval),
                child: Tag(hardText, color: hardColor, onColor: hardOn),
              ),
            ]),
            stat(SDetail.availability, [
              DropdownButtonHideUnderline(
                child: DropdownButton<Availability>(
                  isDense: true,
                  value: listing.availability,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: listing.availability == Availability.gone
                        ? scheme.error
                        : null,
                    fontWeight: listing.availability == Availability.gone
                        ? FontWeight.w600
                        : null,
                  ),
                  items: [
                    for (final a in Availability.values)
                      DropdownMenuItem(
                        value: a,
                        child: Text(
                          a.label,
                          style: TextStyle(color: scheme.onSurface),
                        ),
                      ),
                  ],
                  selectedItemBuilder: (_) => [
                    for (final a in Availability.values) Text(a.label),
                  ],
                  onChanged: (a) {
                    if (a != null && a != listing.availability) {
                      onAvailability(a);
                    }
                  },
                ),
              ),
              if (listing.availabilityCheckedAt != null)
                Text(
                  SDetail.availabilityCheckedOn(
                    formatLocalDate(listing.availabilityCheckedAt!),
                  ),
                  style: muted,
                ),
              if (checkLabel != null)
                TapArea(
                  onTap: onCheck ?? () {},
                  child: Text(
                    checkLabel!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.primary,
                    ),
                  ),
                ),
            ]),
            stat(SDetail.summaryUnknown, [
              Text(
                SDetail.summaryUnknownCounts(
                  eval.keyUnknownCount,
                  eval.riskUnknownCount,
                ),
              ),
              if (otherUnknown > 0)
                Text(SDetail.summaryOtherUnknown(otherUnknown), style: muted),
            ]),
          ],
        ),
      ),
    );
  }
}
