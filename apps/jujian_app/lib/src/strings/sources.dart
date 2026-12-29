import 'package:jujian_core/jujian_core.dart';

/// 数据源管理和搜索页的界面文字。
abstract final class SSrc {
  // ---- 设置页的数据源 ----
  static String get section => tr('数据源', 'Data sources');
  static String get sectionHint => tr(
    '数据源是一段脚本，让居见能搜索和读取某个平台的房源。脚本来自你自己导入的文件或网址。',
    'A data source is a script that lets Jujian search and read listings on a platform. Scripts come from files or links you import yourself.',
  );
  static String get none => tr('还没有导入数据源', 'No data sources imported yet');
  static String get importFile => tr('从文件导入', 'Import from file');
  static String get importUrl => tr('从网址导入', 'Import from link');
  static String get importUrlTitle =>
      tr('从网址导入数据源', 'Import a data source from a link');
  static String get importUrlLabel => tr('脚本的网址', 'Link to the script');
  static String get scriptType => tr('数据源脚本', 'Data source script');
  static String get downloading => tr('正在下载…', 'Downloading…');
  static String rejected(String reasons) =>
      tr('这份脚本不能导入：$reasons', 'This script cannot be imported: $reasons');
  static String get notText => tr(
    '这个文件读不了，数据源脚本要是 UTF-8 编码的文本',
    'This file cannot be read; a data source script must be UTF-8 text',
  );

  static String get previewNew => tr('导入数据源', 'Import data source');
  static String get previewUpdate => tr('更新数据源', 'Update data source');
  static String get previewSame =>
      tr('重新导入数据源', 'Import the data source again');
  static String get previewOlder =>
      tr('换成旧版本', 'Replace with an older version');
  static String get fieldName => tr('名称', 'Name');
  static String get fieldId => tr('标识', 'ID');
  static String get fieldAuthor => tr('作者', 'Author');
  static String get fieldVersion => tr('版本', 'Version');
  static String versionChange(String from, String to) => '$from → $to';
  static String get fieldCities => tr('覆盖城市', 'Cities');
  static String get allCities => tr('不限', 'Any');
  static String get fieldDomains => tr('会访问的域名', 'Domains it will access');
  static String get fieldLogin => tr('登录', 'Sign-in');
  static String loginNeed(String code) => switch (code) {
    'required' => tr('必须登录', 'Required'),
    'optional' => tr('可选', 'Optional'),
    _ => tr('不需要', 'Not needed'),
  };
  static String get fieldOrigin => tr('导入自', 'Imported from');
  static String get fieldDescription => tr('简介', 'About');
  static String domainsAdded(String list) =>
      tr('新增域名：$list', 'New domains: $list');
  static String domainsRemoved(String list) =>
      tr('不再访问：$list', 'No longer accessed: $list');
  static String get trustNote => tr(
    '脚本只能访问上面列出的域名，不能读写你电脑上的文件，也看不到房源库。请只导入来源可靠的脚本。',
    'The script can only reach the domains listed above. It cannot read or write files on your computer or see your listings. Import scripts only from sources you trust.',
  );
  static String get doImport => tr('导入并启用', 'Import and enable');
  static String get doUpdate => tr('更新', 'Update');
  static String imported(String name) => tr('已导入“$name”', 'Imported “$name”');
  static String updated(String name, String version) =>
      tr('“$name”已更新到 $version', '“$name” updated to $version');

  static String get enabled => tr('启用', 'Enabled');
  static String get login => tr('登录', 'Sign in');
  static String get logout => tr('退出登录', 'Sign out');
  static String loggedInAs(String? account) => account == null
      ? tr('已登录', 'Signed in')
      : tr('已登录：$account', 'Signed in as $account');
  static String get notLoggedIn => tr('未登录', 'Not signed in');
  static String get loggedOut => tr('已退出登录', 'Signed out');
  static String get loginCancelled => tr('没有完成登录', 'Sign-in was not completed');
  static String get loginDone => tr('登录成功', 'Signed in');
  static String get noLoginFunction => tr(
    '这个数据源没有提供登录的办法',
    'This data source does not provide a way to sign in',
  );
  static String get checkUpdate => tr('检查更新', 'Check for updates');
  static String get upToDate => tr('已经是最新版本', 'Already up to date');
  static String get noUpdateUrl => tr(
    '这个数据源没有提供更新地址，要更新时请重新导入',
    'This data source has no update link; import it again to update',
  );
  static String get clearStorage => tr('清除存储', 'Clear storage');
  static String get storageCleared => tr('已清除存储', 'Storage cleared');
  static String get remove => tr('删除', 'Delete');
  static String get removeTitle => tr('删除数据源', 'Delete data source');
  static String removeConfirm(String name) => tr(
    '删除“$name”，连同它的登录状态和存储。已经收藏的房源不受影响。',
    'Delete “$name” together with its sign-in state and storage. Listings you have saved are not affected.',
  );
  static String get more => tr('更多操作', 'More');
  static String get details => tr('说明信息', 'Details');

