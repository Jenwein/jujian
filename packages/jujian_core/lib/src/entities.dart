/// 居见保存的全部实体。字段名与 `docs/02-data-model.md` 一致。
library;

import 'language.dart';
import 'enums.dart';
import 'json_reader.dart';

/// 所有实体共有的部分：标识、创建和修改时间、软删除标记。
abstract class Entity {
  const Entity({
    required this.id,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
  });

  final String id;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;

  EntityType get type;

  /// 自身字段，不含共有部分。
  Map<String, Object?> fieldsToJson();

  Map<String, Object?> toJson() => {
    'id': id,
    'created_at': timeToJson(createdAt),
    'updated_at': timeToJson(updatedAt),
    'deleted_at': timeToJson(deletedAt),
    ...fieldsToJson(),
  };

  bool get isDeleted => deletedAt != null;
}

/// 实体的种类。[code] 同时是数据库表名和修改历史里的 `entity`。
enum EntityType {
  project('project', '找房项目', Project.fromJson),
  resident('resident', '居住者', Resident.fromJson),
  criterion('criterion', '条件', Criterion.fromJson),
  community('community', '小区', Community.fromJson),
  listing('listing', '房源', Listing.fromJson),
  lease('lease', '租赁条款', Lease.fromJson),
  fieldClaim('field_claim', '字段出处', FieldClaim.fromJson),
  sourceRecord('source_record', '来源记录', SourceRecord.fromJson),
  contact('contact', '联系人', Contact.fromJson),
  listingContact('listing_contact', '房源联系人', ListingContact.fromJson),
  viewing('viewing', '看房记录', Viewing.fromJson),
  riskCheck('risk_check', '风险项', RiskCheck.fromJson),
  commuteResult('commute_result', '通勤结果', CommuteResult.fromJson),
  attachment('attachment', '附件', Attachment.fromJson),
  distinctPair('distinct_pair', '不是同一套', DistinctPair.fromJson);

  const EntityType(this.code, this.zhLabel, this.decode);

  final String code;
  final String zhLabel;
  String get label => term(zhLabel);
  final Entity Function(Map<String, Object?> json) decode;

  static EntityType byCode(String code) =>
      values.firstWhere((t) => t.code == code);
}

/// 每人每月的用量默认值，用于估算水电燃气。
class UsageDefaults {
  const UsageDefaults({
    this.electricityKwh = 100,
    this.waterTon = 3,
    this.gasM3 = 8,
  });

  factory UsageDefaults.fromJson(Map<String, Object?> json) {
    final r = JsonReader(json);
    return UsageDefaults(
      electricityKwh: r.numOrNull('electricity_kwh') ?? 100,
      waterTon: r.numOrNull('water_ton') ?? 3,
      gasM3: r.numOrNull('gas_m3') ?? 8,
    );
  }

  final double electricityKwh;
  final double waterTon;
  final double gasM3;

  Map<String, Object?> toJson() => {
    'electricity_kwh': electricityKwh,
    'water_ton': waterTon,
    'gas_m3': gasM3,
  };
}

class Project extends Entity {
  const Project({
    required super.id,
    required super.createdAt,
    required super.updatedAt,
    super.deletedAt,
    required this.name,
    this.cityCode,
    this.cityName,
    this.moveInEarliest,
    this.moveInLatest,
    this.budgetMax,
    this.leaseMonths = 12,
    this.usageDefaults = const UsageDefaults(),
    this.status = ProjectStatus.active,
    this.notes,
  });

  factory Project.fromJson(Map<String, Object?> json) {
    final r = JsonReader(json);
    final months = r.intOrNull('lease_months') ?? 12;
    if (months < 1) {
      throw FormatException(
        tr('预期租期至少 1 个月', 'The expected lease must be at least 1 month'),
      );
    }
    return Project(
      id: r.str('id'),
      createdAt: r.time('created_at'),
      updatedAt: r.time('updated_at'),
      deletedAt: r.timeOrNull('deleted_at'),
      name: r.str('name'),
      cityCode: r.strOrNull('city_code'),
      cityName: r.strOrNull('city_name'),
      moveInEarliest: r.dateOrNull('move_in_earliest'),
      moveInLatest: r.dateOrNull('move_in_latest'),
      budgetMax: r.intOrNull('budget_max'),
      leaseMonths: months,
      usageDefaults: UsageDefaults.fromJson(
        r.objOrNull('usage_defaults') ?? const {},
      ),
      status:
          r.codedOrNull(ProjectStatus.values, 'status') ?? ProjectStatus.active,
      notes: r.strOrNull('notes'),
    );
  }

  final String name;
  final String? cityCode;
  final String? cityName;
  final String? moveInEarliest;
  final String? moveInLatest;

  /// 预算上限，按月均总成本计，单位分。
  final int? budgetMax;
  final int leaseMonths;
  final UsageDefaults usageDefaults;
  final ProjectStatus status;
  final String? notes;

