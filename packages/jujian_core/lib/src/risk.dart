/// 风险清单：有哪些项、各自适用于哪些房源、默认怎么问。
library;

import 'language.dart';

import 'entities.dart';
import 'enums.dart';

bool _all(Listing _) => true;
bool _sublease(Listing l) =>
    l.landlordType == LandlordType.sublessor ||
    l.landlordType == LandlordType.sublet;
bool _brand(Listing l) => l.landlordType == LandlordType.brand;
bool _shared(Listing l) => l.rentalType == RentalType.sharedRoom;

class RiskItem {
  const RiskItem(
    this.key,
    this.zhLabel,
    this.zhQuestion, [
    this.appliesTo = _all,
  ]);

  final String key;
  final String zhLabel;
  String get label => term(zhLabel);

  /// 这一项还不知道时该问对方的话。
  String get question => term(zhQuestion);
  final String zhQuestion;
  final bool Function(Listing listing) appliesTo;
}

const List<RiskItem> riskItems = [
  RiskItem(
    'landlord_identity',
    '出租方是不是房东本人，能否出示证明',
    '您是房东本人吗？签约时能出示房产证明和身份证明吗？',
  ),
  RiskItem(
    'sublease_consent',
    '原房东是否知情并同意转租',
    '原房东知道并同意转租吗？能提供书面同意或原合同吗？',
    _sublease,
  ),
  RiskItem('partition', '是否隔断房', '房间是原始户型，还是后来隔出来的？'),
  RiskItem('commercial_utility', '是否商住、商水商电', '这里是住宅还是商住？水电按民用还是商用收费？'),
  RiskItem('early_termination', '提前退租怎么算', '如果提前退租，违约金怎么算？可以转租吗？'),
  RiskItem('deposit_refund', '押金退还条件', '押金在什么条件下全额退还，退租后多久退？'),
  RiskItem('rent_increase', '租期内是否会涨价', '租期内租金会调整吗？续租时怎么定价？'),
  RiskItem('repair_duty', '维修由谁负责', '家电和设施坏了由谁负责维修，费用谁出？'),
  RiskItem('payment_loan', '付款是否绑定贷款', '付款方式是否需要签贷款或分期协议？', _brand),
  RiskItem('roommates', '室友人数和情况是否清楚', '现在住了几位室友，分别是什么情况？', _shared),
  RiskItem('bathroom_sharing', '几个人共用卫生间', '卫生间是几个人共用？', _shared),
  RiskItem('lighting', '采光', '白天不开灯的采光怎么样，窗外有没有遮挡？'),
  RiskItem('noise', '噪音、是否临街、隔音', '房间是否临街，晚上吵不吵，隔音怎么样？'),
  RiskItem('damp', '潮湿、霉味', '房间有没有返潮、发霉或异味的情况？'),
  RiskItem('price_anomaly', '价格是否明显低于同小区', '这个价格比同小区同户型低的话，原因是什么？'),
  RiskItem('photo_mismatch', '图片与实地是否一致', '发布的照片是这一套房现在的实拍吗？'),
  RiskItem('bait_listing', '实际带看的是否就是发布的这一套', '带看的就是发布的这一套吗？这一套现在还在吗？'),
];

final Map<String, RiskItem> _riskByKey = {for (final i in riskItems) i.key: i};

RiskItem? riskItem(String key) => _riskByKey[key];

/// 适用于给定房源的风险项，按清单顺序。
List<RiskItem> applicableRiskItems(Listing listing) => [
  for (final i in riskItems)
    if (i.appliesTo(listing)) i,
];

/// 合并时两边同一风险项取更严重的状态。
RiskState worseRiskState(RiskState a, RiskState b) {
  int rank(RiskState s) => switch (s) {
    RiskState.problem => 2,
    RiskState.ok => 1,
    RiskState.unknown => 0,
  };
  return rank(a) >= rank(b) ? a : b;
}

/// 合并两边的风险备注，内容相同时只留一份。
String? mergeRiskNotes(String? a, String? b) {
  final parts = <String>[
    if (a != null && a.trim().isNotEmpty) a.trim(),
    if (b != null && b.trim().isNotEmpty && b.trim() != a?.trim()) b.trim(),
  ];
  return parts.isEmpty ? null : parts.join('\n');
}
