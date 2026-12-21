import 'package:jujian_core/jujian_core.dart';
import 'package:material_ui/material_ui.dart';

import '../strings/common.dart';
import 'common.dart';

/// 可以清空的文字输入框。[parse] 把文字换成取值，返回空表示格式不对。
class ValueTextField<T extends Object> extends StatefulWidget {
  const ValueTextField({
    super.key,
    required this.label,
    required this.value,
    required this.format,
    required this.parse,
    required this.onChanged,
    this.errorText = S.invalidNumber,
    this.suffix,
    this.maxLines = 1,
    this.hint,
    this.width,
  });

  final String label;
  final T? value;
  final String Function(T value) format;
  final T? Function(String text) parse;

  /// 内容合法时给出取值（清空时给出空值）；格式不对时不调用。
  final void Function(T? value) onChanged;
  final String errorText;
  final String? suffix;
  final int maxLines;
  final String? hint;
  final double? width;

  @override
  State<ValueTextField<T>> createState() => _ValueTextFieldState<T>();
}

class _ValueTextFieldState<T extends Object> extends State<ValueTextField<T>> {
  late final TextEditingController _controller;
  bool _invalid = false;

  @override
  void initState() {
    super.initState();
    final v = widget.value;
    _controller = TextEditingController(
      text: v == null ? '' : widget.format(v),
    );
  }

  @override
  void didUpdateWidget(ValueTextField<T> old) {
    super.didUpdateWidget(old);
    final v = widget.value;
    final text = v == null ? '' : widget.format(v);
    final current = widget.parse(_controller.text.trim());
    // 外部改了取值（例如快捷填写）时同步显示。
    if (v != current && !(_invalid && v == old.value)) {
      _controller.text = text;
      _invalid = false;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _changed(String text) {
    final t = text.trim();
    if (t.isEmpty) {
      setState(() => _invalid = false);
      widget.onChanged(null);
      return;
    }
    final v = widget.parse(t);
    setState(() => _invalid = v == null);
    if (v != null) widget.onChanged(v);
  }

  @override
  Widget build(BuildContext context) {
    final field = TextField(
      controller: _controller,
      maxLines: widget.maxLines,
      onChanged: _changed,
      decoration: InputDecoration(
        labelText: widget.label,
        hintText: widget.hint,
        suffixText: widget.suffix,
        errorText: _invalid ? widget.errorText : null,
        isDense: true,
        border: const OutlineInputBorder(),
      ),
    );
    return widget.width == null
        ? field
        : SizedBox(width: widget.width, child: field);
  }
}

String? _text(String s) => s;
String _same(String s) => s;
int? _nonNegative(String s) {
  final n = parseSmallNumber(s);
  return n == null || n < 0 ? null : n;
}

/// 输入框的标题：字段名后面带单位，例如“整套面积（平方米）”“月租（元）”。
String fieldInputLabel(FieldSpec spec) {
  final unit = spec.kind == FieldKind.money ? spec.unit ?? S.yuan : spec.unit;
  return unit == null ? spec.label : '${spec.label}（$unit）';
}

/// 按字段的类型给出对应的输入控件。[value] 和 [onChanged] 用的是字段在
/// JSON 里的写法；空值表示未知。
class FieldInput extends StatelessWidget {
  const FieldInput({
    super.key,
    required this.spec,
    required this.value,
    required this.onChanged,
  });

  final FieldSpec spec;
  final Object? value;
  final void Function(Object? value) onChanged;

  @override
  Widget build(BuildContext context) {
    switch (spec.kind) {
      case FieldKind.text:
        return ValueTextField<String>(
          label: spec.label,
          value: value as String?,
          format: _same,
          parse: _text,
          onChanged: onChanged,
        );
      case FieldKind.longText:
        return ValueTextField<String>(
          label: spec.label,
          value: value as String?,
          format: _same,
          parse: _text,
          onChanged: onChanged,
          maxLines: 3,
        );
      case FieldKind.integer:
        if (spec.key == 'pay_cycle_months') {
          return PayCycleInput(
            label: spec.label,
            value: value as int?,
            onChanged: onChanged,
          );
        }
        return ValueTextField<int>(
          label: fieldInputLabel(spec),
          value: value as int?,
          format: (v) => '$v',
          parse: spec.key == 'floor' ? int.tryParse : _nonNegative,
          onChanged: onChanged,
        );
      case FieldKind.decimal:
        return ValueTextField<double>(
          label: fieldInputLabel(spec),
          value: (value as num?)?.toDouble(),
          format: formatNumber,
          parse: (s) {
            final d = double.tryParse(s);
            return d == null || d < 0 ? null : d;
          },
          onChanged: onChanged,
        );
      case FieldKind.money:
        return ValueTextField<int>(
          label: fieldInputLabel(spec),
          value: value as int?,
          format: formatYuan,
          parse: (s) {
            final c = parseYuan(s);
            return c == null || c < 0 ? null : c;
          },
          onChanged: onChanged,
          errorText: S.invalidMoney,
        );
      case FieldKind.date:
        return DateInput(
          label: spec.label,
          value: value as String?,
          onChanged: onChanged,
        );
      case FieldKind.yesNo:
        return _Labeled(
          label: spec.label,
          child: SegmentedButton<bool?>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: null, label: Text(S.unknown)),
              ButtonSegment(value: true, label: Text(S.yes)),
              ButtonSegment(value: false, label: Text(S.no)),
            ],
            selected: {value as bool?},
            onSelectionChanged: (s) => onChanged(s.first),
          ),
        );
      case FieldKind.coded:
        return CodedDropdown(
          label: spec.label,
          values: spec.values!,
          value: value as String?,
          onChanged: onChanged,
        );
      case FieldKind.codedSet:
        final selected = (value as List?)?.cast<String>().toSet();
        return _Labeled(
          label: spec.label,
          child: Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              FilterChip(
                label: const Text(S.stillUnknown),
                selected: selected == null,
                onSelected: (on) => onChanged(on ? null : <String>[]),
              ),
              for (final v in spec.values!)
                FilterChip(
                  label: Text(v.label),
                  selected: selected?.contains(v.code) ?? false,
                  onSelected: (on) {
                    final next = {...?selected};
                    on ? next.add(v.code) : next.remove(v.code);
                    onChanged([
                      for (final x in spec.values!)
                        if (next.contains(x.code)) x.code,
                    ]);
                  },
                ),
            ],
          ),
        );
      case FieldKind.tags:
        return ValueTextField<List<String>>(
          label: spec.label,
          value: (value as List?)?.cast<String>(),
          format: (v) => v.join('、'),
          parse: (s) => [
            for (final t in s.split(RegExp(r'[、,，;；\s]+')))
              if (t.isNotEmpty) t,
          ],
          onChanged: (v) => onChanged(v ?? const <String>[]),
          hint: S.tagsHint,
        );
      case FieldKind.otherItems:
        return OtherItemsInput(
          label: spec.label,
          value: (value as List?)?.cast<Map<Object?, Object?>>(),
          onChanged: onChanged,
        );
    }
  }
}