  @override
  EntityType get type => EntityType.project;

  @override
  Map<String, Object?> fieldsToJson() => {
    'name': name,
    'city_code': cityCode,
    'city_name': cityName,
    'move_in_earliest': moveInEarliest,
    'move_in_latest': moveInLatest,
    'budget_max': budgetMax,
    'lease_months': leaseMonths,
    'usage_defaults': usageDefaults.toJson(),
    'status': status.code,
    'notes': notes,
  };
}

/// 居住者的一个通勤目的地。
class Destination {
  const Destination({
    required this.name,
    this.address,
    this.lng,
    this.lat,
    this.mode = CommuteMode.transit,
    this.maxMinutes,
    this.daysPerWeek,
  });

  factory Destination.fromJson(Map<String, Object?> json) {
    final r = JsonReader(json);
    return Destination(
      name: r.str('name'),
      address: r.strOrNull('address'),
      lng: r.numOrNull('lng'),
      lat: r.numOrNull('lat'),
      mode: r.codedOrNull(CommuteMode.values, 'mode') ?? CommuteMode.transit,
      maxMinutes: r.intOrNull('max_minutes'),
      daysPerWeek: r.intOrNull('days_per_week'),
    );
  }

  final String name;
  final String? address;
  final double? lng;
  final double? lat;
  final CommuteMode mode;
  final int? maxMinutes;
  final int? daysPerWeek;

  Map<String, Object?> toJson() => {
    'name': name,
    'address': address,
    'lng': lng,
    'lat': lat,
    'mode': mode.code,
    'max_minutes': maxMinutes,
    'days_per_week': daysPerWeek,
  };
}

class Resident extends Entity {
  const Resident({
    required super.id,
    required super.createdAt,
    required super.updatedAt,
    super.deletedAt,
    required this.projectId,
    required this.name,
    this.destinations = const [],
  });

  factory Resident.fromJson(Map<String, Object?> json) {
    final r = JsonReader(json);
    return Resident(
      id: r.str('id'),
      createdAt: r.time('created_at'),
      updatedAt: r.time('updated_at'),
      deletedAt: r.timeOrNull('deleted_at'),
      projectId: r.str('project_id'),
      name: r.str('name'),
      destinations: [
        for (final d
            in r.objListOrNull('destinations') ??
                const <Map<String, Object?>>[])
          Destination.fromJson(d),
      ],
    );
  }

  final String projectId;
  final String name;
  final List<Destination> destinations;

  @override
  EntityType get type => EntityType.resident;

  @override
  Map<String, Object?> fieldsToJson() => {
    'project_id': projectId,
    'name': name,
    'destinations': [for (final d in destinations) d.toJson()],
  };
}

class Criterion extends Entity {
  const Criterion({
    required super.id,
    required super.createdAt,
    required super.updatedAt,
    super.deletedAt,
    required this.residentId,
    required this.kind,
    required this.fieldKey,
    required this.op,
    required this.value,
    this.weight,
  });

  factory Criterion.fromJson(Map<String, Object?> json) {
    final r = JsonReader(json);
    final kind = r.coded(CriterionKind.values, 'kind');
    final weight = r.intOrNull('weight');
    if (weight != null && (weight < 1 || weight > 5)) {
      throw FormatException(
        tr('权重应在 1 到 5 之间', 'The weight must be between 1 and 5'),
      );
    }
    if (json['value'] == null) {
      throw FormatException(tr('缺少字段 value', 'Missing field value'));
    }
    return Criterion(
      id: r.str('id'),
      createdAt: r.time('created_at'),
      updatedAt: r.time('updated_at'),
      deletedAt: r.timeOrNull('deleted_at'),
      residentId: r.str('resident_id'),
      kind: kind,
      fieldKey: r.str('field_key'),
      op: r.coded(CriterionOp.values, 'op'),
      value: json['value'],
      weight: kind == CriterionKind.soft ? (weight ?? 3) : null,
    );
  }

  final String residentId;
  final CriterionKind kind;
  final String fieldKey;
  final CriterionOp op;

  /// 比较值：数字、文字、是否，或它们的列表。
  final Object? value;

  /// 仅偏好使用，1 到 5。
  final int? weight;

  @override
  EntityType get type => EntityType.criterion;

  @override
  Map<String, Object?> fieldsToJson() => {
    'resident_id': residentId,
    'kind': kind.code,
    'field_key': fieldKey,
    'op': op.code,
    'value': value,
    'weight': weight,
  };
}

class Community extends Entity {
  const Community({
    required super.id,
    required super.createdAt,
    required super.updatedAt,
    super.deletedAt,
    required this.name,
    this.aliases = const [],
    this.cityCode,
    this.districtCode,
    this.districtName,
    this.businessArea,
    this.address,
    this.lng,
    this.lat,
    this.buildYear,
    this.propertyCompany,
    this.heating,
    this.userRating,
    this.notes,
  });

