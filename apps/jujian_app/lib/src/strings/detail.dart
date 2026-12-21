/// 房源详情页的界面文字。
abstract final class SDetail {
  static const notFound = '找不到这套房源，可能已经被删除或合并';
  static const backToLibrary = '回到房源库';
  static const questions = '要问的问题';
  static const noQuestions = '没有需要问的问题了';
  static const copyAll = '全部复制';
  static const deleteListing = '删除房源';
  static const listingWord = '这套房源';
  static const rejectTitle = '淘汰这套房源';
  static const rejectReason = '淘汰原因';
  static String rejectedBecause(String reason) => '淘汰原因：$reason';
  static String duplicateHint(String title, String tier, String why) =>
      '可能与“$title”是同一套（$tier：$why）';
  static const review = '查看并处理';

  static const overview = '概览';
  static const house = '房屋';
  static const lease = '租赁条款';
  static const reviewNotes = '备注和标签';
  static const status = '进度';

  static const markVerified = '本人核实';
  static const markStated = '他人说法';
  static const markAi = 'AI 录入';
  static const conflict = '说法不一致';
  static String claimsTitle(String field) => '“$field”的全部说法';
  static const claimCurrent = '当前采用';
  static const claimVerifiedSwitch = '本人核实';
  static const claimBySelf = '自己填写';
  static String claimBy(String who) => '$who 说的';
  static const noClaims = '还没有记录出处';

  static const community = '小区';
  static const communityEdit = '小区信息';
  static const communityPick = '对应的小区';
  static const communityNone = '未知';
  static const communityNew = '新建小区…';
  static const communityName = '名称';
  static const district = '区县';
  static const businessArea = '商圈';
  static const address = '地址';
  static const buildYear = '建成年份';
  static const propertyCompany = '物业公司';
  static const heating = '供暖方式';
  static const userRating = '我对小区环境的评分（1 到 5）';
  static const communityNotes = '小区备注';
  static const year = '年';

  static const monthlyTotal = '月均总成本';
  static const moveInCost = '入住首付';
  static const costNoBasis = '未知';
  static const excluded = '不含';

  static const hardCriteria = '硬性条件';
  static const noResidents = '还没有居住者，到“需求”页添加';
  static const noCriteria = '没有设置硬性条件';
  static String actual(String text) => '实际：$text';

  static const commute = '通勤';
  static const noDestinations = '还没有通勤目的地，到“需求”页添加';
  static const commuteMinutes = '单程时长（分钟），留空表示还不知道';
  static const fill = '填写';
  static const modify = '修改';
  static const summaryNoCommute = '还没有通勤目的地';
  static const summaryUnknown = '还不知道的';
  static String summaryUnknownCounts(int key, int risk) =>
      '关键信息 $key 项 · 风险 $risk 项';
  static String summaryOtherUnknown(int n) => '其他信息 $n 项';
  static String minutes(int m) => '$m 分钟';

  static const risks = '风险清单';
  static String riskSummary(int problem, int unknown) =>
      '$problem 项有问题，$unknown 项还不知道';
  static const riskNote = '备注';

  static const sources = '来源记录';
  static const addSource = '添加来源';
  static const noSources = '还没有来源记录';
  static const platform = '平台';
  static const url = '链接';
  static const rawText = '原文';
  static const showRaw = '查看原文';
  static const sourceEmpty = '平台、链接和原文至少填一项';

  static const viewings = '看房记录';
  static const addViewing = '添加看房';
  static const editViewing = '修改看房记录';
  static const noViewings = '还没有看房记录';
  static const viewingMode = '方式';
  static const scheduledAt = '约定时间';
  static const visitedAt = '实际看房时间';
  static const timeHint = '2027-01-10 14:00';
  static const invalidTime = '时间格式为 2027-01-10 14:00';
  static const viewingContact = '带看人';
  static const viewingNotes = '笔记';
  static const noContact = '未指定';
  static const addPhoto = '添加照片或文件';
  static const viewingWord = '这条看房记录';
  static const attachmentWord = '这个附件';
  static String scheduled(String t) => '约在 $t';
  static String visited(String t) => '$t 已看';
  static const notScheduled = '时间未定';

  static const contacts = '联系人';
  static const addContact = '添加联系人';
  static const editContact = '修改联系人';
  static const noContacts = '还没有联系人';
  static const contactName = '称呼';
  static const contactRole = '身份';
  static const phone = '电话';
  static const wechat = '微信';
  static const company = '公司或门店';
  static const platformAccount = '平台账号';
  static const contactNotes = '备注';
  static const unlink = '移出这套房源';

  static const appendNote = '追加备注';

  static const history = '修改历史';
  static const deletedListing = '已不存在的房源';
  static String historyListings(List<String> titles) =>
      '房源：${titles.join('、')}';
  static const noHistory = '还没有修改记录';
  static const actorUser = '我';
  static const actorBuiltinAi = '内置 AI';
  static String actorAi(String client) => 'AI（$client）';
  static String actorDataSource(String id) => '数据源 $id';
  static const undone = '已撤销';
  static const isUndo = '撤销操作';
  static String created(String what) => '新建$what';
  static String deleted(String what) => '删除$what';
  static String restored(String what) => '恢复$what';
  static String changed(String field, String from, String to) =>
      '$field：$from → $to';
  static String moreChanges(int n) => '另有 $n 处修改';
  static const undoDone = '已撤销';
  static String undoSkipped(int n) => '已撤销；有 $n 处之后又改过，保持现状';
  static const showMore = '显示更早的';
}
