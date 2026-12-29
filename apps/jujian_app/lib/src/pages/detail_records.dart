import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:jujian_ai/jujian_ai.dart';
import 'package:jujian_core/jujian_core.dart';
import 'package:jujian_store/jujian_store.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services.dart';
import '../strings/common.dart';
import '../strings/detail.dart';
import '../widgets/common.dart';
import '../widgets/field_input.dart';
import '../widgets/region_input.dart';
import 'history_text.dart';

String _same(String s) => s;
String? _text(String s) => s;

Widget _textField(
  Map<String, Object?> values,
  String key,
  String label, {
  int maxLines = 1,
  String? hint,
}) => ValueTextField<String>(
  label: label,
  hint: hint,
  value: values[key] as String?,
  format: _same,
  parse: _text,
  maxLines: maxLines,
  onChanged: (v) => values[key] = v,
);

List<Widget> _spaced(List<Widget> children) => [
  for (var i = 0; i < children.length; i++) ...[
    if (i > 0) const SizedBox(height: 12),
    children[i],
  ],
];

/// 一个填写若干项的对话框；[onSave] 返回真时关闭。
Future<void> _formDialog(
  BuildContext context, {
  required String title,
  required List<Widget> Function(void Function(void Function()) setState) body,
  required bool Function(BuildContext context) onSave,
}) => showDialog<void>(
  context: context,
  builder: (context) => StatefulBuilder(
    builder: (context, setState) => AlertDialog(
      title: Text(title),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: _spaced(body(setState)),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(S.cancel),
        ),
        FilledButton(
          onPressed: () {
            if (onSave(context)) Navigator.pop(context);
          },
          child: Text(S.save),
        ),
      ],
    ),
  ),
);

// ---------------------------------------------------------------- 要问的问题

/// “要问的问题”对话框。[organize] 不为空时可以让内置 AI 按这套房源的情况
/// 把问题分组整理，并补上到现场要亲眼确认的地方。
Future<void> showQuestionsDialog(
  BuildContext context,
  List<String> questions, {
  Future<ViewingPrep> Function()? organize,
}) => showDialog<void>(
  context: context,
  builder: (context) =>
      _QuestionsDialog(questions: questions, organize: organize),
);

class _QuestionsDialog extends StatefulWidget {
  const _QuestionsDialog({required this.questions, this.organize});

  final List<String> questions;
  final Future<ViewingPrep> Function()? organize;

  @override
  State<_QuestionsDialog> createState() => _QuestionsDialogState();
}

class _QuestionsDialogState extends State<_QuestionsDialog> {
  String? _organized;
  String? _error;
  bool _busy = false;

  Future<void> _organize() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final prep = await widget.organize!();
      if (mounted) setState(() => _organized = prep.toText());
    } on AiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final questions = widget.questions;
    final text =
        _organized ??
        [for (var i = 0; i < questions.length; i++) '${i + 1}. ${questions[i]}']
            .join('\n');
    return AlertDialog(
      title: Text(SDetail.questions),
      content: SizedBox(
        width: 520,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_organized != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  SDetail.questionsByAi,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  SDetail.questionsAiFailed(_error!),
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            Flexible(
              child: text.isEmpty
                  ? Text(SDetail.noQuestions)
                  : SingleChildScrollView(child: SelectableText(text)),
            ),
          ],
        ),
      ),
      actions: [
        if (widget.organize != null && questions.isNotEmpty)
          TextButton.icon(
            icon: _busy
                ? const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.auto_awesome, size: 16),
            label: Text(
              _busy ? SDetail.questionsOrganizing : SDetail.questionsOrganize,
            ),
            onPressed: _busy ? null : _organize,
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(S.close),
        ),
        if (text.isNotEmpty)
          FilledButton.icon(
            icon: const Icon(Icons.copy, size: 16),
            label: Text(SDetail.copyAll),
            onPressed: () => copyText(context, text),
          ),
      ],
    );
  }
}

