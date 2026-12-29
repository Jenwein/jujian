import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:jujian_ai/jujian_ai.dart';
import 'package:jujian_core/jujian_core.dart';
import 'package:jujian_source_runtime/jujian_source_runtime.dart';
import 'package:jujian_store/jujian_store.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../image_fetch.dart';
import '../services.dart';
import '../strings/common.dart';
import '../strings/listings.dart';
import '../strings/sources.dart';
import '../widgets/common.dart';
import 'detail_images.dart';
import 'listing_form.dart';

String _titleOf(WidgetRef ref, String listingId) =>
    ref.read(workbenchProvider).bundle(listingId)?.listing.title ?? listingId;

/// 问用户草稿里填的小区和已有的 [match] 是不是同一个。[dismissible] 为假时
/// 必须二选一。返回空表示用户取消。
Future<bool?> askSameCommunity(
  BuildContext context,
  ListingDraft draft,
  CommunityMatch match, {
  bool dismissible = true,
}) => showDialog<bool>(
  context: context,
  barrierDismissible: dismissible,
  builder: (context) => AlertDialog(
    title: Text(SLib.communityConfirmTitle),
    content: Text(
      SLib.communityConfirm(
        draft.community!['name'] as String,
        [
          match.community.name,
          if (match.community.districtName != null)
            match.community.districtName!,
        ].join(' · '),
        match.kind.label,
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context, false),
        child: Text(SLib.differentCommunity),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context, true),
        child: Text(SLib.sameCommunity),
      ),
    ],
  ),
);

/// 把一套草稿入库。小区的对应需要确认、或者可能已有同一套房源时先问用户。
/// 返回入库后的房源；用户取消时返回空。
Future<IngestResult?> ingestWithConfirm(
  BuildContext context,
  WidgetRef ref,
  ListingDraft draft,
  SourceOrigin origin, {
  String? dataSourceId,
  Map<String, Object?>? publisher,
  String actor = Actor.user,
}) async {
  final wb = ref.read(workbenchProvider);
  final projectId = ref.read(currentProjectIdProvider);
  if (projectId == null) return null;
  var plan = wb.plan(projectId, draft, publisher: publisher);

  var acceptCommunity = false;
  final match = plan.communityMatch;
  if (match != null && match.kind.needsConfirm) {
    final same = await askSameCommunity(context, draft, match);
    if (same == null || !context.mounted) return null;
    acceptCommunity = same;
    if (!same) {
      plan = wb.plan(
        projectId,
        draft,
        acceptCommunityMatch: false,
        publisher: publisher,
      );
    }
  }

  String? mergeInto;
  if (plan.duplicates.isNotEmpty) {
    // 空字符串表示“仍然新建”。
    final choice = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(SLib.duplicateTitle),
        content: SizedBox(
          width: 520,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(SLib.duplicateBody),
              const SizedBox(height: 12),
              for (final d in plan.duplicates)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          SLib.duplicateLine(
                            _titleOf(ref, d.listingId),
                            d.tier.label,
                            d.reasonText,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton.tonal(
                        onPressed: () => Navigator.pop(context, d.listingId),
                        child: Text(
                          SLib.mergeInto(_titleOf(ref, d.listingId)),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(S.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, ''),
            child: Text(SLib.createAnyway),
          ),
        ],
      ),
    );
    if (choice == null || !context.mounted) return null;
    if (choice.isNotEmpty) mergeInto = choice;
  }

  IngestResult? result;
  runAction(context, () {
    result = wb.ingest(
      projectId,
      draft,
      origin: origin,
      actor: actor,
      acceptCommunityMatch: acceptCommunity,
      mergeInto: mergeInto,
      allowAutoMerge: false,
      dataSourceId: dataSourceId,
      publisher: publisher,
    );
  });
  final r = result;
  if (r != null) {
    unawaited(ref.read(servicesProvider).images.saveMissing(r.listingId));
  }
  if (r != null && r.merged && context.mounted) {
    showMessage(context, SLib.mergedInto(r.reason ?? ''));
  }
  return r;
}

/// 把数据源给出的候选收进房源库：先取完整信息，再走和其他来源一样的入库流程。
/// 返回入库后的房源编号；失败或用户取消时返回空。
Future<String?> saveCandidate(
  BuildContext context,
  WidgetRef ref,
  Candidate candidate,
) async {
  if (ref.read(currentProjectIdProvider) == null) {
    showMessage(context, SSrc.noProject);
    return null;
  }
  final hub = ref.read(servicesProvider).sources;
  final Candidate full;
  try {
    full = await hub.detail(candidate.id);
  } on SourceException catch (e) {
    if (context.mounted) showMessage(context, SSrc.failure(e.code, e.message));
    return null;
  }
  if (!context.mounted) return null;
  final result = await ingestWithConfirm(
    context,
    ref,
    full.draft.draft,
    SourceOrigin.dataSource,
    dataSourceId: full.sourceId,
    publisher: full.draft.publisher,
  );
  if (result != null && context.mounted && !result.merged) {
    showMessage(context, SSrc.savedDone(full.draft.draft.title));
  }
  return result?.listingId;
}

