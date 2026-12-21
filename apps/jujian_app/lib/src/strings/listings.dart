/// 房源库、房源表单和入库流程的界面文字。
abstract final class SLib {
  static const newListing = '新建房源';
  static const manual = '手动填写';
  static const manualHint = '打开空白的房源表单，知道多少填多少。';
  static const paste = '粘贴文字或链接';
  static const pasteHint = '把平台上的文字或链接贴进来，原文存为来源记录，并显示在表单旁边供对照填写。';
  static const importFile = '导入文件';
  static const importHint = '选择标准交换格式的 JSON 或 CSV 文件，预览后导入。';
  static const emptyTitle = '房源库还是空的';

  static const board = '看板';
  static const list = '列表';
  static const keyword = '关键词';
  static const allStatuses = '全部进度';
  static const allTypes = '全部出租方式';
  static const allTags = '全部标签';
  static const priceMin = '最低月租';
  static const priceMax = '最高月租';
  static const onlyHardOk = '只看满足硬性条件的';
  static const clearFilters = '清除筛选';
  static const noMatch = '没有符合筛选条件的房源';
  static String rejectedFolded(int n) => '淘汰 $n 套，点击展开';
  static const foldRejected = '收起';

  static const colTitle = '标题';
  static const colCommunity = '小区';
  static const colStatus = '进度';
  static const colMonthly = '月均总成本';
  static const colCommute = '通勤';
  static const colHard = '硬性条件';
  static const colUnknown = '未知项';
  static const colUnknownHint = '还不知道的关键信息（月租、押金、面积等要记出处的信息）和风险项各有几项';
  static const colAvailability = '出租状态';

  static const noCommunity = '小区未知';
  static const costUnknown = '成本未知';
  static const perMonth = '/月';
  static String excludedCount(int n) => '不含 $n 项';
  static String keyUnknownCount(int n) => '关键信息 $n 项未知';
  static String riskUnknownCount(int n) => '风险 $n 项未知';
  static String unknownBrief(int key, int risk) => '关键 $key · 风险 $risk';
  static const noHardCriteria = '未设硬性条件';
  static const hardOk = '满足硬性条件';
  static const hardSoFar = '按已知信息满足硬性条件';
  static const hardSoFarHint = '已知的费用没有超出，但还有费用未知，补齐后可能不满足。';
  static const hardViolated = '不满足硬性条件';
  static String hardViolatedBy(List<String> names) =>
      '${names.join('、')}不满足硬性条件';
  static const hardUnknown = '硬性条件无法判断';
  static String hardLine(
    String resident,
    String criterion,
    String verdict,
    String actual,
  ) => '$resident：$criterion —— $verdict（实际：$actual）';
  static const overLimit = '超出可接受时长';
  static const maybeDuplicate = '可能重复';
  static String commuteOf(String name, String minutes) => '$name $minutes';
  static String minutes(int m) => '$m 分钟';
  static const commuteUnknown = '未知';
  static const compareCheck = '加入对比';
  static String compareSelected(int n) => '已选 $n 套';
  static const goCompare = '去对比';
  static const clearSelection = '清空';

  // 表单
  static const formCreateTitle = '新建房源';
  static const formEditTitle = '修改房源';
  static const community = '小区';
  static const communityName = '小区名称';
  static const communityDistrict = '区县';
  static const communityArea = '商圈';
  static const communityAddress = '小区地址';
  static const sourceSide = '原文';
  static const sourceLink = '链接';
  static const claimTitle = '这次填写的信息出自';
  static const claimSelf = '自己填写';
  static const claimVerified = '已经本人核实';
  static const claimHint = '只对月租、押金等关键信息生效，会记入该信息的出处。';
  static const titleHint = '不填时按小区和户型自动生成';
  static const nothingChanged = '没有改动';
  static String moreFields(int n) => '更多字段（$n 项）';
  static const fewerFields = '只显示常用字段';

  // 粘贴
  static const pasteTitle = '粘贴文字或链接';
  static const pasteLabel = '平台上的文字、聊天记录或房源链接';
  static const pasteEmpty = '请先粘贴内容';
  static const next = '下一步';

  // 入库确认
  static const communityConfirmTitle = '是同一个小区吗？';
  static String communityConfirm(String typed, String known, String why) =>
      '填写的小区“$typed”与已有的“$known”可能是同一个（$why）。';
  static const sameCommunity = '是同一个';
  static const differentCommunity = '不是，新建小区';
  static const duplicateTitle = '可能已经有这套房源';
  static const duplicateBody = '房源库里有可能是同一套的房源。并入后，两边的来源和说法都会保留。';
  static String duplicateLine(String title, String tier, String why) =>
      '$title（$tier：$why）';
  static String mergeInto(String title) => '并入“$title”';
  static const createAnyway = '仍然新建一套';
  static String mergedInto(String why) => '已并入已有房源（$why）';

  // 导入
  static const importTitle = '导入预览';
  static const importPick = '标准交换格式文件';
  static String importCount(int n) => '共 $n 套';
  static const importWillCreate = '新建';
  static String importWillMerge(String title) => '并入已有的“$title”';
  static String importLikely(String title) => '新建；可能与“$title”是同一套，导入后可以在房源上确认';
  static String importCommunityAsk(String known) =>
      '小区的叫法与已有的“$known”相近，导入时会问是不是同一个';
  static const importDo = '导入';
  static String importDone(int created, int merged) =>
      '已导入：新建 $created 套，并入已有 $merged 套';
  static const importEmpty = '文件里没有房源';

  // 合并
  static const mergeTitle = '是同一套房源吗？';
  static String mergeReason(String tier, String why) => '判断依据（$tier）：$why';
  static const mergeKeepHint =
      '合并后保留一套，另一套的来源记录、各方说法、联系人、看房记录和附件都并入其中。合并可以在修改历史里撤销。';
  static String mergeKeep(String title) => '合并，保留“$title”';
  static const notSame = '不是同一套';
  static const merged = '已合并';
  static const markedDistinct = '已记下，不再提示';
}
