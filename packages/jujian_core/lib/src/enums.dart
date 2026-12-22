/// 数据模型里各个取值集合的定义：代码里的写法和对应的中文名。
library;

import 'language.dart';

/// 有固定取值的字段。[code] 是保存和交换时用的写法，[zhLabel] 是中文名，
/// [label] 是按当前语言写的显示名。
abstract interface class Coded {
  String get code;
  String get zhLabel;
  String get label;
}

/// 按 [code] 找到取值；[code] 为空时返回空，找不到时报错。
T? decodeCoded<T extends Coded>(List<T> values, Object? code) {
  if (code == null) return null;
  for (final v in values) {
    if (v.code == code) return v;
  }
  throw FormatException(tr('未知的取值：$code', 'Unknown value: $code'));
}

/// 按 [code]、中文名或显示名找到取值，找不到时返回空。
T? lookupCoded<T extends Coded>(List<T> values, String text) {
  final t = text.trim();
  for (final v in values) {
    if (v.code == t || v.zhLabel == t || v.label == t) return v;
  }
  return null;
}

enum ProjectStatus implements Coded {
  active('active', '进行中'),
  closed('closed', '已结束');

  const ProjectStatus(this.code, this.zhLabel);
  @override
  final String code;
  @override
  final String zhLabel;
  @override
  String get label => term(zhLabel);
}

enum CommuteMode implements Coded {
  transit('transit', '公交地铁'),
  driving('driving', '驾车'),
  cycling('cycling', '骑行'),
  walking('walking', '步行');

  const CommuteMode(this.code, this.zhLabel);
  @override
  final String code;
  @override
  final String zhLabel;
  @override
  String get label => term(zhLabel);
}

enum CriterionKind implements Coded {
  hard('hard', '硬性条件'),
  soft('soft', '偏好');

  const CriterionKind(this.code, this.zhLabel);
  @override
  final String code;
  @override
  final String zhLabel;
  @override
  String get label => term(zhLabel);
}

enum CriterionOp implements Coded {
  eq('eq', '等于'),
  ne('ne', '不等于'),
  lte('lte', '不超过'),
  gte('gte', '不低于'),
  inList('in', '属于'),
  contains('contains', '包含');

  const CriterionOp(this.code, this.zhLabel);
  @override
  final String code;
  @override
  final String zhLabel;
  @override
  String get label => term(zhLabel);
}

enum Heating implements Coded {
  central('central', '集中供暖'),
  self('self', '自采暖'),
  none('none', '无供暖');

  const Heating(this.code, this.zhLabel);
  @override
  final String code;
  @override
  final String zhLabel;
  @override
  String get label => term(zhLabel);
}

enum RentalType implements Coded {
  whole('whole', '整租'),
  sharedRoom('shared_room', '合租单间'),
  apartmentUnit('apartment_unit', '集中式公寓单间');

  const RentalType(this.code, this.zhLabel);
  @override
  final String code;
  @override
  final String zhLabel;
  @override
  String get label => term(zhLabel);
}

enum LandlordType implements Coded {
  owner('owner', '房东个人'),
  agent('agent', '中介'),
  sublessor('sublessor', '二房东'),
  brand('brand', '品牌公寓'),
  sublet('sublet', '转租');

  const LandlordType(this.code, this.zhLabel);
  @override
  final String code;
  @override
  final String zhLabel;
  @override
  String get label => term(zhLabel);
}

enum ListingStatus implements Coded {
  candidate('candidate', '候选'),
  interested('interested', '感兴趣'),
  contacted('contacted', '已联系'),
  scheduled('scheduled', '已约看'),
  viewed('viewed', '已看'),
  shortlisted('shortlisted', '入围'),
  rejected('rejected', '淘汰'),
  signed('signed', '签约');

  const ListingStatus(this.code, this.zhLabel);
  @override
  final String code;
  @override
  final String zhLabel;
  @override
  String get label => term(zhLabel);
}

enum Availability implements Coded {
  unknown('unknown', '还没确认是否在租'),
  available('available', '在租'),
  gone('gone', '已下架');

  const Availability(this.code, this.zhLabel);
  @override
  final String code;
  @override
  final String zhLabel;
  @override
  String get label => term(zhLabel);
}

/// 图片拍的是哪里。
enum ImageRoom implements Coded {
  livingRoom('living_room', '客厅'),
  bedroom('bedroom', '卧室'),
  kitchen('kitchen', '厨房'),
  bathroom('bathroom', '卫生间'),
  balcony('balcony', '阳台'),
  exterior('exterior', '外观'),
  floorPlan('floor_plan', '户型图'),
  other('other', '其他');