/// 用匹配的数据源解析粘贴的链接并入库。没有数据源能解析、或者解析失败时
/// 返回空，由调用方改用手动填写；[handled] 为真表示用户已经看到结果。
Future<({IngestResult? result, bool handled})> _resolvePasted(
  BuildContext context,
  WidgetRef ref,
  String url,
) async {
  final hub = ref.read(servicesProvider).sources;
  if (hub.sourcesFor(url).isEmpty) return (result: null, handled: false);
  showMessage(context, SSrc.resolving);
  final Candidate? candidate;
  try {
    candidate = await hub.resolveUrl(url);
  } on SourceException catch (e) {
    if (context.mounted) {
      showMessage(context, SSrc.resolveFailed(SSrc.failure(e.code, e.message)));
    }
    return (result: null, handled: false);
  }
  if (!context.mounted) return (result: null, handled: true);
  if (candidate == null) {
    showMessage(context, SSrc.resolveNothing);
    return (result: null, handled: false);
  }
  final result = await ingestWithConfirm(
    context,
    ref,
    candidate.draft.draft,
    SourceOrigin.dataSource,
    dataSourceId: candidate.sourceId,
    publisher: candidate.draft.publisher,
  );
  if (result != null && context.mounted && !result.merged) {
    showMessage(context, SSrc.savedDone(candidate.draft.draft.title));
  }
  return (result: result, handled: true);
}

/// 打开房源表单并入库。[source] 是随房源保存的来源记录。[organized] 是内置 AI
/// 整理出的草稿：表单按它填好，由用户核对后保存。
Future<IngestResult?> createFromForm(
  BuildContext context,
  WidgetRef ref, {
  Map<String, Object?>? source,
  OrganizedListing? organized,
}) async {
  final draft = organized?.draft;
  final form = await showListingForm(
    context,
    title: SLib.formCreateTitle,
    withCommunity: true,
    city: findCity(ref.read(projectContextProvider)?.project.cityName),
    sourceText: source?['raw_text'] as String?,
    sourceUrl: source?['url'] as String?,
    initial: draft == null ? const {} : {...draft.listing, ...draft.lease},
    initialCommunity: draft?.community ?? const {},
    notice: draft == null ? null : SLib.aiDraftNotice(draft.warnings.length),
  );
  if (form == null || !context.mounted) return null;
  final confirmed = normalizeDraft(
    formToExchange(
      form,
      source: source == null || source.isEmpty ? null : source,
    ),
  );
  return ingestWithConfirm(
    context,
    ref,
    confirmed,
    draft == null ? SourceOrigin.manual : SourceOrigin.ai,
    actor: draft == null ? Actor.user : Actor.builtinAi,
    publisher: organized?.publisher,
  );
}

/// 粘贴对话框里填的内容。
typedef _Pasted = ({String text, List<AiImage> images});

class _PasteDialog extends ConsumerStatefulWidget {
  const _PasteDialog();

  @override
  ConsumerState<_PasteDialog> createState() => _PasteDialogState();
}

class _PasteDialogState extends ConsumerState<_PasteDialog> {
  final _controller = TextEditingController();
  final _images = <AiImage>[];

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _pasteImage() async {
    final bytes = await ref.read(clipboardImageProvider)();
    if (!mounted) return;
    final type = switch (bytes == null ? null : sniffImage(bytes)) {
      '.jpg' => 'image/jpeg',
      '.png' => 'image/png',
      '.gif' => 'image/gif',
      '.webp' => 'image/webp',
      _ => null,
    };
    if (bytes == null || type == null) {
      showMessage(context, SLib.pasteNoImage);
      return;
    }
    if (_images.length >= organizeImageLimit) {
      showMessage(context, SLib.pasteTooManyImages(organizeImageLimit));
      return;
    }
    setState(() => _images.add(AiImage(bytes, type)));
  }

