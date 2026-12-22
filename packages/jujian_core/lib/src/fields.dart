/// 房源和租赁条款的字段目录：中文名、类型、适用范围和默认提问。
/// 表单、对比表、未知项清单、文件导入导出和 MCP 都从这里取字段信息。
library;

import 'language.dart';
import 'entities.dart';
import 'enums.dart';
import 'format.dart';

enum FieldKind {
  text,
  longText,
  integer,
  decimal,
  money,
  yesNo,
  date,
  coded,
  codedSet,
  tags,
  otherItems,
}

enum FieldGroup {
  overview('概览'),
  location('位置'),
  house('房屋'),
  shared('合租信息'),
  terms('租期和约定'),
  fees('费用'),
  review('备注和标签');

  const FieldGroup(this.zhLabel);
  final String zhLabel;
  String get label => term(zhLabel);
}

bool _always(Listing _) => true;
bool _whenRoom(Listing l) => l.isRoom;
bool _whenShared(Listing l) => l.rentalType == RentalType.sharedRoom;

class FieldSpec {
  const FieldSpec(
    this.key,
    this.zhLabel,
    this.kind,
    this.group, {
    this.owner = EntityType.listing,
    this.values,
    String? unit,
    String? question,
    this.appliesTo = _always,
    this.tracked = true,
    this.display,
  }) : zhUnit = unit,
       zhQuestion = question;

  final String key;
  final String zhLabel;
  String get label => term(zhLabel);
  final FieldKind kind;
  final FieldGroup group;

  /// 字段记在房源上还是租赁条款上。
  final EntityType owner;

  /// [FieldKind.coded] 和 [FieldKind.codedSet] 的可选取值。
  final List<Coded>? values;

  /// 数值的单位，例如“平方米”。
  String? get unit => unitTerm(zhUnit);
  final String? zhUnit;

  /// 这个字段未知时该问对方的话。
  String? get question => zhQuestion == null ? null : term(zhQuestion!);
  final String? zhQuestion;

  /// 这个字段对给定房源是否有意义。
  final bool Function(Listing listing) appliesTo;

  /// 为空时是否算作“未知项”。标题、备注这类用户自己写的字段不算。
  final bool tracked;

  /// 取值有专门的写法时用它，代替按类型的默认写法。
  final String Function(Object value)? display;

  /// 是否属于要记录出处的关键字段。
  bool get isKey =>
      owner == EntityType.lease || _keyListingFields.contains(key);

  String get defaultQuestion =>
      question ?? tr('$label是什么情况？', 'What about $label?');

  /// 把 JSON 里的取值写成给人看的文字；空值写成“未知”。
  String format(Object? value) {
    if (value == null) return unknownText;
    if (display != null) return display!(value);
    switch (kind) {
      case FieldKind.text:
      case FieldKind.longText:
      case FieldKind.date:
        return value as String;
      case FieldKind.integer:
      case FieldKind.decimal:
        final n = formatNumber(value as num);
        return unit == null ? n : '$n $unit';
      case FieldKind.money:
        final m = formatYuan(value as int);
        return tr('$m ${unit ?? '元'}', '$m ${unit ?? 'CNY'}');
      case FieldKind.yesNo:
        return formatBool(value as bool);
      case FieldKind.coded:
        return _label(value as String);
      case FieldKind.codedSet:
        final list = (value as List).cast<String>();
        return list.isEmpty
            ? tr('无', 'None')
            : list.map(_label).join(tr('、', ', '));
      case FieldKind.tags:
        final list = (value as List).cast<String>();
        return list.isEmpty ? tr('无', 'None') : list.join(tr('、', ', '));
      case FieldKind.otherItems:
        final list = (value as List).cast<Map<Object?, Object?>>();
        if (list.isEmpty) return tr('无', 'None');
        return [
          for (final i in list)
            tr(
              '${i['name']} ${formatYuan(i['amount'] as int)} 元'
                  '（${_cycleLabel(i['cycle'] as String)}）',
              '${i['name']} ${formatYuan(i['amount'] as int)} CNY'
                  ' (${_cycleLabel(i['cycle'] as String)})',
            ),
        ].join(tr('；', '; '));
    }
  }

  String _label(String code) {
    for (final v in values ?? const <Coded>[]) {
      if (v.code == code) return v.label;
    }
    return code;
  }
}

String _payCycle(Object value) => payCycleLabel(value as int);

String _cycleLabel(String code) =>
    decodeCoded(FeeCycle.values, code)?.label ?? code;

const _keyListingFields = {
  'area_sqm',
  'room_area_sqm',
  'landlord_type',
  'room_kind',
  'floor',
  'building',
  'unit',
  'room_no',
};

const _l = EntityType.lease;