  factory Community.fromJson(Map<String, Object?> json) {
    final r = JsonReader(json);
    return Community(
      id: r.str('id'),
      createdAt: r.time('created_at'),
      updatedAt: r.time('updated_at'),
      deletedAt: r.timeOrNull('deleted_at'),
      name: r.str('name'),
      aliases: r.strListOrNull('aliases') ?? const [],
      cityCode: r.strOrNull('city_code'),
      districtCode: r.strOrNull('district_code'),
      districtName: r.strOrNull('district_name'),
      businessArea: r.strOrNull('business_area'),
      address: r.strOrNull('address'),
      lng: r.numOrNull('lng'),
      lat: r.numOrNull('lat'),
      buildYear: r.intOrNull('build_year'),
      propertyCompany: r.strOrNull('property_company'),
      heating: r.codedOrNull(Heating.values, 'heating'),
      userRating: _rating(r, 'user_rating'),
      notes: r.strOrNull('notes'),
    );
  }

  final String name;
  final List<String> aliases;
  final String? cityCode;
  final String? districtCode;
  final String? districtName;
  final String? businessArea;
  final String? address;
  final double? lng;
  final double? lat;
  final int? buildYear;
  final String? propertyCompany;
  final Heating? heating;
  final int? userRating;
  final String? notes;

  @override
  EntityType get type => EntityType.community;

  @override
  Map<String, Object?> fieldsToJson() => {
    'name': name,
    'aliases': aliases,
    'city_code': cityCode,
    'district_code': districtCode,
    'district_name': districtName,
    'business_area': businessArea,
    'address': address,
    'lng': lng,
    'lat': lat,
    'build_year': buildYear,
    'property_company': propertyCompany,
    'heating': heating?.code,
    'user_rating': userRating,
    'notes': notes,
  };
}

int? _rating(JsonReader r, String key) {
  final v = r.intOrNull(key);
  if (v != null && (v < 1 || v > 5)) {
    throw FormatException(
      tr('字段 $key 应在 1 到 5 之间', '$key must be between 1 and 5'),
    );
  }
  return v;
}

class Listing extends Entity {
  const Listing({
    required super.id,
    required super.createdAt,
    required super.updatedAt,
    super.deletedAt,
    required this.projectId,
    required this.title,
    this.rentalType,
    this.landlordType,
    this.status = ListingStatus.candidate,
    this.rejectReason,
    this.availability = Availability.unknown,
    this.availabilityCheckedAt,
    this.communityId,
    this.building,
    this.unit,
    this.roomNo,
    this.addressText,
    this.lng,
    this.lat,
    this.subwayStation,
    this.subwayWalkMinutes,
    this.bedrooms,
    this.livingRooms,
    this.bathrooms,
    this.areaSqm,
    this.roomAreaSqm,
    this.roomKind,
    this.privateBathroom,
    this.privateBalcony,
    this.floor,
    this.totalFloors,
    this.elevator,
    this.orientation,
    this.decoration,
    this.facilities,
    this.roommateCount,
    this.bathroomShareCount,
    this.roommateNotes,
    this.conditionRating,
    this.tags = const [],
    this.notes,
  });

  factory Listing.fromJson(Map<String, Object?> json) {
    final r = JsonReader(json);
    final status =
        r.codedOrNull(ListingStatus.values, 'status') ??
        ListingStatus.candidate;
    final reason = r.strOrNull('reject_reason');
    if (status == ListingStatus.rejected &&
        (reason == null || reason.trim().isEmpty)) {
      throw FormatException(
        tr('淘汰时必须填写原因', 'A reason is required when rejecting a listing'),
      );
    }
    final facilities = r.strListOrNull('facilities');
    return Listing(
      id: r.str('id'),
      createdAt: r.time('created_at'),
      updatedAt: r.time('updated_at'),
      deletedAt: r.timeOrNull('deleted_at'),
      projectId: r.str('project_id'),
      title: r.str('title'),
      rentalType: r.codedOrNull(RentalType.values, 'rental_type'),
      landlordType: r.codedOrNull(LandlordType.values, 'landlord_type'),
      status: status,
      rejectReason: reason,
      availability:
          r.codedOrNull(Availability.values, 'availability') ??
          Availability.unknown,
      availabilityCheckedAt: r.timeOrNull('availability_checked_at'),
      communityId: r.strOrNull('community_id'),
      building: r.strOrNull('building'),
      unit: r.strOrNull('unit'),
      roomNo: r.strOrNull('room_no'),
      addressText: r.strOrNull('address_text'),
      lng: r.numOrNull('lng'),
      lat: r.numOrNull('lat'),
      subwayStation: r.strOrNull('subway_station'),
      subwayWalkMinutes: r.intOrNull('subway_walk_minutes'),
      bedrooms: r.intOrNull('bedrooms'),
      livingRooms: r.intOrNull('living_rooms'),
      bathrooms: r.intOrNull('bathrooms'),
      areaSqm: r.numOrNull('area_sqm'),
      roomAreaSqm: r.numOrNull('room_area_sqm'),
      roomKind: r.codedOrNull(RoomKind.values, 'room_kind'),
      privateBathroom: r.boolOrNull('private_bathroom'),
      privateBalcony: r.boolOrNull('private_balcony'),
      floor: r.intOrNull('floor'),
      totalFloors: r.intOrNull('total_floors'),
      elevator: r.boolOrNull('elevator'),
      orientation: r.codedOrNull(Orientation.values, 'orientation'),
      decoration: r.codedOrNull(Decoration.values, 'decoration'),
      facilities: facilities == null
          ? null
          : {for (final f in facilities) decodeCoded(Facility.values, f)!},
      roommateCount: r.intOrNull('roommate_count'),
      bathroomShareCount: r.intOrNull('bathroom_share_count'),
      roommateNotes: r.strOrNull('roommate_notes'),
      conditionRating: _rating(r, 'condition_rating'),
      tags: r.strListOrNull('tags') ?? const [],
      notes: r.strOrNull('notes'),
    );
  }

