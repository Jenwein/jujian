/// 对比页、搜索页的界面文字。
abstract final class SCompare {
  static const pickHint = '选两到五套房源并排比较。可以在这里添加，也可以在房源库里勾选。';
  static const addListing = '添加房源';
  static const noneLeft = '没有可以添加的房源了';
  static const onlyDiff = '只看差异';
  static const field = '项目';
  static const conclusions = '分维度结论';
  static const noRank = '—';
  static String rank(int n) => '第 $n';
  static String forResident(String title, String name) => '$title · $name';
  static const weighted = '按偏好的加权排名（仅供参考）';
  static const sameEverywhere = '这一组没有取值不同的项';
}

abstract final class SSearch {
  static const title = '还没有可用的数据源';
  static const what = '数据源是一段脚本，告诉居见怎样在某个租房平台上搜索房源、读取详情和检查是否还在出租。';
  static const how = '启用数据源之后，可以在这一页按城市和条件搜索，并把看中的候选收藏进房源库。';
  static const now = '现在可以在房源库里手动填写、粘贴文字或导入文件来添加房源。';
  static const goLibrary = '去房源库';
}
