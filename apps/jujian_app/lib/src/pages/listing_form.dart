import 'package:jujian_core/jujian_core.dart';
import 'package:material_ui/material_ui.dart';

import '../strings/common.dart';
import '../strings/listings.dart';
import '../widgets/common.dart';
import '../widgets/field_input.dart';
import '../widgets/region_input.dart';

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

/// 默认展开的常用字段；其余字段收在“更多字段”里，已经填过的照常显示。
const _commonKeys = {
  'title',
  'rental_type',
  'landlord_type',
  'subway_station',
  'subway_walk_minutes',
  'bedrooms',
  'living_rooms',
  'bathrooms',
  'area_sqm',
  'floor',
  'room_area_sqm',
  'room_kind',
  'available_from',
  'monthly_rent',
  'deposit_amount',
  'pay_cycle_months',
  'agent_fee',
  'notes',
};
const _commonCommunityKeys = {'name', 'district_name'};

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
/// 可以选择信息出自谁；[city] 决定区县清单。
Future<ListingFormResult?> showListingForm(
  BuildContext context, {
  required String title,
  List<FieldGroup> groups = FieldGroup.values,
  Map<String, Object?> initial = const {},
  Map<String, Object?> initialCommunity = const {},
  String? notice,
  bool withCommunity = false,
  bool withClaim = false,
  List<Contact> contacts = const [],
  String? sourceText,
  String? sourceUrl,
  City? city,
}) => showDialog<ListingFormResult>(
  context: context,
  barrierDismissible: false,
  builder: (_) => _ListingForm(
    title: title,
    groups: groups,
    initial: initial,
    initialCommunity: initialCommunity,
    notice: notice,
    withCommunity: withCommunity,
    withClaim: withClaim,
    contacts: contacts,
    sourceText: sourceText,
    sourceUrl: sourceUrl,
    city: city,
  ),
);

class _ListingForm extends StatefulWidget {
  const _ListingForm({
    required this.title,
    required this.groups,
    required this.initial,
    this.initialCommunity = const {},
    this.notice,
    required this.withCommunity,
    required this.withClaim,
    required this.contacts,
    this.sourceText,
    this.sourceUrl,
    this.city,
  });

  final String title;
  final List<FieldGroup> groups;
  final Map<String, Object?> initial;

  /// 小区信息的初始值，键见 [communityKeys]。
  final Map<String, Object?> initialCommunity;

  /// 显示在表单最上面的一句提示。
  final String? notice;
  final bool withCommunity;
  final bool withClaim;
  final List<Contact> contacts;
  final String? sourceText;
  final String? sourceUrl;
  final City? city;

  @override
  State<_ListingForm> createState() => _ListingFormState();
}

class _ListingFormState extends State<_ListingForm> {
  late final Map<String, Object?> _values = {
    for (final f in listingFields)
      if (widget.groups.contains(f.group)) f.key: widget.initial[f.key],
  };
  late final Map<String, Object?> _community = {
    for (final k in communityKeys)
      if (widget.initialCommunity[k] != null) k: widget.initialCommunity[k],
  };
  String? _statedBy;
  bool _verified = false;
  bool _showAll = false;

  /// 按出租方式决定字段是否有意义：按间出租才有房间的信息，合租才有室友的信息。
  bool _applies(FieldSpec f) {
    final rental = _values.containsKey('rental_type')
        ? _values['rental_type']
        : widget.initial['rental_type'];
    if (_sharedKeys.contains(f.key)) {
      return rental == RentalType.sharedRoom.code;
    }
    if (_roomKeys.contains(f.key)) {
      return rental == RentalType.sharedRoom.code ||
          rental == RentalType.apartmentUnit.code;
    }
    return true;
  }

  /// 这次打开表单后填过的字段，收起“更多字段”后仍然显示。
  final Set<String> _touched = {};

