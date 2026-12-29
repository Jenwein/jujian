import 'package:jujian_core/jujian_core.dart';

/// 房源库、房源表单和入库流程的界面文字。
abstract final class SLib {
  static String get newListing => tr('新建房源', 'New listing');
  static String get manual => tr('手动填写', 'Fill in by hand');
  static String get manualHint =>
      tr('打开空白的房源表单，知道多少填多少。', 'Open an empty form and fill in what you know.');
  static String get paste => tr('粘贴文字或链接', 'Paste text or a link');
  static String get pasteHint => tr(
    '把平台上的文字或链接贴进来，原文存为来源记录，并显示在表单旁边供对照填写。',
    'Paste text or a link from a platform. It is kept as a source record and shown next to the form for reference.',
  );
  static String get importFile => tr('导入文件', 'Import a file');
  static String get importHint => tr(
    '选择标准交换格式的 JSON 或 CSV 文件，预览后导入。',
    'Choose a JSON or CSV file in the exchange format and preview it before importing.',
  );
  static String get emptyTitle => tr('房源库还是空的', 'No listings yet');

  static String get board => tr('看板', 'Board');
  static String get list => tr('列表', 'List');
  static String get keyword => tr('关键词', 'Keyword');
  static String get allStatuses => tr('全部进度', 'Any progress');
  static String get allTypes => tr('全部出租方式', 'Any rental type');
  static String get allTags => tr('全部标签', 'Any tag');
  static String get priceMin => tr('最低月租', 'Min rent');
  static String get priceMax => tr('最高月租', 'Max rent');
  static String get onlyHardOk => tr('只看满足硬性条件的', 'Must-haves met only');
  static String get clearFilters => tr('清除筛选', 'Clear filters');
  static String get noMatch =>
      tr('没有符合筛选条件的房源', 'No listings match the filters');
  static String rejectedFolded(int n) =>
      tr('淘汰 $n 套，点击展开', '$n rejected, click to show');
  static String get foldRejected => tr('收起', 'Hide');

  static String get colTitle => tr('标题', 'Title');
  static String get colCommunity => tr('小区', 'Community');
  static String get colStatus => tr('进度', 'Progress');
  static String get colMonthly => tr('月均总成本', 'Monthly total');
  static String get colCommute => tr('通勤', 'Commute');
  static String get colHard => tr('硬性条件', 'Must-haves');
  static String get colUnknown => tr('未知项', 'Unknowns');
  static String get colUnknownHint => tr(
    '还不知道的关键信息（月租、押金、面积等要记出处的信息）和风险项各有几项',
    'How many key facts (rent, deposit, area and other sourced details) and risk items are still unknown',
  );
  static String get colAvailability => tr('出租状态', 'Availability');

  static String get noCommunity => tr('小区未知', 'Community unknown');
  static String get costUnknown => tr('成本未知', 'Cost unknown');
  static String get perMonth => tr('/月', '/month');
  static String excludedCount(int n) => tr('不含 $n 项', '$n not included');
  static String keyUnknownCount(int n) =>
      tr('关键信息 $n 项未知', '$n key facts unknown');
  static String riskUnknownCount(int n) => tr('风险 $n 项未知', '$n risks unknown');
  static String unknownBrief(int key, int risk) =>
      tr('关键 $key · 风险 $risk', 'Key $key · Risks $risk');
  static String get noHardCriteria => tr('未设硬性条件', 'No must-haves set');
  static String get hardOk => tr('满足硬性条件', 'Must-haves met');
  static String get hardSoFar => tr('按已知信息满足硬性条件', 'Must-haves met so far');
  static String get hardSoFarHint => tr(
    '已知的费用没有超出，但还有费用未知，补齐后可能不满足。',
    'Known costs are within the limit, but some costs are unknown and may push it over.',
  );
  static String get hardViolated => tr('不满足硬性条件', 'Must-haves not met');
  static String hardViolatedBy(List<String> names) => tr(
    '${names.join('、')}不满足硬性条件',
    'Must-haves not met: ${names.join(', ')}',
  );
  static String get hardUnknown =>
      tr('硬性条件无法判断', 'Must-haves cannot be judged');
  static String hardLine(
    String resident,
    String criterion,
    String verdict,
    String actual,
  ) => tr(
    '$resident：$criterion —— $verdict（实际：$actual）',
    '$resident: $criterion — $verdict (actual: $actual)',
  );
  static String get overLimit => tr('超出可接受时长', 'Over the acceptable time');
  static String get maybeDuplicate => tr('可能重复', 'Possible duplicate');
  static String commuteOf(String name, String minutes) => '$name $minutes';
  static String minutes(int m) => tr('$m 分钟', '$m min');
  static String get commuteUnknown => tr('未知', 'Unknown');
  static String get compareCheck => tr('加入对比', 'Add to compare');
  static String compareSelected(int n) => tr('已选 $n 套', '$n selected');
  static String get goCompare => tr('去对比', 'Compare');
  static String get clearSelection => tr('清空', 'Clear');

  // 表单
  static String get formCreateTitle => tr('新建房源', 'New listing');
  static String get formEditTitle => tr('修改房源', 'Edit listing');
  static String get community => tr('小区', 'Community');
  static String get communityName => tr('小区名称', 'Community name');
  static String get communityDistrict => tr('区县', 'District');
  static String get communityArea => tr('商圈', 'Business area');
  static String get communityAddress => tr('小区地址', 'Community address');
  static String get sourceSide => tr('原文', 'Original text');
  static String get sourceLink => tr('链接', 'Link');
  static String get claimTitle =>
      tr('这次填写的信息出自', 'Where this information comes from');
  static String get claimSelf => tr('自己填写', 'Entered by me');
  static String get claimVerified => tr('已经本人核实', 'I verified it myself');
  static String get claimHint => tr(
    '只对月租、押金等关键信息生效，会记入该信息的出处。',
    'Applies only to key facts such as rent and deposit, and is recorded as their source.',
  );
  static String get titleHint => tr(
    '不填时按小区和户型自动生成',
    'Left blank, it is generated from the community and layout',
  );
  static String get nothingChanged => tr('没有改动', 'Nothing changed');
  static String moreFields(int n) => tr('更多字段（$n 项）', 'More fields ($n)');
  static String get fewerFields => tr('只显示常用字段', 'Common fields only');

