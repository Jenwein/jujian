import 'package:jujian_core/jujian_core.dart';
import 'package:material_ui/material_ui.dart';

/// 清单里的一项：填进输入框的文字和旁边的说明。
typedef Suggestion = (String text, String? detail);

/// 带可搜索清单的输入框。可以从清单里选，也可以直接输入清单里没有的内容。
class SuggestField extends StatefulWidget {
  const SuggestField({
    super.key,
    required this.label,
    required this.value,
    required this.search,
    required this.onChanged,
    this.helperText,
    this.width,
  });

  final String label;
  final String? value;

  /// 按关键词给出清单；关键词为空时给出整个清单。
  final List<Suggestion> Function(String keyword) search;

  /// 内容每次改变时给出当前文字，清空时给出空值。
  final void Function(String? value) onChanged;
  final String? helperText;
  final double? width;

  @override
  State<SuggestField> createState() => _SuggestFieldState();
}

class _SuggestFieldState extends State<SuggestField> {
  late final _controller = TextEditingController(text: widget.value ?? '');
  final _focus = FocusNode();

  /// 从清单里选定、或者打开时就有的内容。输入框里是它时列出整个清单。
  late String _settled = _controller.text;

  @override
  void didUpdateWidget(SuggestField old) {
    super.didUpdateWidget(old);
    final v = widget.value ?? '';
    if (widget.value != old.value && v != _controller.text.trim()) {
      _controller.text = v;
      _settled = v;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _emit(String text) {
    final t = text.trim();
    widget.onChanged(t.isEmpty ? null : t);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      width: widget.width,
      child: LayoutBuilder(
        builder: (context, box) => RawAutocomplete<Suggestion>(
          textEditingController: _controller,
          focusNode: _focus,
          displayStringForOption: (o) => o.$1,
          optionsBuilder: (v) =>
              widget.search(v.text == _settled ? '' : v.text.trim()),
          onSelected: (o) {
            _settled = o.$1;
            _emit(o.$1);
          },
          fieldViewBuilder: (context, controller, focus, submit) => TextField(
            controller: controller,
            focusNode: focus,
            decoration: InputDecoration(
              labelText: widget.label,
              helperText: widget.helperText,
              suffixIcon: const Icon(Icons.arrow_drop_down),
            ),
            onChanged: _emit,
            onSubmitted: (_) => submit(),
          ),
          optionsViewBuilder: (context, select, options) {
            final list = options.toList();
            final current = AutocompleteHighlightedOption.of(context);
            return Align(
              alignment: AlignmentDirectional.topStart,
              child: Material(
                elevation: 6,
                borderRadius: BorderRadius.circular(8),
                clipBehavior: Clip.antiAlias,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: box.maxWidth,
                    maxHeight: 280,
                  ),
                  child: ListView.builder(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    shrinkWrap: true,
                    itemCount: list.length,
                    itemBuilder: (context, i) => ListTile(
                      dense: true,
                      tileColor: i == current
                          ? scheme.surfaceContainerHighest
                          : null,
                      title: Text(list[i].$1),
                      trailing: list[i].$2 == null
                          ? null
                          : Text(
                              list[i].$2!,
                              style: TextStyle(color: scheme.onSurfaceVariant),
                            ),
                      onTap: () => select(list[i]),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// 城市在清单里的说明：中文界面写所在的省，英文界面写拼音。
String? _cityDetail(City c) {
  if (currentLanguage == AppLanguage.en) {
    return c.pinyin[0].toUpperCase() + c.pinyin.substring(1);
  }
  return c.province.isEmpty ? null : c.province;
}

/// 从内置清单里选城市，也可以直接输入。
class CityInput extends StatelessWidget {
  const CityInput({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.helperText,
  });

  final String label;
  final String? value;
  final void Function(String? name) onChanged;
  final String? helperText;

  @override
  Widget build(BuildContext context) => SuggestField(
    label: label,
    value: value,
    helperText: helperText,
    onChanged: onChanged,
    search: (k) => [for (final c in searchCities(k)) (c.name, _cityDetail(c))],
  );
}

/// 从 [city] 的区县里选，也可以直接输入。城市未知时只能输入。
class DistrictInput extends StatelessWidget {
  const DistrictInput({
    super.key,
    required this.label,
    required this.value,
    required this.city,
    required this.onChanged,
    this.width,
  });

  final String label;
  final String? value;
  final City? city;
  final void Function(String? name) onChanged;
  final double? width;

  @override
  Widget build(BuildContext context) => SuggestField(
    label: label,
    value: value,
    width: width,
    onChanged: onChanged,
    search: (k) => [
      for (final d in city?.districts ?? const <String>[])
        if (d.contains(k)) (d, null),
    ],
  );
}

/// 城市名对应的两个字段。清单里没有的城市只记名称。
Map<String, Object?> cityFields(String? name) {
  final city = findCity(name);
  return {'city_code': city?.code, 'city_name': city?.name ?? name};
}
