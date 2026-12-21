import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:jujian_core/jujian_core.dart';
import 'package:jujian_store/jujian_store.dart';
import 'package:material_ui/material_ui.dart';

import '../services.dart';
import '../strings/common.dart';
import '../strings/detail.dart';
import '../strings/listings.dart';
import '../widgets/common.dart';
import 'detail_records.dart';
import 'ingest.dart';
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
          child: const Text(SDetail.backToLibrary),
        ),
      );
    }
    final bundle = eval.bundle;
    final l = bundle.listing;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final hints = ref.watch(duplicateHintsProvider)[listingId] ?? const [];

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
      label: const Text(S.edit),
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
          ? (
              SDetail.markVerified,
              scheme.primaryContainer,
              scheme.onPrimaryContainer,
            )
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

    return PageBody(
      title: l.title,
      leading: IconButton(
        tooltip: S.back,
        icon: const Icon(Icons.arrow_back),
        onPressed: () => context.go('/library'),
      ),
      actions: [
        FilledButton.tonalIcon(
          icon: const Icon(Icons.help_outline, size: 18),
          label: const Text(SDetail.questions),
          onPressed: () => showQuestionsDialog(context, eval.questions),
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
          itemBuilder: (_) => const [
            PopupMenuItem(value: 'delete', child: Text(SDetail.deleteListing)),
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
                child: const Text(SDetail.review),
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
        SectionCard(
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
                  child: const Text(SDetail.communityEdit),
                ),
              ),
              ...fieldRows(const [FieldGroup.location]),
              InfoRow(SLib.colAvailability, l.availability.label),
            ],
          ),
        ),
        SectionCard(
          title: SDetail.house,
          actions: [
            editButton(const [FieldGroup.house, FieldGroup.shared]),
          ],
          child: Column(
            children: fieldRows(const [FieldGroup.house, FieldGroup.shared]),
          ),
        ),
        SectionCard(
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
        ),
        SectionCard(
          title: SDetail.hardCriteria,
          child: _HardCriteria(eval: eval),
        ),
        SectionCard(
          title: SDetail.commute,
          child: _Commutes(bundle: bundle, ctx: ctx),
        ),
        SectionCard(
          title: SDetail.risks,
          subtitle: SDetail.riskSummary(
            eval.riskProblemCount,
            eval.riskUnknownCount,
          ),
          child: _Risks(eval: eval),
        ),
        SourcesSection(bundle: bundle),
        ViewingsSection(bundle: bundle),
        ContactsSection(bundle: bundle),
        SectionCard(
          title: SDetail.reviewNotes,
          actions: [
            TextButton.icon(
              icon: const Icon(Icons.add_comment_outlined, size: 16),
              label: const Text(SDetail.appendNote),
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
        ),
        HistorySection(listingId: listingId),
      ],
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
            const UnknownText(text: SDetail.costNoBasis),
            Text(SDetail.costNoBasisHint, style: theme.textTheme.bodySmall),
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
                          : '${line.label}（${line.detail}）',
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
                '${SDetail.excluded}：${summary.excluded.join('、')}',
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
    if (eval.checks.isEmpty) return const Text(SDetail.noResidents);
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
                    width: 84,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: switch (r.verdict) {
                        Verdict.satisfied => Tag(
                          r.verdict.label,
                          color: scheme.primaryContainer,
                          onColor: scheme.onPrimaryContainer,
                        ),
                        Verdict.violated => Tag(
                          r.verdict.label,
                          color: scheme.errorContainer,
                          onColor: scheme.onErrorContainer,
                        ),
                        Verdict.unknown => Tag(
                          r.verdict.label,
                          color: scheme.tertiaryContainer,
                          onColor: scheme.onTertiaryContainer,
                        ),
                      },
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
                    if (d.maxMinutes != null && minutes > d.maxMinutes!)
                      SLib.hardViolated,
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
              child: const Text(SDetail.fill),
            ),
          ),
        );
      }
    }
    if (rows.isEmpty) return const Text(SDetail.noDestinations);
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
    final id = eval.listing.id;
    return Column(
      children: [
        for (final (item, state, note) in eval.risks)
          Container(
            margin: const EdgeInsets.only(bottom: 6),
            padding: const EdgeInsets.fromLTRB(10, 6, 4, 6),
            decoration: BoxDecoration(
              color: switch (state) {
                RiskState.unknown => scheme.tertiaryContainer.withValues(
                  alpha: 0.5,
                ),
                RiskState.problem => scheme.errorContainer.withValues(
                  alpha: 0.5,
                ),
                RiskState.ok => null,
              },
              borderRadius: BorderRadius.circular(6),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(item.label),
                      if (note != null && note.isNotEmpty)
                        Text(note, style: theme.textTheme.bodySmall),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: SDetail.riskNote,
                  icon: const Icon(Icons.sticky_note_2_outlined, size: 18),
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
                  style: const ButtonStyle(
                    visualDensity: VisualDensity(horizontal: -3, vertical: -3),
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