  @override
  Widget build(BuildContext context) {
    final ai = ref.watch(aiReadyProvider);
    return AlertDialog(
      title: Text(SLib.pasteTitle),
      content: SizedBox(
        width: 560,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _controller,
              autofocus: true,
              minLines: 8,
              maxLines: 16,
              decoration: InputDecoration(
                labelText: SLib.pasteLabel,
                alignLabelWithHint: true,
                border: const OutlineInputBorder(),
              ),
            ),
            if (ai) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  OutlinedButton.icon(
                    icon: const Icon(Icons.content_paste, size: 16),
                    label: Text(SLib.pasteImage),
                    onPressed: _pasteImage,
                  ),
                  const SizedBox(width: 12),
                  if (_images.isNotEmpty) ...[
                    Text(SLib.pasteImageCount(_images.length)),
                    TextButton(
                      onPressed: () => setState(_images.clear),
                      child: Text(SLib.pasteImageClear),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 8),
              Text(
                SLib.pasteAiHint,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(S.cancel),
        ),
        FilledButton(
          onPressed: () {
            final t = _controller.text.trim();
            if (t.isEmpty && _images.isEmpty) {
              showMessage(context, SLib.pasteEmpty);
              return;
            }
            Navigator.pop<_Pasted>(context, (text: t, images: [..._images]));
          },
          child: Text(SLib.next),
        ),
      ],
    );
  }
}

final _urlOnly = RegExp(r'^https?://\S+$');
final _urlInText = RegExp(r'https?://[^\s，。）)]+');

/// 粘贴文字或链接。链接交给匹配的数据源解析；文字和截图在配置了内置 AI 时
/// 整理成草稿，由用户核对后保存；其余情况把原文存为来源记录，显示在表单旁边。
Future<IngestResult?> createFromPaste(
  BuildContext context,
  WidgetRef ref,
) async {
  final pasted = await showDialog<_Pasted>(
    context: context,
    builder: (context) => const _PasteDialog(),
  );
  if (pasted == null || !context.mounted) return null;
  final text = pasted.text;
  final url = _urlOnly.hasMatch(text)
      ? text
      : _urlInText.firstMatch(text)?.group(0);
  if (url != null) {
    final resolved = await _resolvePasted(context, ref, url);
    if (resolved.handled || !context.mounted) return resolved.result;
  }
  final source = <String, Object?>{
    if (_urlOnly.hasMatch(text))
      'url': text
    else ...{
      if (text.isNotEmpty) 'raw_text': text,
      'url': ?_urlInText.firstMatch(text)?.group(0),
    },
  };
  final ai = ref.read(servicesProvider).ai.features;
  final onlyUrl = _urlOnly.hasMatch(text) && pasted.images.isEmpty;
  if (ai != null && !onlyUrl) {
    OrganizedListing? organized;
    try {
      organized = await withProgress(
        context,
        SLib.aiOrganizing,
        ai.organizeListing(
          text: _urlOnly.hasMatch(text) ? null : text,
          images: pasted.images,
          today: DateTime.now(),
          cityName: ref.read(projectContextProvider)?.project.cityName,
        ),
      );
    } on AiException catch (e) {
      if (context.mounted) showMessage(context, SLib.aiFailed(e.message));
    }
    if (!context.mounted) return null;
    if (organized != null) {
      final s = organized.draft.source;
      return createFromForm(
        context,
        ref,
        source: {...source, ...?s}..remove('raw_payload'),
        organized: organized,
      );
    }
  }
  return createFromForm(context, ref, source: source.isEmpty ? null : source);
}