// ---------------------------------------------------------------- 字段出处

Future<void> showClaimsDialog(
  BuildContext context, {
  required String listingId,
  required FieldSpec spec,
}) => showDialog<void>(
  context: context,
  builder: (context) => Consumer(
    builder: (context, ref, _) {
      ref.watch(revisionProvider);
      final wb = ref.read(workbenchProvider);
      final bundle = wb.bundle(listingId);
      final own = bundle == null
          ? const <FieldClaim>[]
          : claimsByField(bundle.claims)[spec.key] ?? const <FieldClaim>[];
      final current = currentClaim(own);
      final names = {for (final c in bundle?.contacts ?? <Contact>[]) c.id: c};
      final sources = {
        for (final s in bundle?.sources ?? <SourceRecord>[]) s.id: s,
      };
      final theme = Theme.of(context);
      return AlertDialog(
        title: Text(SDetail.claimsTitle(spec.label)),
        content: SizedBox(
          width: 560,
          child: own.isEmpty
              ? Text(SDetail.noClaims)
              : SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final c in own)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Row(
                            children: [
                              Flexible(child: Text(spec.format(c.value))),
                              if (c.id == current?.id)
                                Padding(
                                  padding: const EdgeInsets.only(left: 8),
                                  child: Tag(
                                    SDetail.claimCurrent,
                                    color: theme.colorScheme.primaryContainer,
                                    onColor:
                                        theme.colorScheme.onPrimaryContainer,
                                  ),
                                ),
                            ],
                          ),
                          subtitle: Text(
                            [
                              c.origin.label,
                              if (sources[c.sourceRecordId] case final s?)
                                s.platform ?? s.origin.label,
                              if (c.origin == ClaimOrigin.user)
                                c.statedBy == null
                                    ? SDetail.claimBySelf
                                    : SDetail.claimBy(
                                        names[c.statedBy]?.name ?? S.unknown,
                                      ),
                              formatLocalTime(
                                sources[c.sourceRecordId]?.capturedAt ??
                                    c.statedAt,
                              ),
                            ].join(' · '),
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(SDetail.claimVerifiedSwitch),
                              Switch(
                                value: c.verified,
                                onChanged: (v) => runAction(
                                  context,
                                  () => wb.setClaimVerified(c.id, v),
                                ),
                              ),
                              IconButton(
                                tooltip: S.delete,
                                icon: const Icon(
                                  Icons.delete_outline,
                                  size: 18,
                                ),
                                onPressed: () => runAction(
                                  context,
                                  () => wb.deleteClaim(c.id),
                                ),
                              ),
                            ],
                          ),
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
      );
    },
  ),
);

// ---------------------------------------------------------------- 小区

const _newCommunity = '+';

