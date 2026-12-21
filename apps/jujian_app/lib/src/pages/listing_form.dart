import 'package:jujian_core/jujian_core.dart';
import 'package:material_ui/material_ui.dart';

import '../strings/common.dart';
import '../strings/listings.dart';
import '../widgets/common.dart';
import '../widgets/field_input.dart';

const _roomKeys = {'room_area_sqm', 'private_bathroom', 'private_balcony'};
const _sharedKeys = {
  'room_kind',
  'roommate_count',
  'bathroom_share_count',
  'roommate_notes',
};
const _wideKinds = {
  FieldKind.longText,
  FieldKind.codedSet,
  FieldKind.tags,
  FieldKind.otherItems,
};

/// 表单里填写的小区信息所用的键。
const communityKeys = ['name', 'district_name', 'business_area', 'address'];

/// 房源表单的填写结果。
class ListingFormResult {
  const ListingFormResult({
    required this.values,
    required this.community,
    this.statedBy,
    this.verified = false,
  });

  /// 字段名到取值；空值表示未知。
  final Map<String, Object?> values;

  /// 小区信息；没有填小区名称时为空表。
  final Map<String, Object?> community;

  /// 说这些话的联系人；自己填写时为空。
  final String? statedBy;
  final bool verified;

  /// 与 [before] 相比有变化的字段。
  Map<String, Object?> changedFrom(Map<String, Object?> before) => {
    for (final e in values.entries)
      if (!_sameValue(e.value, before[e.key])) e.key: e.value,
  };
}

bool _sameValue(Object? a, Object? b) {
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!_sameValue(a[i], b[i])) return false;
    }
    return true;
  }
  if (a is Map && b is Map) {
    if (a.length != b.length) return false;
    return a.keys.every((k) => _sameValue(a[k], b[k]));
  }
  if (a is num && b is num) return a == b;
  return a == b;
}

/// 打开房源表单。[groups] 限定显示哪些分组；[initial] 是现有取值；
/// [sourceText] 和 [sourceUrl] 显示在表单旁边供对照；[contacts] 不为空时
/// 可以选择信息出自谁。
Future<ListingFormResult?> showListingForm(
  BuildContext context, {
  required String title,
  List<FieldGroup> groups = FieldGroup.values,
  Map<String, Object?> initial = const {},
  bool withCommunity = false,
  bool withClaim = false,
  List<Contact> contacts = const [],
  String? sourceText,
  String? sourceUrl,
}) => showDialog<ListingFormResult>(
  context: context,
  barrierDismissible: false,
  builder: (_) => _ListingForm(
    title: title,
    groups: groups,
    initial: initial,
    withCommunity: withCommunity,
    withClaim: withClaim,
    contacts: contacts,
    sourceText: sourceText,
    sourceUrl: sourceUrl,
  ),
);

class _ListingForm extends StatefulWidget {
  const _ListingForm({
    required this.title,
    required this.groups,
    required this.initial,
    required this.withCommunity,
    required this.withClaim,
    required this.contacts,
    this.sourceText,
    this.sourceUrl,
  });

  final String title;
  final List<FieldGroup> groups;
  final Map<String, Object?> initial;
  final bool withCommunity;
  final bool withClaim;
  final List<Contact> contacts;
  final String? sourceText;
  final String? sourceUrl;

  @override
  State<_ListingForm> createState() => _ListingFormState();
}

class _ListingFormState extends State<_ListingForm> {
  late final Map<String, Object?> _values = {
    for (final f in listingFields)
      if (widget.groups.contains(f.group)) f.key: widget.initial[f.key],
  };
  final Map<String, Object?> _community = {};
  String? _statedBy;
  bool _verified = false;

  bool _applies(FieldSpec f) {
    final rental = _values.containsKey('rental_type')
        ? _values['rental_type']
        : widget.initial['rental_type'];
    if (rental == null) return true;
    if (_roomKeys.contains(f.key)) return rental != RentalType.whole.code;
    if (_sharedKeys.contains(f.key)) {
      return rental == RentalType.sharedRoom.code;
    }
    return true;
  }

  void _submit() {
    Navigator.pop(
      context,
      ListingFormResult(
        values: {
          for (final e in _values.entries)
            if (_applies(fieldSpec(e.key)!)) e.key: e.value,
        },
        community: _community['name'] == null ? const {} : {..._community},
        statedBy: _statedBy,
        verified: _verified,
      ),
    );
  }