/// 选择标准交换格式的文件，预览后导入。
Future<void> importExchangeFile(BuildContext context, WidgetRef ref) async {
  final file = await openFile(
    acceptedTypeGroups: [
      XTypeGroup(label: SLib.importPick, extensions: ['json', 'csv']),
    ],
  );
  if (file == null || !context.mounted) return;
  final wb = ref.read(workbenchProvider);
  final projectId = ref.read(currentProjectIdProvider);
  if (projectId == null) return;

  List<ListingDraft>? drafts;
  runAction(context, () {
    final text = utf8.decode(File(file.path).readAsBytesSync());
    drafts = p.extension(file.path).toLowerCase() == '.csv'
        ? parseExchangeCsv(text)
        : parseExchangeJson(text);
  });
  final list = drafts;
  if (list == null || !context.mounted) return;
  if (list.isEmpty) {
    showMessage(context, SLib.importEmpty);
    return;
  }
  final plans = [for (final d in list) wb.plan(projectId, d)];

  String planText(IngestPlan plan) {
    final certain = plan.certain;
    if (certain != null) {
      return SLib.importWillMerge(_titleOf(ref, certain.listingId));
    }
    if (plan.duplicates.isNotEmpty) {
      return SLib.importLikely(_titleOf(ref, plan.duplicates.first.listingId));
    }
    return SLib.importWillCreate;
  }

  String? communityText(IngestPlan plan) {
    final match = plan.communityMatch;
    return match != null && match.kind.needsConfirm
        ? SLib.importCommunityAsk(match.community.name)
        : null;
  }

  final go = await showDialog<bool>(
    context: context,
    builder: (context) {
      final theme = Theme.of(context);
      return AlertDialog(
        title: Text(SLib.importTitle),
        content: SizedBox(
          width: 640,
          height: 420,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${file.name} · ${SLib.importCount(list.length)}'),
              const SizedBox(height: 8),
              Expanded(
                child: ListView.separated(
                  itemCount: list.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, i) => ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text(list[i].title),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(planText(plans[i])),
                        if (communityText(plans[i]) case final t?) Text(t),
                        for (final w in list[i].warnings)
                          Text(
                            w,
                            style: TextStyle(color: theme.colorScheme.error),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(S.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(SLib.importDo),
          ),
        ],
      );
    },
  );
  if (go != true || !context.mounted) return;

  // 逐套入库。小区的叫法与已有小区相近时先问是不是同一个；同一种叫法只问一次。
  // 文件里前面的房源新建的小区，后面的房源也会对上，所以每套入库前重新判断。
  var created = 0;
  var merged = 0;
  final answers = <(String, String), bool>{};
  for (final d in list) {
    var accept = false;
    final match = wb.plan(projectId, d).communityMatch;
    if (match != null && match.kind.needsConfirm) {
      final key = (d.community!['name'] as String, match.community.id);
      accept = answers[key] ??=
          await askSameCommunity(context, d, match, dismissible: false) ??
          false;
      if (!context.mounted) return;
    }
    final ok = runAction(context, () {
      final r = wb.ingest(
        projectId,
        d,
        origin: SourceOrigin.fileImport,
        acceptCommunityMatch: accept,
      );
      r.merged ? merged++ : created++;
      unawaited(ref.read(servicesProvider).images.saveMissing(r.listingId));
    });
    if (!ok) break;
  }
  if (context.mounted && created + merged > 0) {
    showMessage(context, SLib.importDone(created, merged));
  }
}

/// 两套可能重复的房源的合并确认。合并后返回保留下来的房源。
Future<String?> showMergeDialog(
  BuildContext context,
  WidgetRef ref, {
  required String listingId,
  required DuplicateFinding finding,
}) async {
  final wb = ref.read(workbenchProvider);
  final a = wb.evaluation(listingId);
  final b = wb.evaluation(finding.listingId);
  if (a == null || b == null) return null;

  Widget column(ListingEval e) {
    final c = e.bundle.community;
    final m = e.cost.monthlyTotal;
    return Expanded(
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                e.listing.title,
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: 6),
              InfoRow(SLib.colCommunity, c?.name),
              for (final key in const [
                'rental_type',
                'building',
                'unit',
                'room_no',
                'floor',
                'area_sqm',
                'room_area_sqm',
                'monthly_rent',
              ])
                InfoRow(
                  fieldSpec(key)!.label,
                  fieldSpec(key)!.format(listingValues(e.bundle)[key]),
                ),
              InfoRow(
                SLib.colMonthly,
                m.hasBasis ? formatMoney(m.total) : null,
              ),
            ],
          ),
        ),
      ),
    );
  }

  // 返回要保留的房源；空字符串表示“不是同一套”。
  final choice = await showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(SLib.mergeTitle),
      content: SizedBox(
        width: 760,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(SLib.mergeReason(finding.tier.label, finding.reasonText)),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [column(a), column(b)],
            ),
            const SizedBox(height: 8),
            Text(
              SLib.mergeKeepHint,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(S.cancel),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, ''),
          child: Text(SLib.notSame),
        ),
        FilledButton.tonal(
          onPressed: () => Navigator.pop(context, b.listing.id),
          child: Text(SLib.mergeKeep(b.listing.title)),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, a.listing.id),
          child: Text(SLib.mergeKeep(a.listing.title)),
        ),
      ],
    ),
  );
  if (choice == null || !context.mounted) return null;
  if (choice.isEmpty) {
    if (runAction(context, () => wb.markDistinct(a.listing.id, b.listing.id))) {
      showMessage(context, SLib.markedDistinct);
    }
    return null;
  }
  final drop = choice == a.listing.id ? b.listing.id : a.listing.id;
  if (!runAction(context, () => wb.mergeListings(choice, drop))) return null;
  ref.read(compareSelectionProvider.notifier).clear();
  showMessage(context, SLib.merged);
  return choice;
}
