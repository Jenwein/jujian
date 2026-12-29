import 'package:jujian_core/jujian_core.dart';

/// 对比页、搜索页的界面文字。
abstract final class SCompare {
  static String get pickHint => tr(
    '选两到五套房源并排比较。可以在这里添加，也可以在房源库里勾选。',
    'Compare two to five listings side by side. Add them here or tick them in Listings.',
  );
  static String get addListing => tr('添加房源', 'Add listing');
  static String get noneLeft => tr('没有可以添加的房源了', 'No more listings to add');
  static String get onlyDiff => tr('只看差异', 'Differences only');
  static String get field => tr('项目', 'Item');
  static String get conclusions => tr('分维度结论', 'Conclusions by topic');
  static const noRank = '—';
  static String rank(int n) => tr('第 $n', '#$n');
  static String forResident(String title, String name) => '$title · $name';
  static String get weighted =>
      tr('按偏好的加权排名（仅供参考）', 'Weighted ranking by preference (for reference)');
  static String get aiSummary => tr('AI 小结', 'AI summary');
  static String get aiSummaryHint => tr(
    '让 AI 把上面的对比结果写成一段小结。数字和结论都取自对比表，AI 只负责写成文字。',
    'Have the AI write up the comparison above. The numbers and '
        'conclusions come from the table; the AI only puts them into words.',
  );
  static String get aiSummaryMake => tr('生成小结', 'Write summary');
  static String get aiSummaryRedo => tr('重新生成', 'Write again');
  static String get aiSummaryBusy => tr('正在生成…', 'Writing…');
  static String aiSummaryFailed(String why) =>
      tr('没有生成成功。$why', 'The summary could not be written. $why');
  static String get sameEverywhere =>
      tr('这一组没有取值不同的项', 'Nothing differs in this group');
}

abstract final class SSearch {
  static String get title => tr('还没有可用的数据源', 'No data sources yet');
  static String get what => tr(
    '数据源是一段脚本，告诉居见怎样在某个租房平台上搜索房源、读取详情和检查是否还在出租。',
    'A data source is a script that tells Jujian how to search a rental platform, read listing details and check whether a home is still available.',
  );
  static String get how => tr(
    '在设置里导入并启用数据源之后，可以在这一页按城市和条件搜索，并把看中的候选收藏进房源库。',
    'Once a data source is imported and enabled in Settings, you can search here by city and conditions and save candidates to Listings.',
  );
  static String get now => tr(
    '没有数据源时，可以在房源库里手动填写、粘贴文字或导入文件来添加房源。',
    'Without a data source, add listings from the Listings page by hand, by pasting text or by importing a file.',
  );
  static String get goLibrary => tr('去房源库', 'Go to Listings');
  static String get goSettings =>
      tr('去设置里导入数据源', 'Import a data source in Settings');
}