  // ---- 搜索页 ----
  static String get source => tr('数据源', 'Data source');
  static String get city => tr('城市', 'City');
  static String get cityHelp => tr('按名称或拼音搜索', 'Search by name or pinyin');
  static String get search => tr('搜索', 'Search');
  static String get searching => tr('正在搜索…', 'Searching…');
  static String get loadingFilters =>
      tr('正在读取搜索条件…', 'Loading search options…');
  static String get pickCity => tr('先选一个城市', 'Choose a city first');
  static String cityNotCovered(String source, String city) =>
      tr('“$source”不覆盖$city', '“$source” does not cover $city');
  static String get sort => tr('排序', 'Sort');
  static String sortName(String code) => switch (code) {
    'rent_asc' => tr('租金从低到高', 'Rent: low to high'),
    'rent_desc' => tr('租金从高到低', 'Rent: high to low'),
    'newest' => tr('最新发布', 'Newest'),
    _ => tr('默认', 'Default'),
  };
  static String filterName(String key) => switch (key) {
    'keyword' => tr('关键词', 'Keyword'),
    'district' => tr('区县', 'District'),
    'business_area' => tr('商圈', 'Area'),
    'subway' => tr('地铁', 'Subway'),
    'rent' => tr('月租', 'Monthly rent'),
    'rental_type' => tr('出租方式', 'Rental type'),
    'bedrooms' => tr('居室', 'Bedrooms'),
    'area' => tr('面积', 'Size'),
    'orientation' => tr('朝向', 'Facing'),
    'landlord_type' => tr('出租方', 'Landlord'),
    _ => key,
  };
  static String rangeUnit(String key) =>
      key == 'rent' ? tr('元', 'yuan') : tr('平方米', 'm²');
  static String get min => tr('最低', 'Min');
  static String get max => tr('最高', 'Max');
  static String get any => tr('不限', 'Any');
  static String bedrooms(Object n) => tr('$n 室', '$n bed');
  static String picked(int n) => tr('已选 $n 项', '$n selected');
  static String get clearFilters => tr('清空条件', 'Clear');
  static String get noResults => tr('没有找到符合条件的房源', 'No listings match');
  static String get startHint => tr(
    '选好条件后点“搜索”。结果是临时的候选，收藏之后才进入房源库。',
    'Choose your conditions and press Search. Results are temporary candidates; they join Listings only when you save them.',
  );
  static String total(int n) => tr('共 $n 套', '$n listings');
  static String shown(int n) => tr('已显示 $n 套', '$n shown');
  static String get loadMore => tr('加载更多', 'Load more');
  static String get save => tr('收藏', 'Save');
  static String get saving => tr('正在读取详情…', 'Loading details…');
  static String get saved => tr('已收藏', 'Saved');
  static String savedDone(String title) => tr('已收藏“$title”', 'Saved “$title”');
  static String get openSaved => tr('在房源库里打开', 'Open in Listings');
  static String get openLink => tr('打开原始链接', 'Open original link');
  static String get detail => tr('详情', 'Details');
  static String get candidateTitle => tr('候选详情', 'Candidate');
  static String from(String source) => tr('来自 $source', 'From $source');
  static String get rentUnknown => tr('租金未知', 'Rent unknown');
  static String rent(String yuan) => tr('$yuan 元/月', '¥$yuan / month');
  static String get community => tr('小区', 'Community');
  static String get imagesLabel => tr('图片', 'Photos');
  static String get publisher => tr('发布者', 'Posted by');
  static String get description => tr('平台上的描述', 'Description on the platform');
  static String get dropped => tr('没能识别的内容', 'Content that could not be read');
  static String images(int n) => tr('$n 张图片', '$n photos');
  static String get noProject => tr(
    '先在“需求”页新建一个找房项目，再来搜索',
    'Create a search project on the Needs page first',
  );
  static String get retry => tr('重试', 'Retry');

