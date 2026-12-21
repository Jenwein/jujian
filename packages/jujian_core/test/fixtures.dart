import 'package:jujian_core/jujian_core.dart';

final t0 = DateTime.utc(2026, 12, 21, 8);

Project project({int leaseMonths = 12}) => Project(
  id: 'p1',
  createdAt: t0,
  updatedAt: t0,
  name: '测试项目',
  leaseMonths: leaseMonths,
);

Resident resident(
  String id, {
  String? name,
  List<Destination> destinations = const [Destination(name: '公司')],
}) => Resident(
  id: id,
  createdAt: t0,
  updatedAt: t0,
  projectId: 'p1',
  name: name ?? id,
  destinations: destinations,
);

Criterion criterion(
  String id,
  String residentId,
  String fieldKey,
  CriterionOp op,
  Object value, {
  CriterionKind kind = CriterionKind.hard,
  int? weight,
}) => Criterion(
  id: id,
  createdAt: t0,
  updatedAt: t0,
  residentId: residentId,
  kind: kind,
  fieldKey: fieldKey,
  op: op,
  value: value,
  weight: weight,
);

Listing listing(String id, [Map<String, Object?> fields = const {}]) =>
    Listing.fromJson({
      'id': id,
      'created_at': t0.toIso8601String(),
      'updated_at': t0.toIso8601String(),
      'project_id': 'p1',
      'title': '房源 $id',
      ...fields,
    });

Lease lease(String listingId, [Map<String, Object?> fields = const {}]) =>
    Lease.fromJson({
      'id': 'lease-$listingId',
      'created_at': t0.toIso8601String(),
      'updated_at': t0.toIso8601String(),
      'listing_id': listingId,
      ...fields,
    });

Community community(
  String id,
  String name, [
  Map<String, Object?> f = const {},
]) => Community.fromJson({
  'id': id,
  'created_at': t0.toIso8601String(),
  'updated_at': t0.toIso8601String(),
  'name': name,
  ...f,
});

FieldClaim claim(
  String id,
  String fieldKey,
  Object? value, {
  bool verified = false,
  int hour = 0,
}) => FieldClaim(
  id: id,
  createdAt: t0,
  updatedAt: t0,
  listingId: 'l1',
  fieldKey: fieldKey,
  value: value,
  origin: ClaimOrigin.user,
  statedAt: t0.add(Duration(hours: hour)),
  verified: verified,
);

CommuteResult commute(String listingId, String residentId, int minutes) =>
    CommuteResult(
      id: 'c-$listingId-$residentId',
      createdAt: t0,
      updatedAt: t0,
      listingId: listingId,
      residentId: residentId,
      destinationIndex: 0,
      minutes: minutes,
    );

RiskCheck risk(String listingId, String key, RiskState state) => RiskCheck(
  id: 'r-$listingId-$key',
  createdAt: t0,
  updatedAt: t0,
  listingId: listingId,
  itemKey: key,
  state: state,
);

ListingBundle bundle(
  String id, {
  Map<String, Object?> fields = const {},
  Map<String, Object?> leaseFields = const {},
  Community? community,
  List<CommuteResult> commutes = const [],
  List<RiskCheck> risks = const [],
  List<SourceRecord> sources = const [],
}) => ListingBundle(
  listing: listing(id, fields),
  lease: lease(id, leaseFields),
  community: community,
  commutes: commutes,
  risks: risks,
  sources: sources,
);