class _Labeled extends StatelessWidget {
  const _Labeled({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 4),
        child,
      ],
    );
  }
}

/// 从固定取值里选一个，可以选“未知”。
class CodedDropdown extends StatelessWidget {
  const CodedDropdown({
    super.key,
    required this.label,
    required this.values,
    required this.value,
    required this.onChanged,
    this.allowUnknown = true,
  });

  final String label;
  final List<Coded> values;
  final String? value;
  final void Function(String? code) onChanged;
  final bool allowUnknown;

  @override
  Widget build(BuildContext context) {
    return InputDecorator(
      decoration: InputDecoration(
        labelText: label,
        isDense: true,
        border: const OutlineInputBorder(),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String?>(
          value: value,
          isDense: true,
          isExpanded: true,
          items: [
            if (allowUnknown)
              const DropdownMenuItem<String?>(child: Text(S.unknown)),
            for (final v in values)
              DropdownMenuItem<String?>(value: v.code, child: Text(v.label)),
          ],
          onChanged: onChanged,
        ),
      ),
    );
  }
}

/// 付款周期：从日付、月付、季付、半年付、年付里选；选“其他”时填每次付几个月。
class PayCycleInput extends StatefulWidget {
  const PayCycleInput({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final int? value;
  final void Function(int? months) onChanged;

  @override
  State<PayCycleInput> createState() => _PayCycleInputState();
}

class _PayCycleInputState extends State<PayCycleInput> {
  static const _unknown = -1;
  static const _other = -2;

  late bool _custom =
      widget.value != null && !standardPayCycles.contains(widget.value);

  @override
  Widget build(BuildContext context) {
    final v = widget.value;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        InputDecorator(
          decoration: InputDecoration(
            labelText: widget.label,
            isDense: true,
            border: const OutlineInputBorder(),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<int>(
              value: _custom ? _other : v ?? _unknown,
              isDense: true,
              isExpanded: true,
              items: [
                const DropdownMenuItem(value: _unknown, child: Text(S.unknown)),
                for (final m in standardPayCycles)
                  DropdownMenuItem(value: m, child: Text(payCycleLabel(m))),
                const DropdownMenuItem(
                  value: _other,
                  child: Text(S.payCycleOther),
                ),
              ],
              onChanged: (picked) {
                if (picked == null) return;
                setState(() => _custom = picked == _other);
                if (picked == _other) {
                  if (v != null && standardPayCycles.contains(v)) {
                    widget.onChanged(null);
                  }
                } else {
                  widget.onChanged(picked == _unknown ? null : picked);
                }
              },
            ),
          ),
        ),
        if (_custom)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: ValueTextField<int>(
              label: S.payCycleMonths,
              value: v,
              format: (m) => '$m',
              parse: (s) {
                final n = parseSmallNumber(s);
                return n == null || n < 1 ? null : n;
              },
              onChanged: widget.onChanged,
            ),
          ),
      ],
    );
  }
}