  // ---- 粘贴链接、检查是否在租 ----
  static String get resolving =>
      tr('正在用数据源解析链接…', 'Reading the link with a data source…');
  static String resolveFailed(String reason) => tr(
    '数据源没能解析这条链接（$reason），改为手动填写',
    'The data source could not read this link ($reason); fill it in by hand',
  );
  static String get resolveNothing => tr(
    '数据源不认识这条链接，改为手动填写',
    'The data source does not recognise this link; fill it in by hand',
  );
  static String checkWith(String source) =>
      tr('向“$source”检查', 'Check with “$source”');
  static String get checking => tr('正在检查是否还在出租…', 'Checking availability…');
  static String checked(String state) =>
      tr('数据源的结果：$state', 'The data source says: $state');
  static String get checkUnknown => tr(
    '数据源没法确定这套房源是否还在出租',
    'The data source cannot tell whether this home is still available',
  );

  // ---- 调试面板 ----
  static String get debugOpen => tr('调试面板', 'Debug panel');
  static String get debugTitle => tr('数据源调试面板', 'Data source debug panel');
  static String debugHint(int limit) => tr(
    '居见每次调用数据源都记在这里，新的在前，至多保留最近 $limit 次，关闭应用后清空。',
    'Every call to a data source is recorded here, newest first. '
        'The last $limit calls are kept until the app closes.',
  );
  static String get debugEmpty =>
      tr('还没有调用过数据源', 'No data source has been called yet');
  static String get debugClear => tr('清空', 'Clear');
  static String get debugStarted => tr('开始', 'Started');
  static String debugDuration(int ms) => ms < 1000
      ? tr('$ms 毫秒', '$ms ms')
      : tr(
          '${(ms / 1000).toStringAsFixed(1)} 秒',
          '${(ms / 1000).toStringAsFixed(1)} s',
        );
  static String get debugArgs => tr('参数', 'Arguments');
  static String get debugError => tr('错误', 'Error');
  static String get debugRequests => tr('网络请求', 'Network requests');
  static String get debugDropped => tr('被丢弃的字段', 'Dropped fields');
  static String get debugLogs => tr('日志', 'Log');
  static String debugBytes(int n) => tr('$n 字节', '$n bytes');
  static String debugRequestCount(int n) => tr('$n 个请求', '$n requests');
  static String debugLogCount(int n) => tr('$n 行日志', '$n log lines');
  static String debugDroppedCount(int n) =>
      tr('丢弃 $n 个字段', '$n fields dropped');

  // ---- 内置浏览器 ----
  static String loginWindow(String host) => tr('登录 $host', 'Sign in to $host');
  static String verifyWindow(String host) => tr(
    '完成 $host 的验证后关掉这个窗口',
    'Finish the check on $host, then close this window',
  );
  static String get backgroundWindow => tr('居见后台页面', 'Jujian background page');
  static String get browserMissing => tr(
    '这台电脑上没有内置浏览器要用的系统组件（Windows 上是 WebView2 运行时）',
    'The system component the built-in browser needs is missing (the WebView2 Runtime on Windows)',
  );
  static String browserFailed(String reason) =>
      tr('内置浏览器打不开：$reason', 'The built-in browser could not open: $reason');
  static String browserDomain(String host) => tr(
    '$host 不在数据源声明的域名里',
    '$host is not among the domains the data source declares',
  );
  static String get browserPattern =>
      tr('登录成功的网址条件写得不对', 'The sign-in success URL pattern is not valid');
  static String browserTimeout(int seconds) =>
      tr('页面 $seconds 秒内没有结果', 'The page gave no result within $seconds s');
  static String browserWaitFor(String selector, int seconds) => tr(
    '等了 $seconds 秒，页面里没有出现 $selector',
    '$selector did not appear on the page within $seconds s',
  );
  static String browserScript(String reason) =>
      tr('页面里的代码出错：$reason', 'Code in the page failed: $reason');
  static String get browserClosed =>
      tr('后台页面被关掉了', 'The background page was closed');

  /// 数据源调用失败时给用户看的话。
  static String failure(String code, String message) => switch (code) {
    'NEED_LOGIN' => tr('需要先登录这个数据源', 'Sign in to this data source first'),
    'NEED_VERIFICATION' => tr(
      '平台要求完成人机验证',
      'The platform asks for a human verification',
    ),
    'RATE_LIMITED' => tr('请求太频繁，请稍后再试', 'Too many requests; try again later'),
    'NOT_FOUND' => tr('这套房源已经不在了', 'This listing is gone'),
    'PARSE_ERROR' => tr(
      '平台返回的内容读不懂，数据源可能需要更新',
      'The platform’s response could not be read; the data source may need an update',
    ),
    'NETWORK' => tr('网络出错：$message', 'Network error: $message'),
    'TIMEOUT' => tr('等了太久没有结果：$message', 'It took too long: $message'),
    'UNSUPPORTED' => message,
    _ => tr('数据源出错了：$message', 'The data source failed: $message'),
  };
}
