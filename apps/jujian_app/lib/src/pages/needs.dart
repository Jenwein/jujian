import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:jujian_core/jujian_core.dart';
import 'package:material_ui/material_ui.dart';

import '../services.dart';
import '../strings/common.dart';
import '../strings/listings.dart';
import '../strings/needs.dart';
import '../widgets/common.dart';
import '../widgets/field_input.dart';
import '../widgets/region_input.dart';

String _same(String s) => s;
String? _text(String s) => s;

/// 没有项目时的引导页。
class WelcomePage extends ConsumerWidget {
  const WelcomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      body: EmptyHint(
        icon: Icons.home_work_outlined,
        title: SNeeds.welcomeTitle,
        lines: [SNeeds.welcomeBody],
        action: FilledButton.icon(
          icon: const Icon(Icons.add),
          label: Text(SNeeds.createProject),
          onPressed: () => createProjectDialog(context, ref),
        ),
      ),
    );
  }
}

/// 新建找房项目并切换过去。
Future<void> createProjectDialog(BuildContext context, WidgetRef ref) async {
  final name = TextEditingController();
  String? city;
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(SNeeds.createProject),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: name,
              autofocus: true,
              decoration: InputDecoration(
                labelText: SNeeds.name,
                hintText: SNeeds.nameHint,
              ),
            ),
            const SizedBox(height: 12),
            CityInput(
              label: SNeeds.city,
              value: null,
              helperText: SNeeds.cityHint,
              onChanged: (v) => city = v,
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
          onPressed: () {
            if (name.text.trim().isNotEmpty) Navigator.pop(context, true);
          },
          child: Text(SNeeds.create),
        ),
      ],
    ),
  );
  if (ok != true || !context.mounted) return;
  runAction(context, () {
    final (project, _) = ref.read(workbenchProvider).createProject({
      'name': name.text.trim(),
      if (city != null) ...cityFields(city),
    });
    ref.read(currentProjectIdProvider.notifier).select(project.id);
  });
}