  final String projectId;
  final String title;
  final RentalType? rentalType;
  final LandlordType? landlordType;
  final ListingStatus status;
  final String? rejectReason;
  final Availability availability;
  final DateTime? availabilityCheckedAt;

  final String? communityId;
  final String? building;
  final String? unit;
  final String? roomNo;
  final String? addressText;
  final double? lng;
  final double? lat;
  final String? subwayStation;
  final int? subwayWalkMinutes;

  final int? bedrooms;
  final int? livingRooms;
  final int? bathrooms;
  final double? areaSqm;
  final double? roomAreaSqm;
  final RoomKind? roomKind;
  final bool? privateBathroom;
  final bool? privateBalcony;
  final int? floor;
  final int? totalFloors;
  final bool? elevator;
  final Orientation? orientation;
  final Decoration? decoration;

  /// 设施集合；空值表示还不知道有哪些设施。
  final Set<Facility>? facilities;

  final int? roommateCount;
  final int? bathroomShareCount;
  final String? roommateNotes;

  final int? conditionRating;
  final List<String> tags;
  final String? notes;

  /// 是否按房间出租（合租单间或集中式公寓单间）。
  bool get isRoom =>
      rentalType == RentalType.sharedRoom ||
      rentalType == RentalType.apartmentUnit;

  @override
  EntityType get type => EntityType.listing;

  @override
  Map<String, Object?> fieldsToJson() => {
    'project_id': projectId,
    'title': title,
    'rental_type': rentalType?.code,
    'landlord_type': landlordType?.code,
    'status': status.code,
    'reject_reason': rejectReason,
    'availability': availability.code,
    'availability_checked_at': timeToJson(availabilityCheckedAt),
    'community_id': communityId,
    'building': building,
    'unit': unit,
    'room_no': roomNo,
    'address_text': addressText,
    'lng': lng,
    'lat': lat,
    'subway_station': subwayStation,
    'subway_walk_minutes': subwayWalkMinutes,
    'bedrooms': bedrooms,
    'living_rooms': livingRooms,
    'bathrooms': bathrooms,
    'area_sqm': areaSqm,
    'room_area_sqm': roomAreaSqm,
    'room_kind': roomKind?.code,
    'private_bathroom': privateBathroom,
    'private_balcony': privateBalcony,
    'floor': floor,
    'total_floors': totalFloors,
    'elevator': elevator,
    'orientation': orientation?.code,
    'decoration': decoration?.code,
    'facilities': facilities == null
        ? null
        : [
            for (final f in Facility.values)
              if (facilities!.contains(f)) f.code,
          ],
    'roommate_count': roommateCount,
    'bathroom_share_count': bathroomShareCount,
    'roommate_notes': roommateNotes,
    'condition_rating': conditionRating,
    'tags': tags,
    'notes': notes,
  };
}

/// 租赁条款里“其他费用”的一项。
class OtherFeeItem {
  const OtherFeeItem({
    required this.name,
    required this.amount,
    required this.cycle,
  });

  factory OtherFeeItem.fromJson(Map<String, Object?> json) {
    final r = JsonReader(json);
    return OtherFeeItem(
      name: r.str('name'),
      amount: r.integer('amount'),
      cycle: r.coded(FeeCycle.values, 'cycle'),
    );
  }

  final String name;
  final int amount;
  final FeeCycle cycle;

  Map<String, Object?> toJson() => {
    'name': name,
    'amount': amount,
    'cycle': cycle.code,
  };
}

