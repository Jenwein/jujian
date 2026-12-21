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