  const ImageRoom(this.code, this.zhLabel);
  @override
  final String code;
  @override
  final String zhLabel;
  @override
  String get label => term(zhLabel);
}

enum RoomKind implements Coded {
  master('master', '主卧'),
  secondary('secondary', '次卧'),
  partition('partition', '隔断间'),
  other('other', '其他');

  const RoomKind(this.code, this.zhLabel);
  @override
  final String code;
  @override
  final String zhLabel;
  @override
  String get label => term(zhLabel);
}

enum Orientation implements Coded {
  s('s', '南'),
  n('n', '北'),
  e('e', '东'),
  w('w', '西'),
  se('se', '东南'),
  sw('sw', '西南'),
  ne('ne', '东北'),
  nw('nw', '西北'),
  ns('ns', '南北通透'),
  ew('ew', '东西');

  const Orientation(this.code, this.zhLabel);
  @override
  final String code;
  @override
  final String zhLabel;
  @override
  String get label => term(zhLabel);
}

enum Decoration implements Coded {
  rough('rough', '毛坯'),
  simple('simple', '简装'),
  fine('fine', '精装');

  const Decoration(this.code, this.zhLabel);
  @override
  final String code;
  @override
  final String zhLabel;
  @override
  String get label => term(zhLabel);
}

enum Facility implements Coded {
  ac('ac', '空调'),
  washer('washer', '洗衣机'),
  fridge('fridge', '冰箱'),
  waterHeater('water_heater', '热水器'),
  bed('bed', '床'),
  wardrobe('wardrobe', '衣柜'),
  desk('desk', '书桌'),
  sofa('sofa', '沙发'),
  tv('tv', '电视'),
  broadband('broadband', '宽带'),
  gasStove('gas_stove', '燃气灶'),
  rangeHood('range_hood', '油烟机'),
  microwave('microwave', '微波炉'),
  heating('heating', '暖气');

  const Facility(this.code, this.zhLabel);
  @override
  final String code;
  @override
  final String zhLabel;
  @override
  String get label => term(zhLabel);
}

enum UtilityType implements Coded {
  residential('residential', '民用'),
  commercial('commercial', '商用');

  const UtilityType(this.code, this.zhLabel);
  @override
  final String code;
  @override
  final String zhLabel;
  @override
  String get label => term(zhLabel);
}

enum FeeCycle implements Coded {
  once('once', '一次性'),
  monthly('monthly', '每月'),
  yearly('yearly', '每年');

  const FeeCycle(this.code, this.zhLabel);
  @override
  final String code;
  @override
  final String zhLabel;
  @override
  String get label => term(zhLabel);
}

enum ClaimOrigin implements Coded {
  sourceRecord('source_record', '来源记录'),
  viewing('viewing', '看房'),
  user('user', '用户录入'),
  ai('ai', 'AI 录入');

  const ClaimOrigin(this.code, this.zhLabel);
  @override
  final String code;
  @override
  final String zhLabel;
  @override
  String get label => term(zhLabel);
}

enum SourceOrigin implements Coded {
  dataSource('data_source', '数据源'),
  manual('manual', '手动'),
  ai('ai', 'AI'),
  fileImport('file_import', '文件导入');

  const SourceOrigin(this.code, this.zhLabel);
  @override
  final String code;
  @override
  final String zhLabel;
  @override
  String get label => term(zhLabel);
}

enum ContactRole implements Coded {
  owner('owner', '房东'),
  agent('agent', '中介'),
  sublessor('sublessor', '二房东'),
  steward('steward', '公寓管家'),
  subletter('subletter', '转租人'),
  roommate('roommate', '室友');

  const ContactRole(this.code, this.zhLabel);
  @override
  final String code;
  @override
  final String zhLabel;
  @override
  String get label => term(zhLabel);
}

enum ViewingMode implements Coded {
  onsite('onsite', '实地'),
  video('video', '视频');

  const ViewingMode(this.code, this.zhLabel);
  @override
  final String code;
  @override
  final String zhLabel;
  @override
  String get label => term(zhLabel);
}

enum RiskState implements Coded {
  unknown('unknown', '还不知道'),
  ok('ok', '确认没问题'),
  problem('problem', '有问题');

  const RiskState(this.code, this.zhLabel);
  @override
  final String code;
  @override
  final String zhLabel;
  @override
  String get label => term(zhLabel);
}

enum CommuteOrigin implements Coded {
  manual('manual', '手动填写'),
  map('map', '地图服务计算');

  const CommuteOrigin(this.code, this.zhLabel);
  @override
  final String code;
  @override
  final String zhLabel;
  @override
  String get label => term(zhLabel);
}