Future<void> showCommunityDialog(
  BuildContext context,
  WidgetRef ref, {
  required ListingBundle bundle,
}) {
  final wb = ref.read(workbenchProvider);
  final all = wb.communities()..sort((a, b) => a.name.compareTo(b.name));
  String? picked = bundle.listing.communityId;
  final city = findCity(ref.read(projectContextProvider)?.project.cityName);
  var values = <String, Object?>{};
  var epoch = 0;

  Map<String, Object?> load(String? id) {
    if (id == null || id == _newCommunity) return {};
    final json = all.firstWhere((c) => c.id == id).toJson();
    return {
      for (final k in const [
        'name',
        'district_name',
        'business_area',
        'address',
        'build_year',
        'property_company',
        'heating',
        'user_rating',
        'notes',
      ])
        k: json[k],
    };
  }

  values = load(picked);
  return _formDialog(
    context,
    title: SDetail.communityEdit,
    body: (setState) => [
      InputDecorator(
        decoration: InputDecoration(labelText: SDetail.communityPick),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<String?>(
            value: picked,
            isDense: true,
            isExpanded: true,
            items: [
              DropdownMenuItem(child: Text(SDetail.communityNone)),
              for (final c in all)
                DropdownMenuItem(
                  value: c.id,
                  child: Text(
                    c.districtName == null
                        ? c.name
                        : '${c.name} · ${c.districtName}',
                  ),
                ),
              DropdownMenuItem(
                value: _newCommunity,
                child: Text(SDetail.communityNew),
              ),
            ],
            onChanged: (v) => setState(() {
              picked = v;
              values = load(v);
              epoch++;
            }),
          ),
        ),
      ),
      if (picked != null)
        Column(
          key: ValueKey(epoch),
          mainAxisSize: MainAxisSize.min,
          children: _spaced([
            _textField(values, 'name', SDetail.communityName),
            DistrictInput(
              label: SDetail.district,
              value: values['district_name'] as String?,
              city: city,
              onChanged: (v) => values['district_name'] = v,
            ),
            _textField(values, 'business_area', SDetail.businessArea),
            _textField(values, 'address', SDetail.address),
            ValueTextField<int>(
              label: SDetail.buildYear,
              value: values['build_year'] as int?,
              format: (v) => '$v',
              parse: (s) {
                final n = int.tryParse(s);
                return n == null || n < 1900 || n > 2100 ? null : n;
              },
              onChanged: (v) => values['build_year'] = v,
              suffix: SDetail.year,
            ),
            _textField(values, 'property_company', SDetail.propertyCompany),
            CodedDropdown(
              label: SDetail.heating,
              values: Heating.values,
              value: values['heating'] as String?,
              onChanged: (v) => setState(() => values['heating'] = v),
            ),
            ValueTextField<int>(
              label: SDetail.userRating,
              value: values['user_rating'] as int?,
              format: (v) => '$v',
              parse: (s) {
                final n = int.tryParse(s);
                return n == null || n < 1 || n > 5 ? null : n;
              },
              onChanged: (v) => values['user_rating'] = v,
            ),
            _textField(values, 'notes', SDetail.communityNotes, maxLines: 2),
          ]),
        ),
    ],
    onSave: (context) {
      final listingId = bundle.listing.id;
      if (picked != null && ((values['name'] as String?) ?? '').isEmpty) {
        showMessage(context, S.required);
        return false;
      }
      return runAction(context, () {
        var id = picked;
        if (id == _newCommunity) {
          id = wb
              .createCommunity({
                for (final e in values.entries)
                  if (e.value != null) e.key: e.value,
              })
              .$1
              .id;
        } else if (id != null) {
          final before = load(id);
          final patch = {
            for (final e in values.entries)
              if (e.value != before[e.key]) e.key: e.value,
          };
          if (patch.isNotEmpty) wb.updateCommunity(id, patch);
        }
        if (id != bundle.listing.communityId) wb.setCommunity(listingId, id);
      });
    },
  );
}

// ---------------------------------------------------------------- 来源记录

Future<void> _open(BuildContext context, Uri uri) async {
  final ok = await launchUrl(uri);
  if (!ok && context.mounted) showMessage(context, S.failed(uri));
}

class SourcesSection extends ConsumerWidget {
  const SourcesSection({super.key, required this.bundle});

