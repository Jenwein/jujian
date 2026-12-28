import 'package:jujian_core/jujian_core.dart';

/// 修改历史里每条说明的文字。
abstract final class SHistory {
  static String created(String what) => tr('新建$what', 'Added: $what');
  static String deleted(String what) => tr('删除$what', 'Deleted: $what');
  static String restored(String what) => tr('恢复$what', 'Restored: $what');
  static String edited(String what) => tr('修改$what', 'Changed: $what');
  static String changed(String what, String from, String to) =>
      tr('$what：$from → $to', '$what: $from → $to');
  static String fieldOf(String what, String field) =>
      tr('$what的$field', '$what, $field');
  static String quoted(String kind, String name) => '$kind“$name”';
  static String get none => tr('无', 'None');

  static String risk(String label) => tr('风险项“$label”', 'Risk “$label”');
  static String riskSet(String risk, String state) =>
      tr('$risk：$state', '$risk: $state');
  static String get riskNote => tr('备注', 'Notes');

  static String commute(String resident, String destination) =>
      tr('通勤 $resident → $destination', 'Commute $resident → $destination');
  static String get commuteUnknownWho => tr('已删除的居住者', 'a deleted resident');
  static String get commuteUnknownWhere =>
      tr('已删除的目的地', 'a deleted destination');
  static String commuteSet(String commute, String minutes) =>
      tr('$commute：$minutes', '$commute: $minutes');
  static String commuteCleared(String commute) =>
      tr('清除$commute', 'Cleared: $commute');
  static String minutes(Object m) => tr('$m 分钟', '$m min');

  static String claim(String field, String value) => '$field $value';
  static String claimAdded(String claim) => tr(
    '记下另一种说法：$claim（当前采用的值没变）',
    'Noted another version: $claim (the value in use did not change)',
  );
  static String claimRemoved(String claim) =>
      tr('撤回说法：$claim', 'Withdrew a statement: $claim');
  static String claimVerified(String claim) =>
      tr('标为本人核实：$claim', 'Marked as verified by me: $claim');
  static String claimUnverified(String claim) =>
      tr('取消本人核实：$claim', 'No longer verified by me: $claim');

  static String contactLinked(String contact) =>
      tr('关联$contact', 'Linked: $contact');
  static String contactUnlinked(String contact) =>
      tr('移出$contact', 'Removed: $contact');
  static String attachmentAdded(String name) =>
      tr('添加附件“$name”', 'Added attachment “$name”');
  static String imageAdded(String name) => name.isEmpty
      ? tr('添加图片', 'Added an image')
      : tr('添加图片“$name”', 'Added image “$name”');
  static String get platformImageAdded =>
      tr('登记平台上的图片', 'Registered an image from the platform');
  static String get imageSaved =>
      tr('把平台上的图片保存到本地', 'Saved a platform image locally');
  static String get imageHashed =>
      tr('给一张图片记下比对用的指纹', 'Recorded a fingerprint of an image for comparison');
  static String get coverSet => tr('把一张图片设为封面', 'Set an image as the cover');
  static String get coverUnset =>
      tr('取消一张图片的封面', 'Removed an image as the cover');
  static String get imageMoved =>
      tr('调整图片挂在哪条记录上', 'Moved an image to another record');
  static String get imageRoom => tr('图片的房间', 'Image room');
  static String get imageCaption => tr('图片的说明', 'Image caption');
  static String sourceWith(String source, String platform) =>
      tr('$source（$platform）', '$source ($platform)');
  static String criterion(String resident, String kind, String text) =>
      tr('$resident的$kind“$text”', '$resident, $kind “$text”');
  static String get distinctPair =>
      tr('记下两套房源不是同一套', 'Noted that two listings are not the same home');
  static String get communityGone => tr('已删除的小区', 'a deleted community');

  static Map<String, Map<String, String>> get labels =>
      <String, Map<String, String>>{
        'project': {
          'name': tr('名称', 'Name'),
          'city_name': tr('城市', 'City'),
          'move_in_earliest': tr('最早入住', 'Earliest move-in'),
          'move_in_latest': tr('最晚入住', 'Latest move-in'),
          'budget_max': tr('预算上限', 'Budget limit'),
          'lease_months': tr('预期租期', 'Expected lease'),
          'usage_defaults': tr('每人每月用量', 'Usage per person per month'),
          'status': tr('状态', 'Status'),
          'notes': tr('备注', 'Notes'),
        },
        'resident': {
          'name': tr('称呼', 'Name'),
          'destinations': tr('通勤目的地', 'Commute destinations'),
        },
        'community': {
          'name': tr('名称', 'Name'),
          'aliases': tr('别名', 'Aliases'),
          'district_name': tr('区县', 'District'),
          'business_area': tr('商圈', 'Business area'),
          'address': tr('地址', 'Address'),
          'build_year': tr('建成年份', 'Year built'),
          'property_company': tr('物业公司', 'Property company'),
          'heating': tr('供暖方式', 'Heating'),
          'user_rating': tr('环境评分', 'Neighbourhood rating'),
          'notes': tr('备注', 'Notes'),
        },
        'contact': {
          'name': tr('称呼', 'Name'),
          'role': tr('身份', 'Role'),
          'phone': tr('电话', 'Phone'),
          'wechat': tr('微信', 'WeChat'),
          'company': tr('公司或门店', 'Company or branch'),
          'platform_account': tr('平台账号', 'Platform account'),
          'notes': tr('备注', 'Notes'),
        },
        'viewing': {
          'mode': tr('方式', 'Type'),
          'scheduled_at': tr('约定时间', 'Scheduled for'),
          'visited_at': tr('实际看房时间', 'Viewed at'),
          'contact_id': tr('带看人', 'Shown by'),
          'notes': tr('笔记', 'Notes'),
        },
      };
}