class Lease extends Entity {
  const Lease({
    required super.id,
    required super.createdAt,
    required super.updatedAt,
    super.deletedAt,
    required this.listingId,
    this.availableFrom,
    this.minLeaseMonths,
    this.petsAllowed,
    this.residencePermit,
    this.monthlyRent,
    this.depositAmount,
    this.payCycleMonths,
    this.agentFee,
    this.serviceFeeMonthly,
    this.propertyFeeMonthly,
    this.heatingFeeYearly,
    this.internetFeeMonthly,
    this.utilityType,
    this.electricityPrice,
    this.waterPrice,
    this.gasPrice,
    this.otherItems,
  });

  factory Lease.fromJson(Map<String, Object?> json) {
    final r = JsonReader(json);
    final items = r.objListOrNull('other_items');
    return Lease(
      id: r.str('id'),
      createdAt: r.time('created_at'),
      updatedAt: r.time('updated_at'),
      deletedAt: r.timeOrNull('deleted_at'),
      listingId: r.str('listing_id'),
      availableFrom: r.dateOrNull('available_from'),
      minLeaseMonths: r.intOrNull('min_lease_months'),
      petsAllowed: r.boolOrNull('pets_allowed'),
      residencePermit: r.boolOrNull('residence_permit'),
      monthlyRent: r.intOrNull('monthly_rent'),
      depositAmount: r.intOrNull('deposit_amount'),
      payCycleMonths: r.intOrNull('pay_cycle_months'),
      agentFee: r.intOrNull('agent_fee'),
      serviceFeeMonthly: r.intOrNull('service_fee_monthly'),
      propertyFeeMonthly: r.intOrNull('property_fee_monthly'),
      heatingFeeYearly: r.intOrNull('heating_fee_yearly'),
      internetFeeMonthly: r.intOrNull('internet_fee_monthly'),
      utilityType: r.codedOrNull(UtilityType.values, 'utility_type'),
      electricityPrice: r.intOrNull('electricity_price'),
      waterPrice: r.intOrNull('water_price'),
      gasPrice: r.intOrNull('gas_price'),
      otherItems: items == null
          ? null
          : [for (final i in items) OtherFeeItem.fromJson(i)],
    );
  }

  final String listingId;
  final String? availableFrom;
  final int? minLeaseMonths;
  final bool? petsAllowed;
  final bool? residencePermit;

  final int? monthlyRent;
  final int? depositAmount;
  final int? payCycleMonths;
  final int? agentFee;
  final int? serviceFeeMonthly;
  final int? propertyFeeMonthly;
  final int? heatingFeeYearly;
  final int? internetFeeMonthly;
  final UtilityType? utilityType;

  /// 每度电的价格，单位分。
  final int? electricityPrice;

  /// 每吨水的价格，单位分。
  final int? waterPrice;

  /// 每立方米燃气的价格，单位分。
  final int? gasPrice;

  /// 其他费用；空值表示还不知道有没有。
  final List<OtherFeeItem>? otherItems;

  @override
  EntityType get type => EntityType.lease;

  @override
  Map<String, Object?> fieldsToJson() => {
    'listing_id': listingId,
    'available_from': availableFrom,
    'min_lease_months': minLeaseMonths,
    'pets_allowed': petsAllowed,
    'residence_permit': residencePermit,
    'monthly_rent': monthlyRent,
    'deposit_amount': depositAmount,
    'pay_cycle_months': payCycleMonths,
    'agent_fee': agentFee,
    'service_fee_monthly': serviceFeeMonthly,
    'property_fee_monthly': propertyFeeMonthly,
    'heating_fee_yearly': heatingFeeYearly,
    'internet_fee_monthly': internetFeeMonthly,
    'utility_type': utilityType?.code,
    'electricity_price': electricityPrice,
    'water_price': waterPrice,
    'gas_price': gasPrice,
    'other_items': otherItems == null
        ? null
        : [for (final i in otherItems!) i.toJson()],
  };
}

class FieldClaim extends Entity {
  const FieldClaim({
    required super.id,
    required super.createdAt,
    required super.updatedAt,
    super.deletedAt,
    required this.listingId,
    required this.fieldKey,
    required this.value,
    required this.origin,
    this.sourceRecordId,
    this.viewingId,
    this.statedBy,
    required this.statedAt,
    this.verified = false,
  });

  factory FieldClaim.fromJson(Map<String, Object?> json) {
    final r = JsonReader(json);
    return FieldClaim(
      id: r.str('id'),
      createdAt: r.time('created_at'),
      updatedAt: r.time('updated_at'),
      deletedAt: r.timeOrNull('deleted_at'),
      listingId: r.str('listing_id'),
      fieldKey: r.str('field_key'),
      value: json['value'],
      origin: r.coded(ClaimOrigin.values, 'origin'),
      sourceRecordId: r.strOrNull('source_record_id'),
      viewingId: r.strOrNull('viewing_id'),
      statedBy: r.strOrNull('stated_by'),
      statedAt: r.time('stated_at'),
      verified: r.boolOrNull('verified') ?? false,
    );
  }

