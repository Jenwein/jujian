/// “需求”页和新建项目的界面文字。
abstract final class SNeeds {
  static const welcomeTitle = '开始一次找房';
  static const welcomeBody =
      '先建一个找房项目，例如“2027 年春天在上海找两居室”。之后可以添加住进去的人、通勤目的地和条件。';
  static const createProject = '新建找房项目';
  static const create = '创建';

  static const projectInfo = '项目信息';
  static const name = '名称';
  static const nameHint = '2027 年春天在上海找两居室';
  static const city = '城市';
  static const moveInEarliest = '最早入住';
  static const moveInLatest = '最晚入住';
  static const budgetMax = '预算上限（按月均总成本）';
  static const leaseMonths = '预期租期';
  static const months = '个月';
  static const usageTitle = '每人每月用量（用于估算水电燃气）';
  static const electricity = '电';
  static const water = '水';
  static const gas = '燃气';
  static const kwh = '度';
  static const ton = '吨';
  static const m3 = '立方米';
  static const notes = '备注';
  static const saved = '已保存';
  static const closeProject = '把项目设为已结束';
  static const reopenProject = '重新设为进行中';
  static const deleteProject = '删除项目';
  static const projectWord = '这个找房项目';

  static const residents = '居住者';
  static const residentsHint = '将要住进去的人。每个人有自己的通勤目的地、硬性条件和偏好。';
  static const addResident = '添加居住者';
  static const residentName = '称呼';
  static const rename = '改称呼';
  static const noResidents = '还没有居住者。添加之后才能填写通勤时长和检查条件。';
  static String residentWord(String name) => '居住者“$name”以及他的条件和通勤时长';

  static const destinations = '通勤目的地';
  static const addDestination = '添加目的地';
  static const editDestination = '修改目的地';
  static const destinationName = '名称';
  static const destinationNameHint = '公司';
  static const address = '地址';
  static const mode = '出行方式';
  static const maxMinutes = '可接受的单程时长';
  static const minutes = '分钟';
  static const daysPerWeek = '每周去几天';
  static const days = '天';
  static const noDestinations = '还没有通勤目的地';
  static String destinationLine(String mode, int? max, int? days) => [
    mode,
    if (max != null) '最多 $max 分钟',
    if (days != null) '每周 $days 天',
  ].join(' · ');

  static const hardCriteria = '硬性条件';
  static const softCriteria = '偏好';
  static const addHard = '添加硬性条件';
  static const addSoft = '添加偏好';
  static const noHard = '还没有硬性条件';
  static const noSoft = '还没有偏好';
  static const field = '针对';
  static const op = '比较方式';
  static const value = '值';
  static String weightOf(int w) => '权重 $w';
  static const pickAtLeastOne = '至少选一项';
}