  final ListingBundle bundle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final wb = ref.read(workbenchProvider);
    final theme = Theme.of(context);
    return SectionCard(
      title: SDetail.sources,
      actions: [
        TextButton.icon(
          icon: const Icon(Icons.add, size: 16),
          label: Text(SDetail.addSource),
          onPressed: () {
            final values = <String, Object?>{};
            _formDialog(
              context,
              title: SDetail.addSource,
              body: (_) => [
                _textField(values, 'platform', SDetail.platform),
                _textField(values, 'url', SDetail.url),
                _textField(values, 'raw_text', SDetail.rawText, maxLines: 8),
              ],
              onSave: (context) {
                final fields = {
                  for (final e in values.entries)
                    if (e.value != null) e.key: e.value,
                };
                if (fields.isEmpty) {
                  showMessage(context, SDetail.sourceEmpty);
                  return false;
                }
                return runAction(
                  context,
                  () => wb.addSource(bundle.listing.id, fields),
                );
              },
            );
          },
        ),
      ],
      child: bundle.sources.isEmpty
          ? Text(SDetail.noSources)
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final s in bundle.sources)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          [
                            s.platform ?? s.origin.label,
                            formatLocalTime(s.capturedAt),
                          ].join(' · '),
                          style: theme.textTheme.titleSmall,
                        ),
                        if (s.url != null)
                          TapArea(
                            onTap: () {
                              final uri = Uri.tryParse(s.url!);
                              if (uri != null &&
                                  (uri.isScheme('http') ||
                                      uri.isScheme('https'))) {
                                _open(context, uri);
                              }
                            },
                            child: Text(
                              s.url!,
                              style: TextStyle(
                                color: theme.colorScheme.primary,
                                decoration: TextDecoration.underline,
                              ),
                            ),
                          ),
                        if (s.rawText != null)
                          Theme(
                            data: theme.copyWith(
                              dividerColor: Colors.transparent,
                            ),
                            child: ExpansionTile(
                              tilePadding: EdgeInsets.zero,
                              dense: true,
                              title: Text(SDetail.showRaw),
                              expandedAlignment: Alignment.centerLeft,
                              children: [SelectableText(s.rawText!)],
                            ),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }
}

// ---------------------------------------------------------------- 看房记录

class ViewingsSection extends ConsumerWidget {
  const ViewingsSection({super.key, required this.bundle});

  final ListingBundle bundle;

