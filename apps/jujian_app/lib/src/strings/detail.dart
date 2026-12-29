import 'package:jujian_core/jujian_core.dart';

/// 房源详情页的界面文字。
abstract final class SDetail {
  static String get availability => tr('是否在租', 'Availability');
  static String availabilityChecked(String date, String label) =>
      tr('$label（$date 确认）', '$label (confirmed $date)');
  static String availabilityCheckedOn(String date) =>
      tr('$date 确认', 'Confirmed $date');
  static String get notFound => tr(
    '找不到这套房源，可能已经被删除或合并',
    'This listing could not be found. It may have been deleted or merged.',
  );
  static String get backToLibrary => tr('回到房源库', 'Back to Listings');
  static String get questions => tr('要问的问题', 'Questions to ask');
  static String get noQuestions => tr('没有需要问的问题了', 'Nothing left to ask');
  static String get copyAll => tr('全部复制', 'Copy all');
  static String get deleteListing => tr('删除房源', 'Delete listing');
  static String get listingWord => tr('这套房源', 'this listing');
  static String get rejectTitle => tr('淘汰这套房源', 'Reject this listing');
  static String get rejectReason => tr('淘汰原因', 'Reason for rejecting');
  static String rejectedBecause(String reason) =>
      tr('淘汰原因：$reason', 'Rejected because: $reason');
  static String duplicateHint(String title, String tier, String why) => tr(
    '可能与“$title”是同一套（$tier：$why）',
    'May be the same home as “$title” ($tier: $why)',
  );
  static String get review => tr('查看并处理', 'Review');

  static String get overview => tr('概览', 'Overview');
  static String get house => tr('房屋', 'Home');
  static String get lease => tr('租赁条款', 'Lease terms');
  static String get reviewNotes => tr('备注和标签', 'Notes and tags');
  static String get status => tr('进度', 'Progress');

  static String get markVerified => tr('本人核实', 'Verified by me');
  static String get markStated => tr('他人说法', 'Stated by others');
  static String get markAi => tr('AI 录入', 'Added by AI');
  static String get conflict => tr('说法不一致', 'Conflicting');
  static String claimsTitle(String field) =>
      tr('“$field”的全部说法', 'Everything said about “$field”');
  static String get claimCurrent => tr('当前采用', 'In use');
  static String get claimVerifiedSwitch => tr('本人核实', 'Verified by me');
  static String get claimBySelf => tr('自己填写', 'Entered by me');
  static String claimBy(String who) => tr('$who 说的', 'Said by $who');
  static String get noClaims => tr('还没有记录出处', 'No sources recorded yet');

  static String get community => tr('小区', 'Community');
  static String get communityEdit => tr('小区信息', 'Community details');
  static String get communityPick => tr('对应的小区', 'Community');
  static String get communityNone => tr('未知', 'Unknown');
  static String get communityNew => tr('新建小区…', 'New community…');
  static String get communityName => tr('名称', 'Name');
  static String get district => tr('区县', 'District');
  static String get businessArea => tr('商圈', 'Business area');
  static String get address => tr('地址', 'Address');
  static String get buildYear => tr('建成年份', 'Year built');
  static String get propertyCompany => tr('物业公司', 'Property company');
  static String get heating => tr('供暖方式', 'Heating');
  static String get userRating =>
      tr('我对小区环境的评分（1 到 5）', 'My neighbourhood rating (1 to 5)');
  static String get communityNotes => tr('小区备注', 'Community notes');
  static String get year => tr('年', ' ');

  static String get monthlyTotal => tr('月均总成本', 'Monthly total');
  static String get moveInCost => tr('入住首付', 'Move-in cost');
  static String get costNoBasis => tr('未知', 'Unknown');
  static String get excluded => tr('不含', 'Not included');

  static String get hardCriteria => tr('硬性条件', 'Must-haves');
  static String get noResidents =>
      tr('还没有居住者，到“需求”页添加', 'No residents yet. Add them on the Needs page.');
  static String get noCriteria => tr('没有设置硬性条件', 'No must-haves set');
  static String actual(String text) => tr('实际：$text', 'Actual: $text');