class NeedsPage extends ConsumerWidget {
  const NeedsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ctx = ref.watch(projectContextProvider);
    if (ctx == null) return const SizedBox.shrink();
    final wb = ref.read(workbenchProvider);
    return PageBody(
      title: S.navNeeds,
      children: [
        SectionColumns(
          flex: const [2, 3],
          columns: [
            [_ProjectForm(key: ValueKey(ctx.project.id), project: ctx.project)],
            [
              SectionCard(
                title: SNeeds.residents,
                subtitle: SNeeds.residentsHint,
                actions: [
                  FilledButton.tonalIcon(
                    icon: const Icon(Icons.person_add_alt, size: 18),
                    label: Text(SNeeds.addResident),
                    onPressed: () async {
                      final name = await promptText(
                        context,
                        title: SNeeds.addResident,
                        label: SNeeds.residentName,
                      );
                      if (name == null || !context.mounted) return;
                      runAction(
                        context,
                        () => wb.upsertResident(ctx.project.id, {'name': name}),
                      );
                    },
                  ),
                ],
                child: ctx.residents.isEmpty
                    ? Text(SNeeds.noResidents)
                    : Column(
                        children: [
                          for (final r in ctx.residents)
                            _ResidentCard(
                              resident: r,
                              criteria: ctx.criteriaOf(r.id),
                            ),
                        ],
                      ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

class _ProjectForm extends ConsumerStatefulWidget {
  const _ProjectForm({super.key, required this.project});

  final Project project;

  @override
  ConsumerState<_ProjectForm> createState() => _ProjectFormState();
}

class _ProjectFormState extends ConsumerState<_ProjectForm> {
  late Map<String, Object?> _values = _initial();
  bool _dirty = false;
  bool _editing = false;

  Map<String, Object?> _initial() {
    final p = widget.project;
    return {
      'name': p.name,
      'city_name': p.cityName,
      'move_in_earliest': p.moveInEarliest,
      'move_in_latest': p.moveInLatest,
      'budget_max': p.budgetMax,
      'lease_months': p.leaseMonths,
      'electricity_kwh': p.usageDefaults.electricityKwh,
      'water_ton': p.usageDefaults.waterTon,
      'gas_m3': p.usageDefaults.gasM3,
      'notes': p.notes,
    };
  }

  @override
  void didUpdateWidget(_ProjectForm old) {
    super.didUpdateWidget(old);
    if (!_dirty) _values = _initial();
  }

  void _set(String key, Object? value) => setState(() {
    _values[key] = value;
    _dirty = true;
  });

  void _save() {
    final v = _values;
    final name = (v['name'] as String?)?.trim() ?? '';
    if (name.isEmpty) {
      showMessage(context, S.required);
      return;
    }
    const defaults = UsageDefaults();
    final ok = runAction(context, () {
      ref.read(workbenchProvider).updateProject(widget.project.id, {
        'name': name,
        ...cityFields(v['city_name'] as String?),
        'move_in_earliest': v['move_in_earliest'],
        'move_in_latest': v['move_in_latest'],
        'budget_max': v['budget_max'],
        'lease_months': v['lease_months'] ?? 12,
        'usage_defaults': {
          'electricity_kwh': v['electricity_kwh'] ?? defaults.electricityKwh,
          'water_ton': v['water_ton'] ?? defaults.waterTon,
          'gas_m3': v['gas_m3'] ?? defaults.gasM3,
        },
        'notes': v['notes'],
      });
    });
    if (ok) {
      setState(() {
        _dirty = false;
        _editing = false;
      });
      showMessage(context, SNeeds.saved);
    }
  }

  Widget _usage(String key, String label, String unit) => SizedBox(
    width: 150,
    child: ValueTextField<double>(
      label: label,
      value: _values[key] as double?,
      format: formatNumber,
      parse: (s) {
        final d = double.tryParse(s);
        return d == null || d < 0 ? null : d;
      },
      onChanged: (x) => _set(key, x),
      suffix: unit,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final p = widget.project;
    final wb = ref.read(workbenchProvider);
    final closed = p.status == ProjectStatus.closed;
    return SectionCard(
      title: SNeeds.projectInfo,
      subtitle: p.status.label,
      actions: [
        if (!_editing)
          TextButton.icon(
            icon: const Icon(Icons.edit_outlined, size: 18),
            label: Text(S.edit),
            onPressed: () => setState(() => _editing = true),
          ),
        PopupMenuButton<String>(
          tooltip: S.moreActions,
          itemBuilder: (context) => [
            PopupMenuItem(
              value: 'status',
              child: Text(closed ? SNeeds.reopenProject : SNeeds.closeProject),
            ),
            PopupMenuItem(value: 'delete', child: Text(SNeeds.deleteProject)),
          ],
          onSelected: (action) async {
            if (action == 'status') {
              runAction(
                context,
                () => wb.updateProject(p.id, {
                  'status':
                      (closed ? ProjectStatus.active : ProjectStatus.closed)
                          .code,
                }),
              );
            } else if (await confirmDialog(
                  context,
                  title: SNeeds.deleteProject,
                  message: S.deleteConfirm(SNeeds.projectWord),
                  confirmLabel: S.delete,
                ) &&
                context.mounted) {
              runAction(context, () => wb.deleteProject(p.id));
            }
          },
        ),
      ],
      child: _editing ? _form(context) : _summary(p),
    );
  }

  Widget _summary(Project p) {
    final u = p.usageDefaults;
    return Column(
      children: [
        InfoRow(SNeeds.name, p.name),
        InfoRow(SNeeds.city, p.cityName ?? S.notSet),
        InfoRow(
          SNeeds.moveIn,
          SNeeds.dateRange(p.moveInEarliest, p.moveInLatest) ?? S.notSet,
        ),
        InfoRow(SNeeds.leaseMonths, '${p.leaseMonths} ${SNeeds.months}'),
        InfoRow(
          SNeeds.budgetBrief,
          p.budgetMax == null
              ? S.notSet
              : '${formatMoney(p.budgetMax!)}${SLib.perMonth}',
        ),
        InfoRow(
          SNeeds.usageBrief,
          [
            '${SNeeds.electricity} ${formatNumber(u.electricityKwh)} '
                '${SNeeds.kwh}',
            '${SNeeds.water} ${formatNumber(u.waterTon)} ${SNeeds.ton}',
            '${SNeeds.gas} ${formatNumber(u.gasM3)} ${SNeeds.m3}',
          ].join(' · '),
        ),
        if (p.notes != null) InfoRow(SNeeds.notes, p.notes),
      ],
    );
  }

  Widget _form(BuildContext context) {
    final theme = Theme.of(context);
    Widget group(String title) => Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 12),
      child: Text(title, style: theme.textTheme.titleSmall),
    );
    const gap = SizedBox(width: 12, height: 12);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        group(SNeeds.groupBasic),
        ValueTextField<String>(
          label: SNeeds.name,
          value: _values['name'] as String?,
          format: _same,
          parse: _text,
          onChanged: (x) => _set('name', x),
        ),
        gap,
        CityInput(
          label: SNeeds.city,
          value: _values['city_name'] as String?,
          onChanged: (x) => _set('city_name', x),
        ),
        gap,
        ValueTextField<String>(
          label: SNeeds.notes,
          value: _values['notes'] as String?,
          format: _same,
          parse: _text,
          onChanged: (x) => _set('notes', x),
          maxLines: 2,
        ),
        gap,
        group(SNeeds.groupTime),
        Row(
          children: [
            Expanded(
              child: DateInput(
                label: SNeeds.moveInEarliest,
                value: _values['move_in_earliest'] as String?,
                onChanged: (x) => _set('move_in_earliest', x),
              ),
            ),
            gap,
            Expanded(
              child: DateInput(
                label: SNeeds.moveInLatest,
                value: _values['move_in_latest'] as String?,
                onChanged: (x) => _set('move_in_latest', x),
              ),
            ),
          ],
        ),
        gap,
        ValueTextField<int>(
          label: SNeeds.leaseMonths,
          value: _values['lease_months'] as int?,
          format: (x) => '$x',
          parse: (s) {
            final n = int.tryParse(s);
            return n == null || n < 1 ? null : n;
          },
          onChanged: (x) => _set('lease_months', x),
          suffix: SNeeds.months,
        ),
        gap,
        group(SNeeds.groupBudget),
        ValueTextField<int>(
          label: SNeeds.budgetMax,
          value: _values['budget_max'] as int?,
          format: formatYuan,
          parse: parseYuan,
          errorText: S.invalidMoney,
          onChanged: (x) => _set('budget_max', x),
          suffix: S.yuan,
        ),
        gap,
        ExpansionTile(
          title: Text(SNeeds.usageGroup, style: theme.textTheme.titleSmall),
          subtitle: Text(SNeeds.usageTitle, style: theme.textTheme.bodySmall),
          tilePadding: EdgeInsets.zero,
          childrenPadding: const EdgeInsets.only(top: 8, bottom: 8),
          shape: const Border(),
          expandedAlignment: Alignment.centerLeft,
          maintainState: true,
          children: [
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                _usage('electricity_kwh', SNeeds.electricity, SNeeds.kwh),
                _usage('water_ton', SNeeds.water, SNeeds.ton),
                _usage('gas_m3', SNeeds.gas, SNeeds.m3),
              ],
            ),
          ],
        ),
        gap,
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            TextButton(
              onPressed: () => setState(() {
                _values = _initial();
                _dirty = false;
                _editing = false;
              }),
              child: Text(S.cancel),
            ),
            const SizedBox(width: 8),
            FilledButton(onPressed: _dirty ? _save : null, child: Text(S.save)),
          ],
        ),
      ],
    );
  }
}

class _ResidentCard extends ConsumerWidget {
  const _ResidentCard({required this.resident, required this.criteria});

