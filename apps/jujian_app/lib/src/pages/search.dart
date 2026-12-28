import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:jujian_core/jujian_core.dart' as core show Orientation;
import 'package:jujian_core/jujian_core.dart' hide Orientation;
import 'package:jujian_source_runtime/jujian_source_runtime.dart';
import 'package:jujian_store/jujian_store.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services.dart';
import '../strings/common.dart';
import '../strings/compare.dart';
import '../strings/sources.dart';
import '../widgets/common.dart';
import '../widgets/region_input.dart';
import 'ingest.dart';

/// 选项类条件里标准取值的显示名。
String _optionLabel(String filter, FilterOption option) {
  final label = option.label;
  if (label != null) return label;
  final value = option.value;
  final List<Coded>? values = switch (filter) {
    'rental_type' => RentalType.values,
    'orientation' => core.Orientation.values,
    'landlord_type' => LandlordType.values,
    _ => null,
  };
  if (filter == 'bedrooms') return SSrc.bedrooms(value);
  for (final v in values ?? const <Coded>[]) {
    if (v.code == value) return v.label;
  }
  return '$value';
}

/// 候选的一行摘要：出租方式、户型、面积、小区。
String candidateSummary(ListingDraft draft) {
  final l = draft.listing;
  String? field(String key) =>
      l[key] == null ? null : fieldSpec(key)!.format(l[key]);
  final rooms = [
    if (l['bedrooms'] != null) tr('${l['bedrooms']} 室', '${l['bedrooms']} bed'),
    if (l['living_rooms'] != null)
      tr('${l['living_rooms']} 厅', '${l['living_rooms']} living'),
  ].join(tr('', ' '));
  final community = draft.community;
  return [
    ?field('rental_type'),
    if (rooms.isNotEmpty) rooms,
    ?(field('room_area_sqm') ?? field('area_sqm')),
    ?field('orientation'),
    if (community != null)
      [?community['district_name'], community['name']].join(' '),
  ].join(' · ');
}

/// 候选是否已经在当前项目的房源库里；在的话返回房源的编号。
String? savedListingOf(Map<String, String> saved, Candidate c) {
  final ref = c.draft.ref;
  return (ref.itemId == null
          ? null
          : saved[Workbench.sourceKey(c.sourceId, itemId: ref.itemId)]) ??
      (ref.url == null
          ? null
          : saved[Workbench.sourceKey(c.sourceId, url: ref.url)]);
}

/// 把候选收藏进房源库：先取完整信息，再走和其他来源一样的入库流程。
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

/// 候选的详情：取完整信息后列出各字段。
Future<void> showCandidate(
  BuildContext context,
  WidgetRef ref,
  Candidate candidate,
) => showDialog<void>(
  context: context,
  builder: (context) => _CandidateDialog(candidate),
);

class _CandidateDialog extends ConsumerStatefulWidget {
  const _CandidateDialog(this.candidate);

  final Candidate candidate;

  @override
  ConsumerState<_CandidateDialog> createState() => _CandidateDialogState();
}

class _CandidateDialogState extends ConsumerState<_CandidateDialog> {
  late Future<Candidate> _full = _load();

