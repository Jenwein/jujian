import 'package:jujian_core/jujian_core.dart';

/// 设置页的界面文字。
abstract final class SSettings {
  static String get appearance => tr('外观', 'Appearance');
  static String get theme => tr('深浅', 'Light or dark');
  static String get themeSystem => tr('跟随系统', 'Follow system');
  static String get themeLight => tr('浅色', 'Light');
  static String get themeDark => tr('深色', 'Dark');
  static String themeNow({required bool dark}) => dark
      ? tr('系统现在是深色，界面跟着系统变', 'The system is dark now; Jujian follows it')
      : tr('系统现在是浅色，界面跟着系统变', 'The system is light now; Jujian follows it');
  static String get palette => tr('配色', 'Colours');
  static String paletteName(String code) => switch (code) {
    'pine' => tr('松绿', 'Pine'),
    'lake' => tr('湖蓝', 'Lake'),
    'clay' => tr('陶土', 'Clay'),
    'wisteria' => tr('藤紫', 'Wisteria'),
    _ => tr('石墨', 'Graphite'),
  };
  static String get language => tr('界面语言', 'Language');

  /// 语言的名称用它自己的文字写，不随界面语言变化。
  static const languageZh = '简体中文';
  static const languageEn = 'English';
  static String get font => tr('界面字体', 'Font');
  static String get fontSystem => tr('跟随系统', 'Follow system');
  static String get fontPick => tr('选择字体', 'Choose font');
  static String get fontSearch => tr('搜索字体名称', 'Search fonts');
  static String get fontLoading => tr('正在读取系统里的字体…', 'Reading system fonts…');
  static String get fontNone => tr(
    '没有读到系统里的字体，只能跟随系统',
    'No system fonts were found; the system default is used',
  );
  static String get fontNoMatch => tr('没有名称相符的字体', 'No fonts match');
  static String get fontSample =>
      tr('居见 租房工作台 Aa 123', 'Jujian rental workbench Aa 123');
  static String get textSize => tr('文字大小', 'Text size');
  static List<(double, String)> get textSizes => <(double, String)>[
    (0.9, tr('小', 'Small')),
    (1.0, tr('标准', 'Standard')),
    (1.15, tr('大', 'Large')),
    (1.3, tr('特大', 'Extra large')),
  ];

  static const ai = 'AI';
  static String get aiHint => tr(
    '填好之后，居见可以把粘贴的文字或截图整理成房源草稿、按房源的情况整理要问的问题、给对比写小结。内容会发给你填的 AI 服务。',
    'Once this is set up, Jujian can turn pasted text or screenshots into '
        'a listing draft, tailor the questions to ask, and write a summary '
        'of a comparison. The content is sent to the AI service you enter.',
  );
  static String get aiProvider => tr('服务商', 'Provider');
  static String get aiProviderOpenAi =>
      tr('OpenAI 兼容接口', 'OpenAI-compatible API');
  static String get aiBaseUrl => tr('地址', 'Address');
  static String get aiBaseUrlHint =>
      tr('例如 https://api.deepseek.com', 'For example https://api.deepseek.com');
  static String get aiModel => tr('模型', 'Model');
  static String get aiModelHint =>
      tr('例如 deepseek-chat', 'For example deepseek-chat');
  static String get aiKey => tr('密钥', 'Key');
  static String get aiKeyKeep =>
      tr('已保存；要更换时填新的', 'Saved. Enter a new one to replace it');
  static String get aiOn => tr('已配置', 'Set up');
  static String get aiOff => tr('未配置', 'Not set up');
  static String get aiSave => tr('保存', 'Save');
  static String get aiTest => tr('测试', 'Test');
  static String get aiTesting => tr('正在测试…', 'Testing…');
  static String get aiTestOk => tr('可以使用', 'It works');
  static String get aiClear => tr('清除密钥', 'Remove key');
  static String get aiNeedAll =>
      tr('地址、模型和密钥都要填', 'The address, model and key are all required');
  static String get aiNoSecretStore => tr(
    '这台电脑没有可用的系统密钥环，密钥没有地方保存。装好并登录密钥环服务（例如 gnome-keyring）后再填。',
    'This computer has no system keyring, so the key cannot be stored. '
        'Install and unlock a keyring service (such as gnome-keyring), '
        'then enter the key.',
  );

  static String get map => tr('地图', 'Map');
  static String get mapHint => tr(
    '填入高德开放平台“Web 服务”类型的密钥后，居见自动把地址解析成坐标，算出每位居住者的通勤时长、最近的地铁站和步行时间，并补上小区的地址、区县和商圈。',
    'With an Amap “Web Service” key, Jujian turns addresses into '
        'coordinates, works out each resident’s commute time, the '
        'nearest subway station and the walk to it, and fills in each '
        'community’s address, district and business area.',
  );
  static String get mapKey => tr('高德密钥', 'Amap key');
  static String get mapOn => tr('已配置', 'Set up');
  static String get mapOff => tr('未配置', 'Not set up');
  static String get mapRunning => tr('正在计算…', 'Calculating…');
  static String get mapSave => tr('保存', 'Save');
  static String get mapClear => tr('清除密钥', 'Remove key');
  static String get mapRetry => tr('重试', 'Try again');
  static String get mapNoSecretStore => tr(
    '这台电脑没有可用的系统密钥环，密钥没有地方保存。装好并登录密钥环服务（例如 gnome-keyring）后再填。',
    'This computer has no system keyring, so the key cannot be stored. '
        'Install and unlock a keyring service (such as gnome-keyring), '
        'then enter the key.',
  );
  static String mapNotes(int n) =>
      tr('有 $n 项没有算出来：', '$n items could not be worked out:');

