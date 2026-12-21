/// 修改历史里每条说明的文字。
abstract final class SHistory {
  static String created(String what) => '新建$what';
  static String deleted(String what) => '删除$what';
  static String restored(String what) => '恢复$what';
  static String edited(String what) => '修改$what';
  static String changed(String what, String from, String to) =>
      '$what：$from → $to';
  static String fieldOf(String what, String field) => '$what的$field';
  static String quoted(String kind, String name) => '$kind“$name”';
  static const none = '无';

  static String risk(String label) => '风险项“$label”';
  static String riskSet(String risk, String state) => '$risk：$state';
  static const riskNote = '备注';

  static String commute(String resident, String destination) =>
      '通勤 $resident → $destination';
  static const commuteUnknownWho = '已删除的居住者';
  static const commuteUnknownWhere = '已删除的目的地';
  static String commuteSet(String commute, String minutes) =>
      '$commute：$minutes';
  static String commuteCleared(String commute) => '清除$commute';
  static String minutes(Object m) => '$m 分钟';

  static String claim(String field, String value) => '$field $value';
  static String claimAdded(String claim) => '记下另一种说法：$claim（当前采用的值没变）';
  static String claimRemoved(String claim) => '撤回说法：$claim';
  static String claimVerified(String claim) => '标为本人核实：$claim';
  static String claimUnverified(String claim) => '取消本人核实：$claim';

  static String contactLinked(String contact) => '关联$contact';
  static String contactUnlinked(String contact) => '移出$contact';
  static String attachmentAdded(String name) => '添加附件“$name”';
  static String imageAdded(String name) =>
      name.isEmpty ? '添加图片' : '添加图片“$name”';
  static const platformImageAdded = '登记平台上的图片';
  static const imageSaved = '把平台上的图片保存到本地';
  static const coverSet = '把一张图片设为封面';
  static const coverUnset = '取消一张图片的封面';
  static const imageMoved = '调整图片挂在哪条记录上';
  static const imageRoom = '图片的房间';
  static const imageCaption = '图片的说明';
  static String sourceWith(String source, String platform) =>
      '$source（$platform）';
  static String criterion(String resident, String kind, String text) =>
      '$resident的$kind“$text”';
  static const distinctPair = '记下两套房源不是同一套';
  static const communityGone = '已删除的小区';

  static const labels = <String, Map<String, String>>{
    'project': {
      'name': '名称',
      'city_name': '城市',
      'move_in_earliest': '最早入住',
      'move_in_latest': '最晚入住',
      'budget_max': '预算上限',
      'lease_months': '预期租期',
      'usage_defaults': '每人每月用量',
      'status': '状态',
      'notes': '备注',
    },
    'resident': {'name': '称呼', 'destinations': '通勤目的地'},
    'community': {
      'name': '名称',
      'aliases': '别名',
      'district_name': '区县',
      'business_area': '商圈',
      'address': '地址',
      'build_year': '建成年份',
      'property_company': '物业公司',
      'heating': '供暖方式',
      'user_rating': '环境评分',
      'notes': '备注',
    },
    'contact': {
      'name': '称呼',
      'role': '身份',
      'phone': '电话',
      'wechat': '微信',
      'company': '公司或门店',
      'platform_account': '平台账号',
      'notes': '备注',
    },
    'viewing': {
      'mode': '方式',
      'scheduled_at': '约定时间',
      'visited_at': '实际看房时间',
      'contact_id': '带看人',
      'notes': '笔记',
    },
  };
}