  final Resident resident;
  final List<Criterion> criteria;

  Map<String, Object?> _criterionJson(Criterion c) => {
    'kind': c.kind.code,
    'field_key': c.fieldKey,
    'op': c.op.code,
    'value': c.value,
    'weight': c.weight,
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final wb = ref.read(workbenchProvider);
    final theme = Theme.of(context);
    final r = resident;

    void saveDestinations(List<Destination> list) => runAction(
      context,
      () => wb.upsertResident(r.projectId, {
        'destinations': [for (final d in list) d.toJson()],
      }, residentId: r.id),
    );

    void saveCriteria(List<Map<String, Object?>> list) =>
        runAction(context, () => wb.setCriteria(r.id, list));

    Widget criteriaBlock(CriterionKind kind) {
      final own = [
        for (final c in criteria)
          if (c.kind == kind) c,
      ];
      final hard = kind == CriterionKind.hard;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                hard ? SNeeds.hardCriteria : SNeeds.softCriteria,
                style: theme.textTheme.titleSmall,
              ),
              const Spacer(),
              TextButton.icon(
                icon: const Icon(Icons.add, size: 18),
                label: Text(hard ? SNeeds.addHard : SNeeds.addSoft),
                onPressed: () async {
                  final created = await showDialog<Map<String, Object?>>(
                    context: context,
                    builder: (_) => _CriterionDialog(kind: kind),
                  );
                  if (created == null) return;
                  saveCriteria([
                    for (final c in criteria) _criterionJson(c),
                    created,
                  ]);
                },
              ),
            ],
          ),
          if (own.isEmpty)
            Text(
              hard ? SNeeds.noHard : SNeeds.noSoft,
              style: theme.textTheme.bodySmall,
            ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final c in own)
                InputChip(
                  label: Text(
                    hard
                        ? describeCriterion(c)
                        : '${describeCriterion(c)} · '
                              '${SNeeds.weightOf(c.weight ?? 3)}',
                  ),
                  onDeleted: () => saveCriteria([
                    for (final x in criteria)
                      if (x.id != c.id) _criterionJson(x),
                  ]),
                ),
            ],
          ),
        ],
      );
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        border: Border.all(color: theme.colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.person_outline),
              const SizedBox(width: 8),
              Expanded(child: Text(r.name, style: theme.textTheme.titleMedium)),
              IconButton(
                tooltip: SNeeds.rename,
                icon: const Icon(Icons.edit_outlined, size: 18),
                onPressed: () async {
                  final name = await promptText(
                    context,
                    title: SNeeds.rename,
                    label: SNeeds.residentName,
                    initial: r.name,
                  );
                  if (name == null || !context.mounted) return;
                  runAction(
                    context,
                    () => wb.upsertResident(r.projectId, {
                      'name': name,
                    }, residentId: r.id),
                  );
                },
              ),
              IconButton(
                tooltip: S.delete,
                icon: const Icon(Icons.delete_outline, size: 18),
                onPressed: () async {
                  if (await confirmDialog(
                        context,
                        title: S.delete,
                        message: S.deleteConfirm(SNeeds.residentWord(r.name)),
                        confirmLabel: S.delete,
                      ) &&
                      context.mounted) {
                    runAction(context, () => wb.deleteResident(r.id));
                  }
                },
              ),
            ],
          ),
          const Divider(),
          Row(
            children: [
              Text(SNeeds.destinations, style: theme.textTheme.titleSmall),
              const Spacer(),
              TextButton.icon(
                icon: const Icon(Icons.add, size: 18),
                label: Text(SNeeds.addDestination),
                onPressed: () async {
                  final d = await showDialog<Destination>(
                    context: context,
                    builder: (_) => const _DestinationDialog(),
                  );
                  if (d != null) saveDestinations([...r.destinations, d]);
                },
              ),
            ],
          ),
          if (r.destinations.isEmpty)
            Text(SNeeds.noDestinations, style: theme.textTheme.bodySmall),
          for (var i = 0; i < r.destinations.length; i++)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.place_outlined, size: 20),
              title: Text(
                [
                  r.destinations[i].name,
                  if (r.destinations[i].address != null)
                    r.destinations[i].address!,
                ].join(' · '),
              ),
              subtitle: Text(
                SNeeds.destinationLine(
                  r.destinations[i].mode.label,
                  r.destinations[i].maxMinutes,
                  r.destinations[i].daysPerWeek,
                ),
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: S.edit,
                    icon: const Icon(Icons.edit_outlined, size: 18),
                    onPressed: () async {
                      final d = await showDialog<Destination>(
                        context: context,
                        builder: (_) =>
                            _DestinationDialog(initial: r.destinations[i]),
                      );
                      if (d == null) return;
                      saveDestinations([
                        for (var j = 0; j < r.destinations.length; j++)
                          j == i ? d : r.destinations[j],
                      ]);
                    },
                  ),
                  // 通勤结果按目的地的位置记录，所以只允许删最后一个。
                  if (i == r.destinations.length - 1)
                    IconButton(
                      tooltip: S.delete,
                      icon: const Icon(Icons.close, size: 18),
                      onPressed: () =>
                          saveDestinations(r.destinations.sublist(0, i)),
                    ),
                ],
              ),
            ),
          const SizedBox(height: 8),
          criteriaBlock(CriterionKind.hard),
          const SizedBox(height: 8),
          criteriaBlock(CriterionKind.soft),
        ],
      ),
    );
  }
}