  Widget _group(FieldGroup group) {
    final fields = [
      for (final f in listingFields)
        if (f.group == group && _applies(f)) f,
    ];
    if (fields.isEmpty) return const SizedBox.shrink();
    return _FormSection(
      title: group.label,
      children: [
        for (final f in fields)
          SizedBox(
            key: ValueKey(f.key),
            width: _wideKinds.contains(f.kind) ? 760 : 244,
            child: FieldInput(
              spec: f,
              value: _values[f.key],
              onChanged: (v) => setState(() => _values[f.key] = v),
            ),
          ),
      ],
    );
  }

  Widget _communityText(String key, String label) => SizedBox(
    width: 244,
    child: ValueTextField<String>(
      label: label,
      value: _community[key] as String?,
      format: (s) => s,
      parse: (s) => s,
      onChanged: (v) => _community[key] = v,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final side = widget.sourceText != null || widget.sourceUrl != null;
    final form = ListView(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
      children: [
        for (final g in widget.groups) ...[
          _group(g),
          if (g == FieldGroup.overview && widget.withCommunity)
            _FormSection(
              title: SLib.community,
              children: [
                _communityText('name', SLib.communityName),
                _communityText('district_name', SLib.communityDistrict),
                _communityText('business_area', SLib.communityArea),
                _communityText('address', SLib.communityAddress),
              ],
            ),
        ],
        if (widget.withClaim)
          _FormSection(
            title: SLib.claimTitle,
            children: [
              SizedBox(
                width: 244,
                child: InputDecorator(
                  decoration: const InputDecoration(
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String?>(
                      value: _statedBy,
                      isDense: true,
                      isExpanded: true,
                      items: [
                        const DropdownMenuItem(child: Text(SLib.claimSelf)),
                        for (final c in widget.contacts)
                          DropdownMenuItem(
                            value: c.id,
                            child: Text(
                              c.role == null
                                  ? c.name
                                  : '${c.name}（${c.role!.label}）',
                            ),
                          ),
                      ],
                      onChanged: (v) => setState(() => _statedBy = v),
                    ),
                  ),
                ),
              ),
              SizedBox(
                width: 244,
                child: CheckboxListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  title: const Text(SLib.claimVerified),
                  value: _verified,
                  onChanged: (v) => setState(() => _verified = v ?? false),
                ),
              ),
              SizedBox(
                width: 760,
                child: Text(SLib.claimHint, style: theme.textTheme.bodySmall),
              ),
            ],
          ),
      ],
    );
    return Dialog(
      insetPadding: const EdgeInsets.all(32),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: side ? 1280 : 880),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 16, 16, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.title,
                      style: theme.textTheme.titleLarge,
                    ),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text(S.cancel),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(onPressed: _submit, child: const Text(S.save)),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: side
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 3, child: form),
                        const VerticalDivider(width: 1),
                        Expanded(
                          flex: 2,
                          child: ListView(
                            padding: const EdgeInsets.all(16),
                            children: [
                              if (widget.sourceUrl != null) ...[
                                Text(
                                  SLib.sourceLink,
                                  style: theme.textTheme.titleSmall,
                                ),
                                const SizedBox(height: 4),
                                SelectableText(widget.sourceUrl!),
                                const SizedBox(height: 16),
                              ],
                              if (widget.sourceText != null) ...[
                                Text(
                                  SLib.sourceSide,
                                  style: theme.textTheme.titleSmall,
                                ),
                                const SizedBox(height: 4),
                                SelectableText(widget.sourceText!),
                              ],
                            ],
                          ),
                        ),
                      ],
                    )
                  : form,
            ),
          ],
        ),
      ),
    );
  }
}

class _FormSection extends StatelessWidget {
  const _FormSection({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 12),
          Wrap(spacing: 14, runSpacing: 14, children: children),
        ],
      ),
    );
  }
}

/// 一套房源现有的字段取值，键是字段名。
Map<String, Object?> listingValues(ListingBundle bundle) {
  final listing = bundle.listing.toJson();
  final lease = bundle.lease.toJson();
  return {
    for (final f in listingFields)
      f.key: f.owner == EntityType.lease ? lease[f.key] : listing[f.key],
  };
}

/// 把表单结果拼成标准交换格式的一条房源。
Map<String, Object?> formToExchange(
  ListingFormResult result, {
  Map<String, Object?>? source,
}) {
  final raw = <String, Object?>{};
  final lease = <String, Object?>{};
  for (final e in result.values.entries) {
    if (e.value == null) continue;
    final owner = fieldSpec(e.key)!.owner;
    (owner == EntityType.lease ? lease : raw)[e.key] = e.value;
  }
  return {
    ...raw,
    if (lease.isNotEmpty) 'lease': lease,
    if (result.community.isNotEmpty) 'community': result.community,
    'source': ?source,
  };
}

/// 显示一条提示后返回，供表单没有改动时使用。
void showNothingChanged(BuildContext context) =>
    showMessage(context, SLib.nothingChanged);
