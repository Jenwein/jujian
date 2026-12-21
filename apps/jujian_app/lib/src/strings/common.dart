/// 各页面共用的界面文字。
abstract final class S {
  static const moreActions = '更多操作';
  static const appName = '居见';
  static const appTagline = '个人的租房工作台';

  static const navNeeds = '需求';
  static const navLibrary = '房源库';
  static const navCompare = '对比';
  static const navSearch = '搜索';
  static const navSettings = '设置';
  static const switchProject = '切换项目';
  static const newProject = '新建项目';
  static const projectClosedMark = '（已结束）';

  static const save = '保存';
  static const cancel = '取消';
  static const confirm = '确定';
  static const delete = '删除';
  static const edit = '编辑';
  static const add = '添加';
  static const close = '关闭';
  static const copy = '复制';
  static const copied = '已复制';
  static const undo = '撤销';
  static const back = '返回';
  static const open = '打开';
  static const unknown = '未知';
  static const none = '无';
  static const yes = '是';
  static const no = '否';
  static const notSet = '未填写';
  static const yuan = '元';
  static const optional = '选填';

  static const invalidNumber = '请填数字';
  static const invalidMoney = '请填金额，例如 6500 或 6500.5';
  static const invalidDate = '日期格式为 2027-01-10';
  static const required = '这一项必须填写';
  static const pickDate = '选择日期';
  static const stillUnknown = '还不知道';
  static const confirmedNone = '确认没有';

  static const payCycleOther = '其他';
  static const payCycleMonths = '每次付几个月';

  static const tagsHint = '近地铁、安静';
  static const dateHint = '2027-01-10';

  static const otherItemName = '名称';
  static const otherItemAmount = '金额（元）';
  static const otherItemAdd = '添加一项费用';

  static String failed(Object error) => '没有成功：$error';
  static String deleteConfirm(String what) => '确定删除$what吗？删除后可以在修改历史里撤销。';
}