class _DestinationDialog extends StatefulWidget {
  const _DestinationDialog({this.initial});

  final Destination? initial;

  @override
  State<_DestinationDialog> createState() => _DestinationDialogState();
}

class _DestinationDialogState extends State<_DestinationDialog> {
  late String? _name = widget.initial?.name;
  late String? _address = widget.initial?.address;
  late String _mode = (widget.initial?.mode ?? CommuteMode.transit).code;
  late int? _max = widget.initial?.maxMinutes;
  late int? _days = widget.initial?.daysPerWeek;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        widget.initial == null ? SNeeds.addDestination : SNeeds.editDestination,
      ),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ValueTextField<String>(
              label: SNeeds.destinationName,
              hint: SNeeds.destinationNameHint,
              value: _name,
              format: _same,
              parse: _text,
              onChanged: (v) => _name = v,
            ),
            const SizedBox(height: 12),
            ValueTextField<String>(
              label: SNeeds.address,
              value: _address,
              format: _same,
              parse: _text,
              onChanged: (v) => _address = v,
            ),
            const SizedBox(height: 12),
            CodedDropdown(
              label: SNeeds.mode,
              values: CommuteMode.values,
              value: _mode,
              allowUnknown: false,
              onChanged: (v) => setState(() => _mode = v!),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: ValueTextField<int>(
                    label: SNeeds.maxMinutes,
                    value: _max,
                    format: (v) => '$v',
                    parse: int.tryParse,
                    onChanged: (v) => _max = v,
                    suffix: SNeeds.minutes,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ValueTextField<int>(
                    label: SNeeds.daysPerWeek,
                    value: _days,
                    format: (v) => '$v',
                    parse: (s) {
                      final n = int.tryParse(s);
                      return n == null || n < 1 || n > 7 ? null : n;
                    },
                    onChanged: (v) => _days = v,
                    suffix: SNeeds.days,
                  ),
                ),
              ],
            ),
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
            final name = _name?.trim() ?? '';
            if (name.isEmpty) {
              showMessage(context, S.required);
              return;
            }
            final old = widget.initial;
            final sameAddress = old?.address == _address;
            Navigator.pop(
              context,
              Destination(
                name: name,
                address: _address,
                lng: sameAddress ? old?.lng : null,
                lat: sameAddress ? old?.lat : null,
                mode: decodeCoded(CommuteMode.values, _mode)!,
                maxMinutes: _max,
                daysPerWeek: _days,
              ),
            );
          },
          child: Text(S.confirm),
        ),
      ],
    );
  }
}