  final String listingId;
  final String fieldKey;

  /// 取值，写法与对应字段在 JSON 里的写法相同。
  final Object? value;
  final ClaimOrigin origin;
  final String? sourceRecordId;
  final String? viewingId;

  /// 说这话的联系人的标识。
  final String? statedBy;
  final DateTime statedAt;
  final bool verified;

  @override
  EntityType get type => EntityType.fieldClaim;

  @override
  Map<String, Object?> fieldsToJson() => {
    'listing_id': listingId,
    'field_key': fieldKey,
    'value': value,
    'origin': origin.code,
    'source_record_id': sourceRecordId,
    'viewing_id': viewingId,
    'stated_by': statedBy,
    'stated_at': timeToJson(statedAt),
    'verified': verified,
  };
}

class SourceRecord extends Entity {
  const SourceRecord({
    required super.id,
    required super.createdAt,
    required super.updatedAt,
    super.deletedAt,
    required this.listingId,
    required this.origin,
    this.dataSourceId,
    this.platform,
    this.url,
    this.platformItemId,
    required this.capturedAt,
    this.publishedAt,
    this.rawText,
    this.rawPayload,
    this.normalized,
    this.publisherContactId,
  });

  factory SourceRecord.fromJson(Map<String, Object?> json) {
    final r = JsonReader(json);
    return SourceRecord(
      id: r.str('id'),
      createdAt: r.time('created_at'),
      updatedAt: r.time('updated_at'),
      deletedAt: r.timeOrNull('deleted_at'),
      listingId: r.str('listing_id'),
      origin: r.coded(SourceOrigin.values, 'origin'),
      dataSourceId: r.strOrNull('data_source_id'),
      platform: r.strOrNull('platform'),
      url: r.strOrNull('url'),
      platformItemId: r.strOrNull('platform_item_id'),
      capturedAt: r.time('captured_at'),
      publishedAt: r.timeOrNull('published_at'),
      rawText: r.strOrNull('raw_text'),
      rawPayload: json['raw_payload'],
      normalized: r.objOrNull('normalized'),
      publisherContactId: r.strOrNull('publisher_contact_id'),
    );
  }

  final String listingId;
  final SourceOrigin origin;
  final String? dataSourceId;
  final String? platform;
  final String? url;
  final String? platformItemId;
  final DateTime capturedAt;
  final DateTime? publishedAt;
  final String? rawText;
  final Object? rawPayload;
  final Map<String, Object?>? normalized;
  final String? publisherContactId;

  @override
  EntityType get type => EntityType.sourceRecord;

  @override
  Map<String, Object?> fieldsToJson() => {
    'listing_id': listingId,
    'origin': origin.code,
    'data_source_id': dataSourceId,
    'platform': platform,
    'url': url,
    'platform_item_id': platformItemId,
    'captured_at': timeToJson(capturedAt),
    'published_at': timeToJson(publishedAt),
    'raw_text': rawText,
    'raw_payload': rawPayload,
    'normalized': normalized,
    'publisher_contact_id': publisherContactId,
  };
}

class Contact extends Entity {
  const Contact({
    required super.id,
    required super.createdAt,
    required super.updatedAt,
    super.deletedAt,
    required this.name,
    this.role,
    this.phone,
    this.wechat,
    this.company,
    this.platformAccount,
    this.notes,
  });

  factory Contact.fromJson(Map<String, Object?> json) {
    final r = JsonReader(json);
    return Contact(
      id: r.str('id'),
      createdAt: r.time('created_at'),
      updatedAt: r.time('updated_at'),
      deletedAt: r.timeOrNull('deleted_at'),
      name: r.str('name'),
      role: r.codedOrNull(ContactRole.values, 'role'),
      phone: r.strOrNull('phone'),
      wechat: r.strOrNull('wechat'),
      company: r.strOrNull('company'),
      platformAccount: r.strOrNull('platform_account'),
      notes: r.strOrNull('notes'),
    );
  }

  final String name;
  final ContactRole? role;
  final String? phone;
  final String? wechat;
  final String? company;
  final String? platformAccount;
  final String? notes;

  @override
  EntityType get type => EntityType.contact;

  @override
  Map<String, Object?> fieldsToJson() => {
    'name': name,
    'role': role?.code,
    'phone': phone,
    'wechat': wechat,
    'company': company,
    'platform_account': platformAccount,
    'notes': notes,
  };
}

/// 联系人与房源的关联。
class ListingContact extends Entity {
  const ListingContact({
    required super.id,
    required super.createdAt,
    required super.updatedAt,
    super.deletedAt,
    required this.listingId,
    required this.contactId,
  });