  void _edit(BuildContext context, WidgetRef ref, Viewing? viewing) {
    final wb = ref.read(workbenchProvider);
    var mode = (viewing?.mode ?? ViewingMode.onsite).code;
    String? contactId = viewing?.contactId;
    String? scheduled = viewing?.scheduledAt == null
        ? null
        : formatLocalTime(viewing!.scheduledAt);
    String? visited = viewing?.visitedAt == null
        ? null
        : formatLocalTime(viewing!.visitedAt);
    final values = <String, Object?>{'notes': viewing?.notes};
    _formDialog(
      context,
      title: viewing == null ? SDetail.addViewing : SDetail.editViewing,
      body: (setState) => [
        CodedDropdown(
          label: SDetail.viewingMode,
          values: ViewingMode.values,
          value: mode,
          allowUnknown: false,
          onChanged: (v) => setState(() => mode = v!),
        ),
        ValueTextField<String>(
          label: SDetail.scheduledAt,
          hint: SDetail.timeHint,
          value: scheduled,
          format: _same,
          parse: (s) => parseLocalTime(s) == null ? null : s,
          errorText: SDetail.invalidTime,
          onChanged: (v) => scheduled = v,
        ),
        ValueTextField<String>(
          label: SDetail.visitedAt,
          hint: SDetail.timeHint,
          value: visited,
          format: _same,
          parse: (s) => parseLocalTime(s) == null ? null : s,
          errorText: SDetail.invalidTime,
          onChanged: (v) => visited = v,
        ),
        InputDecorator(
          decoration: InputDecoration(labelText: SDetail.viewingContact),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String?>(
              value: contactId,
              isDense: true,
              isExpanded: true,
              items: [
                DropdownMenuItem(child: Text(SDetail.noContact)),
                for (final c in bundle.contacts)
                  DropdownMenuItem(value: c.id, child: Text(c.name)),
              ],
              onChanged: (v) => setState(() => contactId = v),
            ),
          ),
        ),
        _textField(values, 'notes', SDetail.viewingNotes, maxLines: 5),
      ],
      onSave: (context) {
        String? time(String? text) =>
            text == null ? null : timeToJson(parseLocalTime(text));
        final fields = <String, Object?>{
          'mode': mode,
          'scheduled_at': time(scheduled),
          'visited_at': time(visited),
          'contact_id': contactId,
          'notes': values['notes'],
        };
        return runAction(context, () {
          if (viewing == null) {
            wb.addViewing(bundle.listing.id, fields);
          } else {
            wb.updateViewing(viewing.id, fields);
          }
        });
      },
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final services = ref.read(servicesProvider);
    final wb = services.workbench;
    final theme = Theme.of(context);
    final contacts = {for (final c in bundle.contacts) c.id: c.name};
    return SectionCard(
      title: SDetail.viewings,
      actions: [
        TextButton.icon(
          icon: const Icon(Icons.add, size: 16),
          label: Text(SDetail.addViewing),
          onPressed: () => _edit(context, ref, null),
        ),
      ],
      child: bundle.viewings.isEmpty
          ? Text(SDetail.noViewings)
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final v in bundle.viewings)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                [
                                  v.mode.label,
                                  if (v.visitedAt != null)
                                    SDetail.visited(
                                      formatLocalTime(v.visitedAt),
                                    )
                                  else if (v.scheduledAt != null)
                                    SDetail.scheduled(
                                      formatLocalTime(v.scheduledAt),
                                    )
                                  else
                                    SDetail.notScheduled,
                                  ?contacts[v.contactId],
                                ].join(' · '),
                                style: theme.textTheme.titleSmall,
                              ),
                            ),
                            IconButton(
                              tooltip: SDetail.addPhoto,
                              icon: const Icon(
                                Icons.add_photo_alternate_outlined,
                                size: 18,
                              ),
                              onPressed: () async {
                                final files = await openFiles();
                                if (files.isEmpty || !context.mounted) return;
                                try {
                                  for (final f in files) {
                                    services.data.addAttachment(
                                      wb,
                                      File(f.path),
                                      ownerEntity: EntityType.viewing,
                                      ownerId: v.id,
                                    );
                                  }
                                } on FileSystemException catch (e) {
                                  showMessage(context, S.failed(e.message));
                                } on StoreException catch (e) {
                                  showMessage(context, S.failed(e.message));
                                }
                              },
                            ),
                            IconButton(
                              tooltip: S.edit,
                              icon: const Icon(Icons.edit_outlined, size: 18),
                              onPressed: () => _edit(context, ref, v),
                            ),
                            IconButton(
                              tooltip: S.delete,
                              icon: const Icon(Icons.delete_outline, size: 18),
                              onPressed: () async {
                                if (await confirmDialog(
                                      context,
                                      title: S.delete,
                                      message: S.deleteConfirm(
                                        SDetail.viewingWord,
                                      ),
                                      confirmLabel: S.delete,
                                    ) &&
                                    context.mounted) {
                                  runAction(
                                    context,
                                    () => wb.deleteViewing(v.id),
                                  );
                                }
                              },
                            ),
                          ],
                        ),
                        if (v.notes != null) SelectableText(v.notes!),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final a in bundle.attachments)
                              if (a.ownerEntity == EntityType.viewing.code &&
                                  a.ownerId == v.id)
                                _AttachmentTile(attachment: a),
                          ],
                        ),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }
}

class _AttachmentTile extends ConsumerWidget {
  const _AttachmentTile({required this.attachment});

  final Attachment attachment;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final services = ref.read(servicesProvider);
    final file = services.data.fileOf(attachment);
    final theme = Theme.of(context);
    final isImage = attachment.isImage;
    return InputChip(
      avatar: isImage && file != null && file.existsSync()
          ? ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: Image.file(
                file,
                width: 24,
                height: 24,
                fit: BoxFit.cover,
                cacheWidth: 96,
                errorBuilder: (_, _, _) =>
                    const Icon(Icons.image_outlined, size: 18),
              ),
            )
          : const Icon(Icons.attach_file, size: 18),
      label: Text(
        attachment.originalName ?? attachment.path ?? '',
        style: theme.textTheme.bodySmall,
      ),
      onPressed: file == null
          ? null
          : () => _open(context, Uri.file(file.path)),
      onDeleted: () async {
        if (await confirmDialog(
              context,
              title: S.delete,
              message: S.deleteConfirm(SDetail.attachmentWord),
              confirmLabel: S.delete,
            ) &&
            context.mounted) {
          runAction(
            context,
            () => services.workbench.deleteAttachment(attachment.id),
          );
        }
      },
    );
  }
}