  static String get commute => tr('通勤', 'Commute');
  static String get noDestinations => tr(
    '还没有通勤目的地，到“需求”页添加',
    'No commute destinations yet. Add them on the Needs page.',
  );
  static String get commuteMinutes => tr(
    '单程时长（分钟），留空表示还不知道',
    'One-way time in minutes; leave blank if unknown',
  );
  static String get fill => tr('填写', 'Fill in');
  static String get questionsOrganize => tr('AI 整理', 'Organize with AI');
  static String get questionsOrganizing => tr('正在整理…', 'Organizing…');
  static String get questionsByAi =>
      tr('以下由 AI 按这套房源的情况整理', 'Organized by the AI for this listing');
  static String questionsAiFailed(String why) =>
      tr('AI 没有整理成功。$why', 'The AI could not organize these. $why');
  static String get commuteByMap => tr('地图计算', 'From the map');
  static String get commuteRecompute => tr('重新计算', 'Recalculate');
  static String get commuteRecomputeTip => tr(
    '按现在的地址重新定位，重算最近地铁站和地图算出的通勤时长；手动填写的通勤时长不变',
    'Locate the listing again from its current address, then recalculate '
        'the nearest subway station and the commute times that came from '
        'the map. Commute times you filled in stay as they are.',
  );
  static String get commuteComputing => tr('正在计算…', 'Calculating…');
  static String get commuteRecomputed => tr('已重新计算', 'Recalculated');
  static String get commuteNoAddress => tr(
    '这套房源还没有地址和小区，地图定位不了',
    'This listing has no address or community yet, so the map cannot '
        'locate it',
  );
  static String get modify => tr('修改', 'Change');
  static String get summaryNoCommute =>
      tr('还没有通勤目的地', 'No commute destinations yet');
  static String get summaryUnknown => tr('还不知道的', 'Still unknown');
  static String summaryUnknownCounts(int key, int risk) =>
      tr('关键信息 $key 项 · 风险 $risk 项', '$key key facts · $risk risks');
  static String summaryOtherUnknown(int n) =>
      tr('其他信息 $n 项', '$n other details');
  static String minutes(int m) => tr('$m 分钟', '$m min');

  static String get risks => tr('风险清单', 'Risk checklist');
  static String riskSummary(int problem, int unknown) => tr(
    '$problem 项有问题，$unknown 项还不知道',
    '$problem with problems, $unknown unknown',
  );
  static String get riskNote => tr('备注', 'Notes');

  static String get sources => tr('来源记录', 'Source record');
  static String get addSource => tr('添加来源', 'Add source');
  static String get noSources => tr('还没有来源记录', 'No source records yet');
  static String get platform => tr('平台', 'Platform');
  static String get url => tr('链接', 'Link');
  static String get rawText => tr('原文', 'Original text');
  static String get showRaw => tr('查看原文', 'Show original text');
  static String get sourceEmpty => tr(
    '平台、链接和原文至少填一项',
    'Fill in at least one of platform, link or original text',
  );

  static String get viewings => tr('看房记录', 'Viewing');
  static String get addViewing => tr('添加看房', 'Add viewing');
  static String get editViewing => tr('修改看房记录', 'Edit viewing');
  static String get noViewings => tr('还没有看房记录', 'No viewings yet');
  static String get viewingMode => tr('方式', 'Type');
  static String get scheduledAt => tr('约定时间', 'Scheduled for');
  static String get visitedAt => tr('实际看房时间', 'Viewed at');
  static const timeHint = '2027-01-10 14:00';
  static String get invalidTime =>
      tr('时间格式为 2027-01-10 14:00', 'Use the time format 2027-01-10 14:00');
  static String get viewingContact => tr('带看人', 'Shown by');
  static String get viewingNotes => tr('笔记', 'Notes');
  static String get noContact => tr('未指定', 'Not specified');
  static String get addPhoto => tr('添加照片或文件', 'Add photos or files');
  static String get viewingWord => tr('这条看房记录', 'this viewing');
  static String get attachmentWord => tr('这个附件', 'this attachment');
  static String scheduled(String t) => tr('约在 $t', 'Booked for $t');
  static String visited(String t) => tr('$t 已看', 'Viewed $t');
  static String get notScheduled => tr('时间未定', 'No time set');

  static String get contacts => tr('联系人', 'Contact');
  static String get addContact => tr('添加联系人', 'Add contact');
  static String get editContact => tr('修改联系人', 'Edit contact');
  static String get noContacts => tr('还没有联系人', 'No contacts yet');
  static String get contactName => tr('称呼', 'Name');
  static String get contactRole => tr('身份', 'Role');
  static String get phone => tr('电话', 'Phone');
  static String get wechat => tr('微信', 'WeChat');
  static String get company => tr('公司或门店', 'Company or branch');
  static String get platformAccount => tr('平台账号', 'Platform account');
  static String get contactNotes => tr('备注', 'Notes');
  static String get unlink => tr('移出这套房源', 'Remove from this listing');

  static String get appendNote => tr('追加备注', 'Add a note');

  static String get history => tr('修改历史', 'Change history');
  static String get deletedListing =>
      tr('已不存在的房源', 'A listing that no longer exists');
  static String historyListings(List<String> titles) =>
      tr('房源：${titles.join('、')}', 'Listings: ${titles.join(', ')}');
  static String get noHistory => tr('还没有修改记录', 'No changes yet');
  static String get actorUser => tr('我', 'Me');
  static String get actorBuiltinAi => tr('内置 AI', 'Built-in AI');
  static String get actorMap => tr('地图服务', 'Map service');
  static String actorAi(String client) => tr('AI（$client）', 'AI ($client)');
  static String actorDataSource(String id) => tr('数据源 $id', 'Data source $id');
  static String get undone => tr('已撤销', 'Undone');
  static String get isUndo => tr('撤销操作', 'Undo');
  static String moreChanges(int n) => tr('另有 $n 处修改', '$n more changes');
  static String get undoDone => tr('已撤销', 'Undone');
  static String undoSkipped(int n) =>
      tr('已撤销；有 $n 处之后又改过，保持现状', 'Undone; $n later edits were kept');
  static String get showMore => tr('显示更早的', 'Show earlier changes');
}