  factory ListingContact.fromJson(Map<String, Object?> json) {
    final r = JsonReader(json);
    return ListingContact(
      id: r.str('id'),
      createdAt: r.time('created_at'),
      updatedAt: r.time('updated_at'),
      deletedAt: r.timeOrNull('deleted_at'),
      listingId: r.str('listing_id'),
      contactId: r.str('contact_id'),
    );
  }

  final String listingId;
  final String contactId;

  @override
  EntityType get type => EntityType.listingContact;

  @override
  Map<String, Object?> fieldsToJson() => {
    'listing_id': listingId,
    'contact_id': contactId,
  };
}

class Viewing extends Entity {
  const Viewing({
    required super.id,
    required super.createdAt,
    required super.updatedAt,
    super.deletedAt,
    required this.listingId,
    this.scheduledAt,
    this.visitedAt,
    this.mode = ViewingMode.onsite,
    this.contactId,
    this.notes,
  });

  factory Viewing.fromJson(Map<String, Object?> json) {
    final r = JsonReader(json);
    return Viewing(
      id: r.str('id'),
      createdAt: r.time('created_at'),
      updatedAt: r.time('updated_at'),
      deletedAt: r.timeOrNull('deleted_at'),
      listingId: r.str('listing_id'),
      scheduledAt: r.timeOrNull('scheduled_at'),
      visitedAt: r.timeOrNull('visited_at'),
      mode: r.codedOrNull(ViewingMode.values, 'mode') ?? ViewingMode.onsite,
      contactId: r.strOrNull('contact_id'),
      notes: r.strOrNull('notes'),
    );
  }

  final String listingId;
  final DateTime? scheduledAt;
  final DateTime? visitedAt;
  final ViewingMode mode;
  final String? contactId;
  final String? notes;

  @override
  EntityType get type => EntityType.viewing;

  @override
  Map<String, Object?> fieldsToJson() => {
    'listing_id': listingId,
    'scheduled_at': timeToJson(scheduledAt),
    'visited_at': timeToJson(visitedAt),
    'mode': mode.code,
    'contact_id': contactId,
    'notes': notes,
  };
}

class RiskCheck extends Entity {
  const RiskCheck({
    required super.id,
    required super.createdAt,
    required super.updatedAt,
    super.deletedAt,
    required this.listingId,
    required this.itemKey,
    this.state = RiskState.unknown,
    this.note,
  });

  factory RiskCheck.fromJson(Map<String, Object?> json) {
    final r = JsonReader(json);
    return RiskCheck(
      id: r.str('id'),
      createdAt: r.time('created_at'),
      updatedAt: r.time('updated_at'),
      deletedAt: r.timeOrNull('deleted_at'),
      listingId: r.str('listing_id'),
      itemKey: r.str('item_key'),
      state: r.codedOrNull(RiskState.values, 'state') ?? RiskState.unknown,
      note: r.strOrNull('note'),
    );
  }

  final String listingId;
  final String itemKey;
  final RiskState state;
  final String? note;

  @override
  EntityType get type => EntityType.riskCheck;

  @override
  Map<String, Object?> fieldsToJson() => {
    'listing_id': listingId,
    'item_key': itemKey,
    'state': state.code,
    'note': note,
  };
}

class CommuteResult extends Entity {
  const CommuteResult({
    required super.id,
    required super.createdAt,
    required super.updatedAt,
    super.deletedAt,
    required this.listingId,
    required this.residentId,
    required this.destinationIndex,
    this.mode,
    this.minutes,
    this.distanceM,
    this.origin = CommuteOrigin.manual,
    this.computedAt,
  });

  factory CommuteResult.fromJson(Map<String, Object?> json) {
    final r = JsonReader(json);
    return CommuteResult(
      id: r.str('id'),
      createdAt: r.time('created_at'),
      updatedAt: r.time('updated_at'),
      deletedAt: r.timeOrNull('deleted_at'),
      listingId: r.str('listing_id'),
      residentId: r.str('resident_id'),
      destinationIndex: r.integer('destination_index'),
      mode: r.codedOrNull(CommuteMode.values, 'mode'),
      minutes: r.intOrNull('minutes'),
      distanceM: r.intOrNull('distance_m'),
      origin:
          r.codedOrNull(CommuteOrigin.values, 'origin') ?? CommuteOrigin.manual,
      computedAt: r.timeOrNull('computed_at'),
    );
  }

  final String listingId;
  final String residentId;
  final int destinationIndex;
  final CommuteMode? mode;
  final int? minutes;
  final int? distanceM;
  final CommuteOrigin origin;
  final DateTime? computedAt;

  @override
  EntityType get type => EntityType.commuteResult;

  @override
  Map<String, Object?> fieldsToJson() => {
    'listing_id': listingId,
    'resident_id': residentId,
    'destination_index': destinationIndex,
    'mode': mode?.code,
    'minutes': minutes,
    'distance_m': distanceM,
    'origin': origin.code,
    'computed_at': timeToJson(computedAt),
  };
}