  /// 字段现在是否显示：常用的、原来就有内容的、这次填过的，或者展开了“更多字段”。
  bool _visible(FieldSpec f) =>
      _applies(f) &&
      (_showAll ||
          _commonKeys.contains(f.key) ||
          widget.initial[f.key] != null ||
          _touched.contains(f.key));

  bool _communityVisible(String key) =>
      _showAll ||
      widget.initialCommunity[key] != null ||
      _commonCommunityKeys.contains(key) ||
      _touched.contains('community.$key');

  /// 收在“更多字段”里、现在没有显示的字段数。
  int get _hiddenCount =>
      [
        for (final f in listingFields)
          if (widget.groups.contains(f.group) && _applies(f) && !_visible(f)) f,
      ].length +
      (widget.withCommunity
          ? communityKeys.where((k) => !_communityVisible(k)).length
          : 0);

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
        if (f.group == group && _visible(f)) f,
    ];
    if (fields.isEmpty) return const SizedBox.shrink();
    return _FormSection(
      title: group.label,
      children: [
        for (final f in fields)
          _FormCell(
            key: ValueKey(f.key),
            wide: _wideKinds.contains(f.kind),
            child: FieldInput(
              spec: f,
              value: _values[f.key],
              onChanged: (v) => setState(() {
                _values[f.key] = v;
                _touched.add(f.key);
              }),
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
      onChanged: (v) {
        _community[key] = v;
        _touched.add('community.$key');
      },
    ),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final side = widget.sourceText != null || widget.sourceUrl != null;
    final form = ListView(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
      children: [
        if (widget.notice != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(
              children: [
                Icon(
                  Icons.auto_awesome,
                  size: 18,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(child: Text(widget.notice!)),
              ],
            ),
          ),
        for (final g in widget.groups) ...[
          _group(g),
          if (g == FieldGroup.overview && widget.withCommunity)
            _FormSection(
              title: SLib.community,
              children: [
                _communityText('name', SLib.communityName),
                DistrictInput(
                  width: 244,
                  label: SLib.communityDistrict,
                  value: _community['district_name'] as String?,
                  city: widget.city,
                  onChanged: (v) {
                    _community['district_name'] = v;
                    _touched.add('community.district_name');
                  },
                ),
                if (_communityVisible('business_area'))
                  _communityText('business_area', SLib.communityArea),
                if (_communityVisible('address'))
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
                        DropdownMenuItem(child: Text(SLib.claimSelf)),
                        for (final c in widget.contacts)
                          DropdownMenuItem(
                            value: c.id,
                            child: Text(
                              c.role == null
                                  ? c.name
                                  : tr(
                                      '${c.name}（${c.role!.label}）',
                                      '${c.name} (${c.role!.label})',
                                    ),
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
                  title: Text(SLib.claimVerified),
                  value: _verified,
                  onChanged: (v) => setState(() => _verified = v ?? false),
                ),
              ),
              _FormCell(
                wide: true,
                child: Text(SLib.claimHint, style: theme.textTheme.bodySmall),
              ),
            ],
          ),
        if (_showAll || _hiddenCount > 0)
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                icon: Icon(
                  _showAll ? Icons.expand_less : Icons.expand_more,
                  size: 18,
                ),
                label: Text(
                  _showAll ? SLib.fewerFields : SLib.moreFields(_hiddenCount),
                ),
                onPressed: () => setState(() => _showAll = !_showAll),
              ),
            ),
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
                    child: Text(S.cancel),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(onPressed: _submit, child: Text(S.save)),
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

/// 表单里的一格。宽的一格占满整行，但不超过表单的宽度。
class _FormCell extends StatelessWidget {
  const _FormCell({super.key, required this.child, this.wide = false});

  final Widget child;
  final bool wide;

  @override
  Widget build(BuildContext context) => wide
      ? ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: SizedBox(width: double.infinity, child: child),
        )
      : SizedBox(width: 244, child: child);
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