  static const mcp = 'MCP';
  static String get mcpHint => tr(
    '开启后，本机上的 AI 客户端可以读取和修改居见里的房源。服务只在本机监听，访问需要令牌。',
    'When this is on, AI clients on this computer can read and change listings in Jujian. The service only listens locally and requires a token.',
  );
  static String get mcpEnable => tr('开启 MCP 服务', 'Turn on the MCP service');
  static String get mcpRunning => tr('运行中', 'Running');
  static String get mcpStopped => tr('未开启', 'Off');
  static String mcpFailed(int port, String why) => tr(
    '没有启动成功：端口 $port 用不了，可能被其他程序占用或被系统保留，换一个端口再试。（$why）',
    'It did not start: port $port is unavailable. Another program may be using it, or the system reserves it. Try another port. ($why)',
  );
  static String get mcpNoSecretStore => tr(
    '没有启动：这台电脑没有可用的系统密钥环，访问令牌没有地方保存。装好并登录密钥环服务（例如 gnome-keyring）后再开启。',
    'It did not start: this computer has no system keyring, so the access token cannot be stored. Install and unlock a keyring service (such as gnome-keyring), then turn it on.',
  );
  static String get port => tr('端口', 'Port');
  static String get portInvalid => tr(
    '端口是 1024 到 65535 之间的数字',
    'The port must be a number from 1024 to 65535',
  );
  static String get apply => tr('应用', 'Apply');
  static String get token => tr('访问令牌', 'Access token');
  static String get tokenNone =>
      tr('开启服务时自动生成', 'Generated when the service is turned on');
  static String get tokenShow => tr('显示', 'Show');
  static String get tokenHide => tr('隐藏', 'Hide');
  static String get tokenReset => tr('重置令牌', 'Reset token');
  static String get tokenResetConfirm => tr(
    '重置后，已经配置好的 AI 客户端要换成新令牌才能继续连接。',
    'AI clients that are already set up will need the new token to keep connecting.',
  );
  static String get connect => tr('连接说明', 'How to connect');
  static String get connectHttp => tr(
    '支持网络连接（Streamable HTTP）的客户端，填这个地址，并带上请求头：',
    'For clients that support network connections (Streamable HTTP), use this address with this request header:',
  );
  static String get connectStdio => tr(
    '只支持本地命令的客户端，用居见自带的转接程序，配置如下：',
    'For clients that only support local commands, use the bridge program that ships with Jujian:',
  );
  static String get connectNeedOn =>
      tr('开启服务后显示连接说明。', 'Turn the service on to see how to connect.');
  static String get copyConfig => tr('复制配置', 'Copy configuration');
  static String authHeader(String token) => 'Authorization: Bearer $token';

  static String get data => tr('数据', 'Data');
  static String get dataDir => tr('数据目录', 'Data folder');
  static String get openDir => tr('打开', 'Open');
  static String get exportAll => tr('导出全部数据', 'Export all data');
  static String get exportAllHint => tr(
    '把全部项目、房源、修改历史和附件打包成一个 zip 文件。',
    'Pack all projects, listings, change history and attachments into one zip file.',
  );
  static String get exportDone => tr('已导出', 'Exported');
  static String get importBackup => tr('导入备份', 'Import backup');
  static String get importHint =>
      tr('用备份文件替换当前的全部数据。', 'Replace all current data with a backup file.');
  static String get importConfirmTitle => tr('导入备份', 'Import backup');
  static String importConfirm(String autoBackup) => tr(
    '导入后，当前的全部数据会被备份里的内容替换。替换前会自动把当前数据保存到：\n$autoBackup',
    'All current data will be replaced with the backup. Your current data is saved first to:\n$autoBackup',
  );
  static String get importDo => tr('替换并导入', 'Replace and import');
  static String get importDone => tr('已导入备份', 'Backup imported');
  static String get backupType => tr('居见备份', 'Jujian backup');
  static String get exchange =>
      tr('导出当前项目的房源', 'Export listings in this project');
  static String get exchangeHint => tr(
    '标准交换格式，可以再导入居见，也可以用表格软件打开 CSV。',
    'Exchange format: import it into Jujian again, or open the CSV in a spreadsheet.',
  );
  static String get exportJson => tr('导出 JSON', 'Export JSON');
  static String get exportCsv => tr('导出 CSV', 'Export CSV');
  static String get noProject => tr('还没有找房项目', 'No projects yet');
  static const backupName = 'jujian-backup';
  static const exchangeName = 'jujian-listings';
}