class Attachment extends Entity {
  const Attachment({
    required super.id,
    required super.createdAt,
    required super.updatedAt,
    super.deletedAt,
    required this.ownerEntity,
    required this.ownerId,
    this.path,
    this.contentHash,
    this.perceptualHash,
    this.mediaType,
    this.originalName,
    this.sourceUrl,
    this.caption,
    this.room,
    this.isCover = false,
  });

  factory Attachment.fromJson(Map<String, Object?> json) {
    final r = JsonReader(json);
    return Attachment(
      id: r.str('id'),
      createdAt: r.time('created_at'),
      updatedAt: r.time('updated_at'),
      deletedAt: r.timeOrNull('deleted_at'),
      ownerEntity: r.str('owner_entity'),
      ownerId: r.str('owner_id'),
      path: r.strOrNull('path'),
      contentHash: r.strOrNull('content_hash'),
      perceptualHash: r.strOrNull('perceptual_hash'),
      mediaType: r.strOrNull('media_type'),
      originalName: r.strOrNull('original_name'),
      sourceUrl: r.strOrNull('source_url'),
      caption: r.strOrNull('caption'),
      room: r.codedOrNull(ImageRoom.values, 'room'),
      isCover: r.boolOrNull('is_cover') ?? false,
    );
  }

  /// 附件挂在哪种记录上：`source_record`、`viewing` 或 `listing`。
  final String ownerEntity;
  final String ownerId;

  /// 相对于应用数据目录的路径。文件还没有保存到本地时为空。
  final String? path;
  final String? contentHash;

  /// 图片的感知哈希，用来认出相同的照片。
  final String? perceptualHash;
  final String? mediaType;
  final String? originalName;

  /// 图片在平台上的原始网址。
  final String? sourceUrl;

  /// 说明。
  final String? caption;

  /// 图片拍的是哪里。
  final ImageRoom? room;

  /// 是不是房源的封面。
  final bool isCover;

  /// 文件是否已经保存在本地。
  bool get isSaved => path != null;

  /// 是不是图片：已保存的看文件类型，只有网址的都是图片。
  bool get isImage =>
      mediaType?.startsWith('image/') ?? (path == null && sourceUrl != null);

  @override
  EntityType get type => EntityType.attachment;

  @override
  Map<String, Object?> fieldsToJson() => {
    'owner_entity': ownerEntity,
    'owner_id': ownerId,
    'path': path,
    'content_hash': contentHash,
    'perceptual_hash': perceptualHash,
    'media_type': mediaType,
    'original_name': originalName,
    'source_url': sourceUrl,
    'caption': caption,
    'room': room?.code,
    'is_cover': isCover,
  };
}

/// 用户确认过“不是同一套”的一对房源。
class DistinctPair extends Entity {
  const DistinctPair({
    required super.id,
    required super.createdAt,
    required super.updatedAt,
    super.deletedAt,
    required this.listingAId,
    required this.listingBId,
  });

  factory DistinctPair.fromJson(Map<String, Object?> json) {
    final r = JsonReader(json);
    return DistinctPair(
      id: r.str('id'),
      createdAt: r.time('created_at'),
      updatedAt: r.time('updated_at'),
      deletedAt: r.timeOrNull('deleted_at'),
      listingAId: r.str('listing_a_id'),
      listingBId: r.str('listing_b_id'),
    );
  }

  final String listingAId;
  final String listingBId;

  bool matches(String a, String b) =>
      (listingAId == a && listingBId == b) ||
      (listingAId == b && listingBId == a);

  @override
  EntityType get type => EntityType.distinctPair;

  @override
  Map<String, Object?> fieldsToJson() => {
    'listing_a_id': listingAId,
    'listing_b_id': listingBId,
  };
}

/// 修改历史里的一条。
class ChangeLogEntry {
  const ChangeLogEntry({
    required this.id,
    required this.entity,
    required this.entityId,
    required this.field,
    this.oldValue,
    this.newValue,
    required this.actor,
    required this.batchId,
    required this.at,
    this.undoOf,
  });

  /// 新建一条记录时 [field] 的写法；此时 [newValue] 是整条记录。
  static const createdField = '*';

  final String id;
  final EntityType entity;
  final String entityId;
  final String field;
  final Object? oldValue;
  final Object? newValue;
  final String actor;
  final String batchId;
  final DateTime at;

  /// 这一批是对哪个批次的撤销。
  final String? undoOf;

  bool get isCreation => field == createdField;
}

/// 修改历史里 `actor` 的写法。
abstract final class Actor {
  static const user = 'user';
  static const builtinAi = 'builtin_ai';
  static const map = 'map';
  static String ai(String client) => 'ai:$client';
  static String dataSource(String id) => 'data_source:$id';

  static bool isAi(String actor) =>
      actor == builtinAi || actor.startsWith('ai:');
}
