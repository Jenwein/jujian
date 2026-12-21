/// 设置页的界面文字。
abstract final class SSettings {
  static const appearance = '外观';
  static const theme = '主题';
  static const themeSystem = '跟随系统';
  static const themeLight = '浅色';
  static const themeDark = '深色';
  static const font = '界面字体';
  static const fontSystem = '跟随系统';
  static const fontPick = '选择字体';
  static const fontSearch = '搜索字体名称';
  static const fontLoading = '正在读取系统里的字体…';
  static const fontNone = '没有读到系统里的字体，只能跟随系统';
  static const fontNoMatch = '没有名称相符的字体';
  static const fontSample = '居见 租房工作台 Aa 123';
  static const textSize = '文字大小';
  static const textSizes = <(double, String)>[
    (0.9, '小'),
    (1.0, '标准'),
    (1.15, '大'),
    (1.3, '特大'),
  ];

  static const mcp = 'MCP';
  static const mcpHint = '开启后，本机上的 AI 客户端可以读取和修改居见里的房源。服务只在本机监听，访问需要令牌。';
  static const mcpEnable = '开启 MCP 服务';
  static const mcpRunning = '运行中';
  static const mcpStopped = '未开启';
  static String mcpFailed(int port, String why) =>
      '没有启动成功：端口 $port 用不了，可能被其他程序占用或被系统保留，换一个端口再试。（$why）';
  static const mcpNoSecretStore =
      '没有启动：这台电脑没有可用的系统密钥环，访问令牌没有地方保存。装好并登录密钥环服务（例如 gnome-keyring）后再开启。';
  static const port = '端口';
  static const portInvalid = '端口是 1024 到 65535 之间的数字';
  static const apply = '应用';
  static const token = '访问令牌';
  static const tokenNone = '开启服务时自动生成';
  static const tokenShow = '显示';
  static const tokenHide = '隐藏';
  static const tokenReset = '重置令牌';
  static const tokenResetConfirm = '重置后，已经配置好的 AI 客户端要换成新令牌才能继续连接。';
  static const connect = '连接说明';
  static const connectHttp = '支持网络连接（Streamable HTTP）的客户端，填这个地址，并带上请求头：';
  static const connectStdio = '只支持本地命令的客户端，用居见自带的转接程序，配置如下：';
  static const connectNeedOn = '开启服务后显示连接说明。';
  static const copyConfig = '复制配置';
  static String authHeader(String token) => 'Authorization: Bearer $token';

  static const data = '数据';
  static const dataDir = '数据目录';
  static const openDir = '打开';
  static const exportAll = '导出全部数据';
  static const exportAllHint = '把全部项目、房源、修改历史和附件打包成一个 zip 文件。';
  static const exportDone = '已导出';
  static const importBackup = '导入备份';
  static const importHint = '用备份文件替换当前的全部数据。';
  static const importConfirmTitle = '导入备份';
  static String importConfirm(String autoBackup) =>
      '导入后，当前的全部数据会被备份里的内容替换。替换前会自动把当前数据保存到：\n$autoBackup';
  static const importDo = '替换并导入';
  static const importDone = '已导入备份';
  static const backupType = '居见备份';
  static const exchange = '导出当前项目的房源';
  static const exchangeHint = '标准交换格式，可以再导入居见，也可以用表格软件打开 CSV。';
  static const exportJson = '导出 JSON';
  static const exportCsv = '导出 CSV';
  static const noProject = '还没有找房项目';
  static const backupName = 'jujian-backup';
  static const exchangeName = 'jujian-listings';
}
