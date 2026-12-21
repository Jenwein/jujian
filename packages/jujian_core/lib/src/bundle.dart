import 'entities.dart';

/// 一个找房项目连同它的居住者和条件。
class ProjectContext {
  const ProjectContext({
    required this.project,
    this.residents = const [],
    this.criteria = const [],
  });

  final Project project;
  final List<Resident> residents;
  final List<Criterion> criteria;

  List<Criterion> criteriaOf(String residentId) => [
    for (final c in criteria)
      if (c.residentId == residentId) c,
  ];
}

/// 一套房源连同它名下的全部记录。
class ListingBundle {
  const ListingBundle({
    required this.listing,
    required this.lease,
    this.community,
    this.claims = const [],
    this.sources = const [],
    this.risks = const [],
    this.viewings = const [],
    this.commutes = const [],
    this.contacts = const [],
    this.attachments = const [],
  });

  final Listing listing;
  final Lease lease;
  final Community? community;
  final List<FieldClaim> claims;
  final List<SourceRecord> sources;
  final List<RiskCheck> risks;
  final List<Viewing> viewings;
  final List<CommuteResult> commutes;
  final List<Contact> contacts;
  final List<Attachment> attachments;

  /// 房源的图片：来源记录里平台上的图在前，自己加的在后，各按添加的先后。
  List<Attachment> get images => [
    for (final a in attachments)
      if (a.isImage && a.ownerEntity == EntityType.sourceRecord.code) a,
    for (final a in attachments)
      if (a.isImage && a.ownerEntity != EntityType.sourceRecord.code) a,
  ];

  /// 封面：设为封面的那张；没有设置时取第一张已保存的图片。
  Attachment? get cover {
    Attachment? first;
    for (final a in images) {
      if (!a.isSaved) continue;
      if (a.isCover) return a;
      first ??= a;
    }
    return first;
  }

  CommuteResult? commuteOf(String residentId, int destinationIndex) {
    for (final c in commutes) {
      if (c.residentId == residentId &&
          c.destinationIndex == destinationIndex) {
        return c;
      }
    }
    return null;
  }
}
