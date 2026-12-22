import 'package:jujian_core/jujian_core.dart';

/// “需求”页和新建项目的界面文字。
abstract final class SNeeds {
  static String get welcomeTitle => tr('开始一次找房', 'Start your search');
  static String get welcomeBody => tr(
    '先建一个找房项目，例如“2027 年春天在上海找两居室”。之后可以添加住进去的人、通勤目的地和条件。',
    'Create a project first, for example “Two-bedroom in Shanghai, spring 2027”. Then add the people moving in, their commutes and conditions.',
  );
  static String get createProject => tr('新建找房项目', 'New project');
  static String get create => tr('创建', 'Create');

  static String get projectInfo => tr('项目信息', 'Project details');
  static String get name => tr('名称', 'Name');
  static String get nameHint =>
      tr('2027 年春天在上海找两居室', 'Two-bedroom in Shanghai, spring 2027');
  static String get city => tr('城市', 'City');
  static String get moveInEarliest => tr('最早入住', 'Earliest move-in');
  static String get moveInLatest => tr('最晚入住', 'Latest move-in');
  static String get budgetMax =>
      tr('预算上限（按月均总成本）', 'Budget limit (monthly total)');
  static String get leaseMonths => tr('预期租期', 'Expected lease');
  static String get months => tr('个月', 'months');
  static String get usageTitle => tr(
    '每人每月用量（用于估算水电燃气）',
    'Usage per person per month (for estimating utilities)',
  );
  static String get electricity => tr('电', 'Electricity');
  static String get water => tr('水', 'Water');
  static String get gas => tr('燃气', 'Gas');
  static String get kwh => tr('度', 'kWh');
  static String get ton => tr('吨', 't');
  static String get m3 => tr('立方米', 'm³');
  static String get cityHint => tr(
    '可以不填。能按名称或拼音搜索，也可以直接输入清单里没有的',
    'Optional. Search by name or pinyin, or type a place that is not listed',
  );
  static String get groupBasic => tr('基本信息', 'Basics');
  static String get groupTime => tr('入住时间和租期', 'Move-in and lease');
  static String get groupBudget => tr('预算', 'Budget');
  static String get usageGroup => tr('费用估算参数', 'Cost estimate settings');
  static String get usageBrief => tr('每人每月用量', 'Usage per person');
  static String get moveIn => tr('入住时间', 'Move-in');
  static String get budgetBrief => tr('预算上限', 'Budget limit');

  /// 入住时间范围写成一句话；两头都没填时返回空。
  static String? dateRange(String? from, String? to) => switch ((from, to)) {
    (null, null) => null,
    (final a?, null) => tr('$a 起', 'From $a'),
    (null, final b?) => tr('最晚 $b', 'By $b'),
    (final a?, final b?) => a == b ? a : tr('$a 到 $b', '$a to $b'),
  };
  static String get notes => tr('备注', 'Notes');
  static String get saved => tr('已保存', 'Saved');
  static String get closeProject => tr('把项目设为已结束', 'Mark project as closed');
  static String get reopenProject => tr('重新设为进行中', 'Mark project as active');
  static String get deleteProject => tr('删除项目', 'Delete project');
  static String get projectWord => tr('这个找房项目', 'this project');

  static String get residents => tr('居住者', 'Resident');
  static String get residentsHint => tr(
    '将要住进去的人。每个人有自己的通勤目的地、硬性条件和偏好。',
    'The people moving in. Each has their own commute destinations, must-haves and preferences.',
  );
  static String get addResident => tr('添加居住者', 'Add resident');
  static String get residentName => tr('称呼', 'Name');
  static String get rename => tr('改称呼', 'Rename');
  static String get noResidents => tr(
    '还没有居住者。添加之后才能填写通勤时长和检查条件。',
    'No residents yet. Add one to fill in commute times and check conditions.',
  );
  static String residentWord(String name) => tr(
    '居住者“$name”以及他的条件和通勤时长',
    'resident “$name” with their conditions and commute times',
  );

  static String get destinations => tr('通勤目的地', 'Commute destinations');
  static String get addDestination => tr('添加目的地', 'Add destination');
  static String get editDestination => tr('修改目的地', 'Edit destination');
  static String get destinationName => tr('名称', 'Name');
  static String get destinationNameHint => tr('公司', 'Office');
  static String get address => tr('地址', 'Address');
  static String get mode => tr('出行方式', 'Travel mode');
  static String get maxMinutes =>
      tr('可接受的单程时长', 'Longest acceptable one-way trip');
  static String get minutes => tr('分钟', 'min');
  static String get daysPerWeek => tr('每周去几天', 'Days per week');
  static String get days => tr('天', 'days');
  static String get noDestinations =>
      tr('还没有通勤目的地', 'No commute destinations yet');
  static String destinationLine(String mode, int? max, int? days) => [
    mode,
    if (max != null) tr('最多 $max 分钟', 'at most $max min'),
    if (days != null) tr('每周 $days 天', '$days days a week'),
  ].join(' · ');

  static String get hardCriteria => tr('硬性条件', 'Must-haves');
  static String get softCriteria => tr('偏好', 'Preference');
  static String get addHard => tr('添加硬性条件', 'Add must-have');
  static String get addSoft => tr('添加偏好', 'Add preference');
  static String get noHard => tr('还没有硬性条件', 'No must-haves yet');
  static String get noSoft => tr('还没有偏好', 'No preferences yet');
  static String get field => tr('针对', 'Field');
  static String get op => tr('比较方式', 'Comparison');
  static String get value => tr('值', 'Value');
  static String weightOf(int w) => tr('权重 $w', 'Weight $w');
  static String get pickAtLeastOne => tr('至少选一项', 'Pick at least one');
}