  // 粘贴
  static String get pasteTitle => tr('粘贴文字或链接', 'Paste text or a link');
  static String get pasteLabel =>
      tr('平台上的文字、聊天记录或房源链接', 'Platform text, chat messages or a listing link');
  static String get pasteEmpty => tr('请先粘贴内容', 'Paste something first');
  static String get pasteImage => tr('粘贴截图', 'Paste screenshot');
  static String get pasteNoImage =>
      tr('剪贴板里没有图片', 'There is no image on the clipboard');
  static String pasteTooManyImages(int n) =>
      tr('一次最多 $n 张截图', 'At most $n screenshots at a time');
  static String pasteImageCount(int n) =>
      tr('已加入 $n 张截图', '$n screenshots added');
  static String get pasteImageClear => tr('清空', 'Clear');
  static String get pasteAiHint => tr(
    '文字和截图会发给你配置的 AI 服务，整理成草稿后由你核对再保存。',
    'The text and screenshots are sent to the AI service you set up. '
        'You check the resulting draft before it is saved.',
  );
  static String get aiOrganizing =>
      tr('AI 正在整理…', 'The AI is organizing this…');
  static String aiFailed(String why) => tr(
    'AI 没有整理成功，改为手动填写。$why',
    'The AI could not organize this, so fill it in by hand. $why',
  );
  static String aiDraftNotice(int skipped) => skipped == 0
      ? tr(
          '下面是 AI 按原文整理的草稿，请对照原文核对后保存。',
          'This draft was organized by the AI from the original text. '
              'Check it against the original before saving.',
        )
      : tr(
          '下面是 AI 按原文整理的草稿，有 $skipped 处内容没能识别而留空，请对照原文核对后保存。',
          'This draft was organized by the AI from the original text. '
              '$skipped items could not be recognized and were left blank. '
              'Check it against the original before saving.',
        );
  static String get next => tr('下一步', 'Next');

  // 入库确认
  static String get communityConfirmTitle =>
      tr('是同一个小区吗？', 'Is it the same community?');
  static String communityConfirm(String typed, String known, String why) => tr(
    '填写的小区“$typed”与已有的“$known”可能是同一个（$why）。',
    'The community “$typed” may be the same as the existing “$known” ($why).',
  );
  static String get sameCommunity => tr('是同一个', 'Same community');
  static String get differentCommunity =>
      tr('不是，新建小区', 'Different, create a new one');
  static String get duplicateTitle =>
      tr('可能已经有这套房源', 'This home may already be listed');
  static String get duplicateBody => tr(
    '房源库里有可能是同一套的房源。并入后，两边的来源和说法都会保留。',
    'There may already be a listing for this home. Merging keeps the sources and statements from both.',
  );
  static String duplicateLine(String title, String tier, String why) =>
      tr('$title（$tier：$why）', '$title ($tier: $why)');
  static String mergeInto(String title) =>
      tr('并入“$title”', 'Merge into “$title”');
  static String get createAnyway => tr('仍然新建一套', 'Create a new one anyway');
  static String mergedInto(String why) =>
      tr('已并入已有房源（$why）', 'Merged into an existing listing ($why)');

  // 导入
  static String get importTitle => tr('导入预览', 'Import preview');
  static String get importPick => tr('标准交换格式文件', 'Exchange format file');
  static String importCount(int n) => tr('共 $n 套', '$n listings');
  static String get importWillCreate => tr('新建', 'New');
  static String importWillMerge(String title) =>
      tr('并入已有的“$title”', 'Merge into the existing “$title”');
  static String importLikely(String title) => tr(
    '新建；可能与“$title”是同一套，导入后可以在房源上确认',
    'New; may be the same home as “$title”, which you can confirm on the listing after importing',
  );
  static String importCommunityAsk(String known) => tr(
    '小区的叫法与已有的“$known”相近，导入时会问是不是同一个',
    'The community name is close to the existing “$known”; you will be asked whether they are the same',
  );
  static String get importDo => tr('导入', 'Import');
  static String importDone(int created, int merged) => tr(
    '已导入：新建 $created 套，并入已有 $merged 套',
    'Imported: $created new, $merged merged into existing listings',
  );
  static String get importEmpty =>
      tr('文件里没有房源', 'There are no listings in the file');

  // 合并
  static String get mergeTitle => tr('是同一套房源吗？', 'Is it the same home?');
  static String mergeReason(String tier, String why) =>
      tr('判断依据（$tier）：$why', 'Why ($tier): $why');
  static String get mergeKeepHint => tr(
    '合并后保留一套，另一套的来源记录、各方说法、联系人、看房记录和附件都并入其中。合并可以在修改历史里撤销。',
    'Merging keeps one listing and moves the other’s sources, statements, contacts, viewings and attachments into it. You can undo it in the change history.',
  );
  static String mergeKeep(String title) =>
      tr('合并，保留“$title”', 'Merge and keep “$title”');
  static String get notSame => tr('不是同一套', 'Not the same home');
  static String get merged => tr('已合并', 'Merged');
  static String get markedDistinct =>
      tr('已记下，不再提示', 'Noted; you will not be asked again');
}