  Future<Candidate> _load() =>
      ref.read(servicesProvider).sources.detail(widget.candidate.id);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final saved = ref.watch(savedFromSourcesProvider);
    return FutureBuilder<Candidate>(
      future: _full,
      builder: (context, snapshot) {
        final error = snapshot.error;
        final c = snapshot.data ?? widget.candidate;
        final draft = c.draft.draft;
        final listingId = savedListingOf(saved, c);
        final url = c.draft.ref.url;
        final publisher = c.draft.publisher;
        final rawText = draft.source?['raw_text'] as String?;
        return AlertDialog(
          title: Text(draft.title),
          content: SizedBox(
            width: 620,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    SSrc.from(c.sourceName),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (snapshot.connectionState != ConnectionState.done)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        children: [
                          const SizedBox.square(
                            dimension: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                          const SizedBox(width: 8),
                          Text(SSrc.saving),
                        ],
                      ),
                    ),
                  if (error is SourceException)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              SSrc.failure(error.code, error.message),
                              style: TextStyle(color: theme.colorScheme.error),
                            ),
                          ),
                          TextButton(
                            onPressed: () => setState(() => _full = _load()),
                            child: Text(SSrc.retry),
                          ),
                        ],
                      ),
                    ),
                  if (draft.community != null)
                    InfoRow(
                      SSrc.community,
                      [
                        ?draft.community!['district_name'],
                        draft.community!['name'],
                        ?draft.community!['address'],
                      ].join(' '),
                    ),
                  for (final spec in listingFields)
                    if (spec.key != 'title')
                      if ((spec.owner == EntityType.lease
                              ? draft.lease[spec.key]
                              : draft.listing[spec.key])
                          case final Object value)
                        InfoRow(spec.label, spec.format(value)),
                  if (publisher != null)
                    InfoRow(
                      SSrc.publisher,
                      [
                        publisher['name'],
                        if (publisher['role'] != null)
                          decodeCoded(
                            ContactRole.values,
                            publisher['role'],
                          )?.label,
                        ?publisher['company'],
                        ?publisher['phone'],
                      ].join(' · '),
                    ),
                  if (draft.images.isNotEmpty)
                    InfoRow(SSrc.imagesLabel, SSrc.images(draft.images.length)),
                  if (rawText != null) ...[
                    const SizedBox(height: 8),
                    Text(SSrc.description, style: theme.textTheme.labelLarge),
                    const SizedBox(height: 4),
                    SelectableText(rawText),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            if (url != null)
              TextButton(
                onPressed: () => launchUrl(Uri.parse(url)),
                child: Text(SSrc.openLink),
              ),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(S.close),
            ),
            if (listingId != null)
              FilledButton.tonal(
                onPressed: () {
                  Navigator.pop(context);
                  context.go('/library/$listingId');
                },
                child: Text(SSrc.openSaved),
              )
            else
              FilledButton(
                onPressed: error != null
                    ? null
                    : () async {
                        final id = await saveCandidate(context, ref, c);
                        if (id != null && context.mounted) {
                          Navigator.pop(context);
                        }
                      },
                child: Text(SSrc.save),
              ),
          ],
        );
      },
    );
  }
}

/// 搜索页：选城市和数据源，按数据源支持的条件搜索，把候选收藏进房源库。
class SearchPage extends ConsumerStatefulWidget {
  const SearchPage({super.key});