/// 房源和租赁条款的全部可编辑字段，按表单里的顺序排列。
const List<FieldSpec> listingFields = [
  FieldSpec('title', '标题', FieldKind.text, FieldGroup.overview, tracked: false),
  FieldSpec(
    'rental_type',
    '出租方式',
    FieldKind.coded,
    FieldGroup.overview,
    values: RentalType.values,
    question: '是整租还是合租？',
  ),
  FieldSpec(
    'landlord_type',
    '出租方类型',
    FieldKind.coded,
    FieldGroup.overview,
    values: LandlordType.values,
    question: '您是房东本人、中介，还是二房东或转租？',
  ),
  FieldSpec(
    'address_text',
    '地址原文',
    FieldKind.text,
    FieldGroup.location,
    question: '具体地址是哪里？',
  ),
  FieldSpec(
    'building',
    '楼栋',
    FieldKind.text,
    FieldGroup.location,
    question: '在几号楼？',
  ),
  FieldSpec('unit', '单元', FieldKind.text, FieldGroup.location, tracked: false),
  FieldSpec(
    'room_no',
    '房号',
    FieldKind.text,
    FieldGroup.location,
    tracked: false,
  ),
  FieldSpec(
    'subway_station',
    '最近地铁站',
    FieldKind.text,
    FieldGroup.location,
    question: '最近的地铁站是哪一站？',
  ),
  FieldSpec(
    'subway_walk_minutes',
    '到地铁站步行',
    FieldKind.integer,
    FieldGroup.location,
    unit: '分钟',
    question: '走到地铁站要多久？',
  ),
  FieldSpec(
    'bedrooms',
    '室',
    FieldKind.integer,
    FieldGroup.house,
    question: '整套是几室几厅几卫？',
  ),
  FieldSpec(
    'living_rooms',
    '厅',
    FieldKind.integer,
    FieldGroup.house,
    question: '整套是几室几厅几卫？',
  ),
  FieldSpec(
    'bathrooms',
    '卫',
    FieldKind.integer,
    FieldGroup.house,
    question: '整套是几室几厅几卫？',
  ),
  FieldSpec(
    'area_sqm',
    '整套面积',
    FieldKind.decimal,
    FieldGroup.house,
    unit: '平方米',
    question: '整套面积是多少平方米？',
  ),
  FieldSpec(
    'floor',
    '所在楼层',
    FieldKind.integer,
    FieldGroup.house,
    unit: '层',
    question: '在几楼？',
  ),
  FieldSpec(
    'total_floors',
    '总楼层',
    FieldKind.integer,
    FieldGroup.house,
    unit: '层',
    question: '这栋楼一共几层？',
  ),
  FieldSpec(
    'elevator',
    '电梯',
    FieldKind.yesNo,
    FieldGroup.house,
    question: '有电梯吗？',
  ),
  FieldSpec(
    'orientation',
    '朝向',
    FieldKind.coded,
    FieldGroup.house,
    values: Orientation.values,
    question: '房间朝哪个方向？',
  ),
  FieldSpec(
    'decoration',
    '装修',
    FieldKind.coded,
    FieldGroup.house,
    values: Decoration.values,
    question: '装修情况怎么样？',
  ),
  FieldSpec(
    'facilities',
    '设施',
    FieldKind.codedSet,
    FieldGroup.house,
    values: Facility.values,
    question: '家具家电有哪些？',
  ),
  FieldSpec(
    'room_area_sqm',
    '出租房间面积',
    FieldKind.decimal,
    FieldGroup.shared,
    unit: '平方米',
    question: '出租的这一间有多少平方米？',
    appliesTo: _whenRoom,
  ),
  FieldSpec(
    'room_kind',
    '房间类型',
    FieldKind.coded,
    FieldGroup.shared,
    values: RoomKind.values,
    question: '出租的是主卧、次卧，还是隔断间？',
    appliesTo: _whenShared,
  ),
  FieldSpec(
    'private_bathroom',
    '独立卫生间',
    FieldKind.yesNo,
    FieldGroup.shared,
    question: '房间带独立卫生间吗？',
    appliesTo: _whenRoom,
  ),
  FieldSpec(
    'private_balcony',
    '独立阳台',
    FieldKind.yesNo,
    FieldGroup.shared,
    question: '房间带独立阳台吗？',
    appliesTo: _whenRoom,
  ),
  FieldSpec(
    'roommate_count',
    '室友人数',
    FieldKind.integer,
    FieldGroup.shared,
    unit: '人',
    question: '一共住几位室友？',
    appliesTo: _whenShared,
  ),
  FieldSpec(
    'bathroom_share_count',
    '共用卫生间的人数',
    FieldKind.integer,
    FieldGroup.shared,
    unit: '人',
    question: '卫生间几个人共用？',
    appliesTo: _whenShared,
  ),
  FieldSpec(
    'roommate_notes',
    '室友情况',
    FieldKind.longText,
    FieldGroup.shared,
    question: '室友是做什么的，作息怎么样？',
    appliesTo: _whenShared,
  ),
  FieldSpec(
    'available_from',
    '可入住日期',
    FieldKind.date,
    FieldGroup.terms,
    owner: _l,
    question: '最早什么时候可以入住？',
  ),
  FieldSpec(
    'min_lease_months',
    '最短租期',
    FieldKind.integer,
    FieldGroup.terms,
    owner: _l,
    unit: '个月',
    question: '最短要租多久？',
  ),
  FieldSpec(
    'pets_allowed',
    '可养宠物',
    FieldKind.yesNo,
    FieldGroup.terms,
    owner: _l,
    question: '可以养宠物吗？',
  ),
  FieldSpec(
    'residence_permit',
    '可办居住证',
    FieldKind.yesNo,
    FieldGroup.terms,
    owner: _l,
    question: '可以配合办理居住证吗？',
  ),
  FieldSpec(
    'monthly_rent',
    '月租',
    FieldKind.money,
    FieldGroup.fees,
    owner: _l,
    question: '月租是多少？',
  ),
  FieldSpec(
    'deposit_amount',
    '押金',
    FieldKind.money,
    FieldGroup.fees,
    owner: _l,
    question: '押金是多少？',
  ),
  FieldSpec(
    'pay_cycle_months',
    '付款周期',
    FieldKind.integer,
    FieldGroup.fees,
    owner: _l,
    display: _payCycle,
    question: '租金多久付一次？',
  ),
  FieldSpec(
    'agent_fee',
    '中介费',
    FieldKind.money,
    FieldGroup.fees,
    owner: _l,
    question: '有中介费吗，多少？',
  ),
  FieldSpec(
    'service_fee_monthly',
    '服务费或管理费',
    FieldKind.money,
    FieldGroup.fees,
    owner: _l,
    unit: '元/月',
    question: '每月有服务费或管理费吗，多少？',
  ),
  FieldSpec(
    'property_fee_monthly',
    '物业费',
    FieldKind.money,
    FieldGroup.fees,
    owner: _l,
    unit: '元/月',
    question: '物业费谁出，每月多少？',
  ),
  FieldSpec(
    'heating_fee_yearly',
    '取暖费',
    FieldKind.money,
    FieldGroup.fees,
    owner: _l,
    unit: '元/年',
    question: '取暖费谁出，每年多少？',
  ),
  FieldSpec(
    'internet_fee_monthly',
    '网费',
    FieldKind.money,
    FieldGroup.fees,
    owner: _l,
    unit: '元/月',
    question: '宽带费用怎么算？',
  ),
  FieldSpec(
    'utility_type',
    '水电性质',
    FieldKind.coded,
    FieldGroup.fees,
    owner: _l,
    values: UtilityType.values,
    question: '水电是民用还是商用？',
  ),
  FieldSpec(
    'electricity_price',
    '电价',
    FieldKind.money,
    FieldGroup.fees,
    owner: _l,
    unit: '元/度',
    question: '电费一度多少钱？',
  ),
  FieldSpec(
    'water_price',
    '水价',
    FieldKind.money,
    FieldGroup.fees,
    owner: _l,
    unit: '元/吨',
    question: '水费一吨多少钱？',
  ),
  FieldSpec(
    'gas_price',
    '燃气价',
    FieldKind.money,
    FieldGroup.fees,
    owner: _l,
    unit: '元/立方米',
    question: '燃气一立方米多少钱？',
  ),
  FieldSpec(
    'other_items',
    '其他费用',
    FieldKind.otherItems,
    FieldGroup.fees,
    owner: _l,
    question: '除了以上这些，还有别的费用吗？',
  ),
  FieldSpec(
    'condition_rating',
    '房屋条件评分',
    FieldKind.integer,
    FieldGroup.review,
    unit: '分',
    tracked: false,
  ),
  FieldSpec('tags', '标签', FieldKind.tags, FieldGroup.review, tracked: false),
  FieldSpec(
    'notes',
    '备注',
    FieldKind.longText,
    FieldGroup.review,
    tracked: false,
  ),
];

final Map<String, FieldSpec> _byKey = {for (final f in listingFields) f.key: f};

/// 按字段名找字段信息，找不到时返回空。
FieldSpec? fieldSpec(String key) => _byKey[key];

/// 属于租赁条款的字段名。
final Set<String> leaseFieldKeys = {
  for (final f in listingFields)
    if (f.owner == EntityType.lease) f.key,
};

/// 要记录出处的关键字段名。
final Set<String> keyFieldKeys = {
  for (final f in listingFields)
    if (f.isKey) f.key,
};
