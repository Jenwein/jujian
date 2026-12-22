import 'package:jujian_core/jujian_core.dart';

/// 各页面共用的界面文字。
abstract final class S {
  static String get moreActions => tr('更多操作', 'More actions');
  static String get appName => tr('居见', 'Jujian');
  static String get appTagline =>
      tr('个人的租房工作台', 'Your personal rental workbench');

  static String get navNeeds => tr('需求', 'Needs');
  static String get navLibrary => tr('房源库', 'Listings');
  static String get navCompare => tr('对比', 'Compare');
  static String get navSearch => tr('搜索', 'Search');
  static String get navHistory => tr('修改历史', 'Change history');
  static String get navSettings => tr('设置', 'Settings');
  static String get switchProject => tr('切换项目', 'Switch project');
  static String get newProject => tr('新建项目', 'New project');
  static String get projectClosedMark => tr('（已结束）', ' (closed)');

  static String get save => tr('保存', 'Save');
  static String get cancel => tr('取消', 'Cancel');
  static String get confirm => tr('确定', 'OK');
  static String get delete => tr('删除', 'Delete');
  static String get edit => tr('编辑', 'Edit');
  static String get add => tr('添加', 'Add');
  static String get close => tr('关闭', 'Close');
  static String get copy => tr('复制', 'Copy');
  static String get copied => tr('已复制', 'Copied');
  static String get undo => tr('撤销', 'Undo');
  static String get back => tr('返回', 'Back');
  static String get open => tr('打开', 'Open');
  static String get unknown => tr('未知', 'Unknown');
  static String get none => tr('无', 'None');
  static String get yes => tr('是', 'Yes');
  static String get no => tr('否', 'No');
  static String get notSet => tr('未填写', 'Not filled in');
  static String get yuan => tr('元', 'CNY');
  static String get optional => tr('选填', 'Optional');

  static String get invalidNumber => tr('请填数字', 'Enter a number');
  static String get invalidMoney =>
      tr('请填金额，例如 6500 或 6500.5', 'Enter an amount, such as 6500 or 6500.5');
  static String get invalidDate =>
      tr('日期格式为 2027-01-10', 'Use the date format 2027-01-10');
  static String get required => tr('这一项必须填写', 'This is required');
  static String get pickDate => tr('选择日期', 'Pick a date');
  static String get stillUnknown => tr('还不知道', 'Not known yet');
  static String get confirmedNone => tr('确认没有', 'Confirmed none');

  static String get payCycleOther => tr('其他', 'Other');
  static String get payCycleMonths => tr('每次付几个月', 'Months per payment');

  static String get tagsHint => tr('近地铁、安静', 'near metro, quiet');
  static const dateHint = '2027-01-10';

  static String get otherItemName => tr('名称', 'Name');
  static String get otherItemAmount => tr('金额（元）', 'Amount (CNY)');
  static String get otherItemAdd => tr('添加一项费用', 'Add a fee');

  static String failed(Object error) =>
      tr('没有成功：$error', 'That did not work: $error');
  static String deleteConfirm(String what) => tr(
    '确定删除$what吗？删除后可以在修改历史里撤销。',
    'Delete $what? You can undo this in the change history.',
  );
}