// ---------------------------------------------------------------- 联系人

class ContactsSection extends ConsumerWidget {
  const ContactsSection({super.key, required this.bundle});

  final ListingBundle bundle;

  void _edit(BuildContext context, WidgetRef ref, Contact? contact) {
    final wb = ref.read(workbenchProvider);
    final json = contact?.toJson() ?? const <String, Object?>{};
    final values = <String, Object?>{
      for (final k in const [
        'name',
        'role',
        'phone',
        'wechat',
        'company',
        'platform_account',
        'notes',
      ])
        k: json[k],
    };
    _formDialog(
      context,
      title: contact == null ? SDetail.addContact : SDetail.editContact,
      body: (setState) => [
        _textField(values, 'name', SDetail.contactName),
        CodedDropdown(
          label: SDetail.contactRole,
          values: ContactRole.values,
          value: values['role'] as String?,
          onChanged: (v) => setState(() => values['role'] = v),
        ),
        _textField(values, 'phone', SDetail.phone),
        _textField(values, 'wechat', SDetail.wechat),
        _textField(values, 'company', SDetail.company),
        _textField(values, 'platform_account', SDetail.platformAccount),
        _textField(values, 'notes', SDetail.contactNotes, maxLines: 2),
      ],
      onSave: (context) {
        if (((values['name'] as String?) ?? '').isEmpty) {
          showMessage(context, S.required);
          return false;
        }
        return runAction(
          context,
          () => wb.upsertContact(
            bundle.listing.id,
            values,
            contactId: contact?.id,
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final wb = ref.read(workbenchProvider);
    return SectionCard(
      title: SDetail.contacts,
      actions: [
        TextButton.icon(
          icon: const Icon(Icons.person_add_alt, size: 16),
          label: Text(SDetail.addContact),
          onPressed: () => _edit(context, ref, null),
        ),
      ],
      child: bundle.contacts.isEmpty
          ? Text(SDetail.noContacts)
          : Column(
              children: [
                for (final c in bundle.contacts)
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.person_outline),
                    title: Text(
                      c.role == null
                          ? c.name
                          : tr(
                              '${c.name}（${c.role!.label}）',
                              '${c.name} (${c.role!.label})',
                            ),
                    ),
                    subtitle: Text(
                      [
                        if (c.phone != null) '${SDetail.phone} ${c.phone}',
                        if (c.wechat != null) '${SDetail.wechat} ${c.wechat}',
                        ?c.company,
                        ?c.platformAccount,
                        ?c.notes,
                      ].join(' · '),
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: S.edit,
                          icon: const Icon(Icons.edit_outlined, size: 18),
                          onPressed: () => _edit(context, ref, c),
                        ),
                        IconButton(
                          tooltip: SDetail.unlink,
                          icon: const Icon(Icons.link_off, size: 18),
                          onPressed: () => runAction(
                            context,
                            () => wb.unlinkContact(bundle.listing.id, c.id),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }
}

// ---------------------------------------------------------------- 修改历史

String actorLabel(String actor) {
  if (actor == Actor.user) return SDetail.actorUser;
  if (actor == Actor.builtinAi) return SDetail.actorBuiltinAi;
  if (actor == Actor.map) return SDetail.actorMap;
  if (actor.startsWith('ai:')) return SDetail.actorAi(actor.substring(3));
  if (actor.startsWith('data_source:')) {
    return SDetail.actorDataSource(actor.substring(12));
  }
  return actor;
}

/// 房源详情里的修改历史区块。
class HistorySection extends StatelessWidget {
  const HistorySection({super.key, required this.listingId});

  final String listingId;

  @override
  Widget build(BuildContext context) => SectionCard(
    title: SDetail.history,
    child: HistoryList(listingId: listingId),
  );
}

/// 整个项目的修改历史，从内容区右侧展开的面板。
class HistoryPanel extends StatelessWidget {
  const HistoryPanel({
    super.key,
    required this.projectId,
    required this.elevated,
    required this.onClose,
  });

  final String projectId;

  /// 盖在内容上时加阴影。
  final bool elevated;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surfaceContainerLow,
      elevation: elevated ? 12 : 0,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(
            left: BorderSide(color: theme.colorScheme.outlineVariant),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      SDetail.history,
                      style: theme.textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    tooltip: S.close,
                    icon: const Icon(Icons.close),
                    onPressed: onClose,
                  ),
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: HistoryList(projectId: projectId),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 修改历史列表。[listingId] 和 [projectId] 限定范围。
class HistoryList extends ConsumerStatefulWidget {
  const HistoryList({super.key, this.listingId, this.projectId});

  final String? listingId;
  final String? projectId;

  @override
  ConsumerState<HistoryList> createState() => _HistoryListState();
}

class _HistoryListState extends ConsumerState<HistoryList> {
  int _limit = 10;

  @override
  Widget build(BuildContext context) {
    ref.watch(revisionProvider);
    final store = ref.read(servicesProvider).store;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final batches = store.batches(
      listingId: widget.listingId,
      projectId: widget.projectId,
      limit: _limit + 1,
    );
    final shown = batches.take(_limit).toList();
    return shown.isEmpty
        ? Text(SDetail.noHistory)
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final b in shown)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 8,
                              runSpacing: 2,
                              children: [
                                Text(
                                  '${formatLocalTime(b.at)} · '
                                  '${actorLabel(b.actor)}',
                                  style: theme.textTheme.titleSmall,
                                ),
                                if (Actor.isAi(b.actor))
                                  Tag(
                                    SDetail.markAi,
                                    color: scheme.tertiaryContainer,
                                    onColor: scheme.onTertiaryContainer,
                                  ),
                                if (b.isUndo) Tag(SDetail.isUndo),
                                if (b.undoneBy != null) Tag(SDetail.undone),
                              ],
                            ),
                            if (widget.listingId == null &&
                                b.listingIds.isNotEmpty)
                              Text(
                                SDetail.historyListings([
                                  for (final id in b.listingIds)
                                    store
                                            .get<Listing>(
                                              EntityType.listing,
                                              id,
                                              includeDeleted: true,
                                            )
                                            ?.title ??
                                        SDetail.deletedListing,
                                ]),
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ..._lines(b, theme),
                          ],
                        ),
                      ),
                      if (b.canUndo && !b.isUndo)
                        TextButton.icon(
                          icon: const Icon(Icons.undo, size: 16),
                          label: Text(S.undo),
                          onPressed: () => runAction(context, () {
                            final r = store.undo(b.batchId, actor: Actor.user);
                            showMessage(
                              context,
                              r.skipped == 0
                                  ? SDetail.undoDone
                                  : SDetail.undoSkipped(r.skipped),
                            );
                          }),
                        ),
                    ],
                  ),
                ),
              if (batches.length > _limit)
                TextButton(
                  onPressed: () => setState(() => _limit += 20),
                  child: Text(SDetail.showMore),
                ),
            ],
          );
  }

  List<Widget> _lines(ChangeBatch b, ThemeData theme) {
    final lines = describeBatch(
      b,
      storeLookup(ref.read(servicesProvider).store),
    );
    const max = 6;
    return [
      for (final l in lines.take(max))
        Text(l, style: theme.textTheme.bodySmall),
      if (lines.length > max)
        Text(
          SDetail.moreChanges(lines.length - max),
          style: theme.textTheme.bodySmall,
        ),
    ];
  }
}