class _CriterionDialog extends StatefulWidget {
  const _CriterionDialog({required this.kind});

  final CriterionKind kind;

  @override
  State<_CriterionDialog> createState() => _CriterionDialogState();
}

class _CriterionDialogState extends State<_CriterionDialog> {
  CriterionField _field = criterionFields.first;
  late CriterionOp _op = _field.ops.first;
  Object? _value;
  int _weight = 3;

  void _setField(CriterionField f) => setState(() {
    _field = f;
    _op = f.ops.first;
    _value = null;
  });

  Widget _valueInput() {
    switch (_field.kind) {
      case CriterionValueKind.money:
        return ValueTextField<int>(
          key: ValueKey(_field.key),
          label: SNeeds.value,
          value: _value as int?,
          format: formatYuan,
          parse: parseYuan,
          errorText: S.invalidMoney,
          onChanged: (v) => _value = v,
          suffix: S.yuan,
        );
      case CriterionValueKind.number:
        return ValueTextField<num>(
          key: ValueKey(_field.key),
          label: SNeeds.value,
          value: _value as num?,
          format: formatNumber,
          parse: num.tryParse,
          onChanged: (v) => _value = v,
          suffix: _field.unit,
        );
      case CriterionValueKind.yesNo:
        return SegmentedButton<bool>(
          showSelectedIcon: false,
          emptySelectionAllowed: true,
          segments: [
            ButtonSegment(value: true, label: Text(S.yes)),
            ButtonSegment(value: false, label: Text(S.no)),
          ],
          selected: {if (_value is bool) _value! as bool},
          onSelectionChanged: (s) =>
              setState(() => _value = s.isEmpty ? null : s.first),
        );
      case CriterionValueKind.coded:
      case CriterionValueKind.codedSet:
        if (_op == CriterionOp.inList) {
          final selected = ((_value as List?) ?? const []).cast<String>();
          return Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final v in _field.values!)
                FilterChip(
                  label: Text(v.label),
                  selected: selected.contains(v.code),
                  onSelected: (on) => setState(() {
                    final next = {...selected};
                    on ? next.add(v.code) : next.remove(v.code);
                    _value = next.toList();
                  }),
                ),
            ],
          );
        }
        return CodedDropdown(
          label: SNeeds.value,
          values: _field.values!,
          value: _value is String ? _value! as String : null,
          allowUnknown: false,
          onChanged: (v) => setState(() => _value = v),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final soft = widget.kind == CriterionKind.soft;
    return AlertDialog(
      title: Text(soft ? SNeeds.addSoft : SNeeds.addHard),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            InputDecorator(
              decoration: InputDecoration(
                labelText: SNeeds.field,
                isDense: true,
                border: OutlineInputBorder(),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<CriterionField>(
                  value: _field,
                  isDense: true,
                  isExpanded: true,
                  items: [
                    for (final f in criterionFields)
                      DropdownMenuItem(value: f, child: Text(f.label)),
                  ],
                  onChanged: (f) => _setField(f!),
                ),
              ),
            ),
            const SizedBox(height: 12),
            if (_field.ops.length > 1) ...[
              InputDecorator(
                decoration: InputDecoration(
                  labelText: SNeeds.op,
                  isDense: true,
                  border: OutlineInputBorder(),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<CriterionOp>(
                    value: _op,
                    isDense: true,
                    isExpanded: true,
                    items: [
                      for (final o in _field.ops)
                        DropdownMenuItem(value: o, child: Text(o.label)),
                    ],
                    onChanged: (o) => setState(() {
                      _op = o!;
                      _value = null;
                    }),
                  ),
                ),
              ),
              const SizedBox(height: 12),
            ],
            _valueInput(),
            if (soft) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Text(SNeeds.weightOf(_weight)),
                  Expanded(
                    child: Slider(
                      value: _weight.toDouble(),
                      min: 1,
                      max: 5,
                      divisions: 4,
                      label: '$_weight',
                      onChanged: (v) => setState(() => _weight = v.round()),
                    ),
                  ),
                ],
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
            final v = _value;
            if (v == null || (v is List && v.isEmpty)) {
              showMessage(
                context,
                v is List ? SNeeds.pickAtLeastOne : S.required,
              );
              return;
            }
            Navigator.pop(context, <String, Object?>{
              'kind': widget.kind.code,
              'field_key': _field.key,
              'op': _op.code,
              'value': v,
              if (soft) 'weight': _weight,
            });
          },
          child: Text(S.confirm),
        ),
      ],
    );
  }
}