/// 日期输入：可以直接填 `YYYY-MM-DD`，也可以从日历里选。
class DateInput extends StatelessWidget {
  const DateInput({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final String? value;
  final void Function(String? value) onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: ValueTextField<String>(
            key: ValueKey(value),
            label: label,
            value: value,
            format: _same,
            parse: (s) => isIsoDate(s) ? s : null,
            onChanged: onChanged,
            errorText: S.invalidDate,
            hint: S.dateHint,
          ),
        ),
        IconButton(
          tooltip: S.pickDate,
          icon: const Icon(Icons.calendar_today_outlined, size: 18),
          onPressed: () async {
            final now = DateTime.now();
            final picked = await showDatePicker(
              context: context,
              initialDate: value == null ? now : DateTime.parse(value!),
              firstDate: DateTime(now.year - 5),
              lastDate: DateTime(now.year + 5),
            );
            if (picked != null) onChanged(formatLocalDate(picked));
          },
        ),
      ],
    );
  }
}

/// “其他费用”列表的编辑。
class OtherItemsInput extends StatelessWidget {
  const OtherItemsInput({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final List<Map<Object?, Object?>>? value;
  final void Function(Object? value) onChanged;

  @override
  Widget build(BuildContext context) {
    final items = value;
    void replace(int index, Map<Object?, Object?> item) {
      onChanged([
        for (var i = 0; i < items!.length; i++) i == index ? item : items[i],
      ]);
    }

    return _Labeled(
      label: label,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 6,
            children: [
              ChoiceChip(
                label: const Text(S.stillUnknown),
                selected: items == null,
                onSelected: (_) => onChanged(null),
              ),
              ChoiceChip(
                label: const Text(S.confirmedNone),
                selected: items != null && items.isEmpty,
                onSelected: (_) => onChanged(<Object?>[]),
              ),
            ],
          ),
          for (var i = 0; i < (items?.length ?? 0); i++)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: ValueTextField<String>(
                      key: ValueKey('name-$i-${items!.length}'),
                      label: S.otherItemName,
                      value: items[i]['name'] as String?,
                      format: _same,
                      parse: _text,
                      onChanged: (v) =>
                          replace(i, {...items[i], 'name': v ?? ''}),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 2,
                    child: ValueTextField<int>(
                      key: ValueKey('amount-$i-${items.length}'),
                      label: S.otherItemAmount,
                      value: items[i]['amount'] as int?,
                      format: formatYuan,
                      parse: parseYuan,
                      errorText: S.invalidMoney,
                      onChanged: (v) =>
                          replace(i, {...items[i], 'amount': v ?? 0}),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 120,
                    child: CodedDropdown(
                      label: '',
                      values: FeeCycle.values,
                      value: items[i]['cycle'] as String?,
                      allowUnknown: false,
                      onChanged: (v) => replace(i, {...items[i], 'cycle': v}),
                    ),
                  ),
                  IconButton(
                    tooltip: S.delete,
                    icon: const Icon(Icons.close, size: 18),
                    onPressed: () => onChanged([
                      for (var j = 0; j < items.length; j++)
                        if (j != i) items[j],
                    ]),
                  ),
                ],
              ),
            ),
          TextButton.icon(
            icon: const Icon(Icons.add, size: 18),
            label: const Text(S.otherItemAdd),
            onPressed: () => onChanged([
              ...?items,
              {'name': '', 'amount': 0, 'cycle': FeeCycle.monthly.code},
            ]),
          ),
        ],
      ),
    );
  }
}