  @override
  ConsumerState<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends ConsumerState<SearchPage> {
  String? _sourceId;
  String? _cityName;
  bool _cityTouched = false;

  SourceCapabilities? _capabilities;
  String? _capabilitiesFor;
  String? _capabilitiesError;

  final _values = <String, Object?>{};
  final _texts = <String, TextEditingController>{};
  String _sort = 'default';

  final _items = <Candidate>[];
  bool _searched = false;
  bool _hasMore = false;
  int? _total;
  int _page = 0;
  bool _busy = false;
  String? _error;
  int _generation = 0;
  final _saving = <String>{};

  SourceHub get _hub => ref.read(servicesProvider).sources;

  @override
  void dispose() {
    for (final c in _texts.values) {
      c.dispose();
    }
    super.dispose();
  }

  TextEditingController _text(String key) =>
      _texts.putIfAbsent(key, TextEditingController.new);

  String? get _cityCode => findCity(_cityName)?.code;

  void _resetResults() {
    _generation++;
    _items.clear();
    _searched = false;
    _hasMore = false;
    _total = null;
    _page = 0;
    _error = null;
    _busy = false;
  }

  void _resetFilters() {
    _values.clear();
    for (final c in _texts.values) {
      c.clear();
    }
    _sort = 'default';
  }

  Future<void> _loadCapabilities(String sourceId, String cityCode) async {
    final key = '$sourceId|$cityCode';
    if (_capabilitiesFor == key) return;
    _capabilitiesFor = key;
    setState(() {
      _capabilities = null;
      _capabilitiesError = null;
      _resetFilters();
      _resetResults();
    });
    try {
      final c = await _hub.capabilities(sourceId, cityCode);
      if (!mounted || _capabilitiesFor != key) return;
      setState(() => _capabilities = c);
    } on SourceException catch (e) {
      if (!mounted || _capabilitiesFor != key) return;
      setState(() => _capabilitiesError = SSrc.failure(e.code, e.message));
    }
  }

  Map<String, Object?> _queryValues() {
    final out = <String, Object?>{};
    final filters = _capabilities?.filters ?? const <String, FilterSpec>{};
    for (final entry in filters.entries) {
      final key = entry.key;
      switch (entry.value) {
        case TextFilter():
          final text = _text(key).text.trim();
          if (text.isNotEmpty) out[key] = text;
        case RangeFilter():
          // 月租在界面上按元填，交给数据源时换算成分。
          final scale = key == 'rent' ? 100 : 1;
          final min = num.tryParse(_text('$key.min').text.trim());
          final max = num.tryParse(_text('$key.max').text.trim());
          if (min != null || max != null) {
            out[key] = {
              if (min != null) 'min': (min * scale).round(),
              if (max != null) 'max': (max * scale).round(),
            };
          }
        case OptionFilter():
          final picked = _values[key];
          if (picked is List && picked.isNotEmpty) out[key] = picked;
      }
    }
    return out;
  }

  Future<void> _search({required bool more}) async {
    final sourceId = _sourceId, cityCode = _cityCode;
    if (sourceId == null || cityCode == null || _busy) return;
    if (!more) _resetResults();
    final generation = _generation;
    final page = _page + 1;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await _hub.search(
        sourceId,
        cityCode: cityCode,
        values: _queryValues(),
        sort: _sort,
        page: page,
      );
      if (!mounted || generation != _generation) return;
      setState(() {
        final seen = {for (final c in _items) c.id};
        _items.addAll(result.items.where((c) => seen.add(c.id)));
        _hasMore = result.hasMore;
        _total = result.total;
        _page = page;
        _searched = true;
        _busy = false;
      });
    } on SourceException catch (e) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _error = SSrc.failure(e.code, e.message);
        _busy = false;
        _searched = true;
      });
    }
  }

  Future<void> _save(Candidate c) async {
    setState(() => _saving.add(c.id));
    await saveCandidate(context, ref, c);
    if (mounted) setState(() => _saving.remove(c.id));
  }

  Future<void> _pickOptions(String key, OptionFilter filter) async {
    final picked = {...?(_values[key] as List?)};
    final rows = <(FilterOption, int)>[];
    void walk(List<FilterOption> options, int depth) {
      for (final o in options) {
        rows.add((o, depth));
        walk(o.children, depth + 1);
      }
    }

    walk(filter.options, 0);
    final result = await showDialog<Set<Object?>>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          title: Text(SSrc.filterName(key)),
          content: SizedBox(
            width: 360,
            height: 420,
            child: ListView(
              children: [
                for (final (option, depth) in rows)
                  CheckboxListTile(
                    dense: true,
                    contentPadding: EdgeInsets.only(left: 16.0 * depth),
                    controlAffinity: ListTileControlAffinity.leading,
                    title: Text(_optionLabel(key, option)),
                    value: picked.contains(option.value),
                    onChanged: (v) => setLocal(() {
                      if (v == true) {
                        picked.add(option.value);
                      } else {
                        picked.remove(option.value);
                      }
                    }),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, <Object?>{}),
              child: Text(SSrc.any),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, picked),
              child: Text(S.confirm),
            ),
          ],
        ),
      ),
    );
    if (result == null || !mounted) return;
    setState(() => _values[key] = result.toList());
  }

  Widget _filter(String key, FilterSpec spec) {
    switch (spec) {
      case TextFilter():
        return SizedBox(
          width: 220,
          child: TextField(
            controller: _text(key),
            decoration: InputDecoration(
              labelText: SSrc.filterName(key),
              isDense: true,
              border: const OutlineInputBorder(),
            ),
            onSubmitted: (_) => _search(more: false),
          ),
        );
      case RangeFilter():
        Widget side(String which, String label) => SizedBox(
          width: 120,
          child: TextField(
            controller: _text('$key.$which'),
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: '${SSrc.filterName(key)} $label',
              suffixText: SSrc.rangeUnit(key),
              isDense: true,
              border: const OutlineInputBorder(),
            ),
            onSubmitted: (_) => _search(more: false),
          ),
        );
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (spec.min) side('min', SSrc.min),
            if (spec.min && spec.max)
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 6),
                child: Text('–'),
              ),
            if (spec.max) side('max', SSrc.max),
          ],
        );
      case OptionFilter():
        final picked = (_values[key] as List?) ?? const [];
        String summary() {
          if (picked.isEmpty) return SSrc.any;
          if (picked.length > 2) return SSrc.picked(picked.length);
          final names = <String>[];
          void walk(List<FilterOption> options) {
            for (final o in options) {
              if (picked.contains(o.value)) names.add(_optionLabel(key, o));
              walk(o.children);
            }
          }

          walk(spec.options);
          return names.join('、');
        }
        return OutlinedButton(
          onPressed: () => _pickOptions(key, spec),
          child: Text('${SSrc.filterName(key)}：${summary()}'),
        );
    }
  }

  Widget _row(Candidate c, Map<String, String> saved) {
    final theme = Theme.of(context);
    final draft = c.draft.draft;
    final rent = draft.lease['monthly_rent'] as int?;
    final listingId = savedListingOf(saved, c);
    final url = c.draft.ref.url;
    final image = draft.images.firstOrNull;
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: SizedBox(
                width: 96,
                height: 72,
                child: image == null
                    ? ColoredBox(
                        color: theme.colorScheme.surfaceContainerHighest,
                        child: Icon(
                          Icons.home_outlined,
                          color: theme.colorScheme.outline,
                        ),
                      )
                    : Image.network(
                        image,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => ColoredBox(
                          color: theme.colorScheme.surfaceContainerHighest,
                          child: Icon(
                            Icons.image_not_supported_outlined,
                            color: theme.colorScheme.outline,
                          ),
                        ),
                      ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TapArea(
                onTap: () => showCandidate(context, ref, c),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      draft.title,
                      style: theme.textTheme.titleSmall,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      candidateSummary(draft),
                      style: theme.textTheme.bodySmall,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      SSrc.from(c.sourceName),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 12),
            Text(
              rent == null ? SSrc.rentUnknown : SSrc.rent(formatYuan(rent)),
              style: theme.textTheme.titleSmall?.copyWith(
                color: rent == null
                    ? theme.colorScheme.onSurfaceVariant
                    : theme.colorScheme.primary,
              ),
            ),
            const SizedBox(width: 12),
            if (url != null)
              IconButton(
                tooltip: SSrc.openLink,
                icon: const Icon(Icons.open_in_new, size: 20),
                onPressed: () => launchUrl(Uri.parse(url)),
              ),
            TextButton(
              onPressed: () => showCandidate(context, ref, c),
              child: Text(SSrc.detail),
            ),
            const SizedBox(width: 4),
            if (listingId != null)
              OutlinedButton.icon(
                onPressed: () => context.go('/library/$listingId'),
                icon: const Icon(Icons.check, size: 18),
                label: Text(SSrc.saved),
              )
            else
              FilledButton.tonal(
                onPressed: _saving.contains(c.id) ? null : () => _save(c),
                child: Text(SSrc.save),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final sources = [
      for (final s in ref.watch(sourcesProvider))
        if (s.enabled) s,
    ];
    if (sources.isEmpty) {
      return EmptyHint(
        icon: Icons.travel_explore,
        title: SSearch.title,
        lines: [SSearch.what, SSearch.how, SSearch.now],
        action: Wrap(
          spacing: 8,
          children: [
            FilledButton.tonal(
              onPressed: () => context.go('/settings'),
              child: Text(SSearch.goSettings),
            ),
            TextButton(
              onPressed: () => context.go('/library'),
              child: Text(SSearch.goLibrary),
            ),
          ],
        ),
      );
    }
    final project = ref.watch(projectContextProvider)?.project;
    if (!_cityTouched) _cityName = project?.cityName;
    if (!sources.any((s) => s.meta.id == _sourceId)) {
      final code = _cityCode;
      _sourceId =
          (sources
                      .where((s) => code != null && s.meta.coversCity(code))
                      .firstOrNull ??
                  sources.first)
              .meta
              .id;
    }
    final source = sources.firstWhere((s) => s.meta.id == _sourceId);
    final cityCode = _cityCode;
    final covered = cityCode != null && source.meta.coversCity(cityCode);
    if (covered) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _loadCapabilities(source.meta.id, cityCode);
      });
    }
    final saved = ref.watch(savedFromSourcesProvider);
    final capabilities = covered ? _capabilities : null;

    final controls = Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 12,
              runSpacing: 12,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SizedBox(
                  width: 200,
                  child: CityInput(
                    label: SSrc.city,
                    value: _cityName,
                    onChanged: (name) => setState(() {
                      _cityTouched = true;
                      _cityName = name;
                    }),
                  ),
                ),
                DropdownMenu<String>(
                  key: ValueKey(_sourceId),
                  label: Text(SSrc.source),
                  initialSelection: _sourceId,
                  width: 240,
                  dropdownMenuEntries: [
                    for (final s in sources)
                      DropdownMenuEntry(value: s.meta.id, label: s.meta.name),
                  ],
                  onSelected: (id) => setState(() => _sourceId = id),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (cityCode == null)
              Text(SSrc.pickCity)
            else if (!covered)
              Text(SSrc.cityNotCovered(source.meta.name, _cityName ?? ''))
            else if (_capabilitiesError != null)
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _capabilitiesError!,
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                  ),
                  TextButton(
                    onPressed: () {
                      _capabilitiesFor = null;
                      _loadCapabilities(source.meta.id, cityCode);
                    },
                    child: Text(SSrc.retry),
                  ),
                ],
              )
            else if (capabilities == null)
              Text(SSrc.loadingFilters)
            else
              Wrap(
                spacing: 12,
                runSpacing: 12,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  for (final e in capabilities.filters.entries)
                    _filter(e.key, e.value),
                  if (capabilities.sorts.length > 1)
                    DropdownMenu<String>(
                      label: Text(SSrc.sort),
                      initialSelection: _sort,
                      width: 180,
                      dropdownMenuEntries: [
                        for (final s in capabilities.sorts)
                          DropdownMenuEntry(value: s, label: SSrc.sortName(s)),
                      ],
                      onSelected: (s) => setState(() => _sort = s ?? 'default'),
                    ),
                  FilledButton.icon(
                    onPressed: _busy ? null : () => _search(more: false),
                    icon: const Icon(Icons.search, size: 18),
                    label: Text(SSrc.search),
                  ),
                  TextButton(
                    onPressed: () => setState(_resetFilters),
                    child: Text(SSrc.clearFilters),
                  ),
                ],
              ),
          ],
        ),
      ),
    );

    return PageBody(
      title: S.navSearch,
      maxWidth: 1400,
      children: [
        controls,
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    _error!,
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                ),
                TextButton(
                  onPressed: () => _search(more: _items.isNotEmpty),
                  child: Text(SSrc.retry),
                ),
              ],
            ),
          ),
        if (!_searched && !_busy)
          Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              SSrc.startHint,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        if (_searched && _items.isEmpty && _error == null && !_busy)
          Padding(
            padding: const EdgeInsets.all(24),
            child: Text(SSrc.noResults, textAlign: TextAlign.center),
          ),
        if (_items.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              [
                if (_total != null) SSrc.total(_total!),
                SSrc.shown(_items.length),
              ].join(' · '),
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        for (final c in _items) _row(c, saved),
        if (_busy)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Center(child: Text(SSrc.searching)),
          ),
        if (_hasMore && !_busy)
          Center(
            child: OutlinedButton(
              onPressed: () => _search(more: true),
              child: Text(SSrc.loadMore),
            ),
          ),
      ],
    );
  }
}
