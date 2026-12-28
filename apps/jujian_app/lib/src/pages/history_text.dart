import 'dart:convert';

import 'package:jujian_core/jujian_core.dart';
import 'package:jujian_store/jujian_store.dart';

import '../strings/common.dart';
import '../strings/detail.dart';
import '../strings/history.dart';
import '../widgets/common.dart';

/// 按类型和标识取一条记录的内容，已删除的也能取到；找不到时返回空。
typedef RecordLookup = Map<String, Object?>? Function(
  EntityType type,
  String id,
);

RecordLookup storeLookup(Store store) =>
    (type, id) => store.get<Entity>(type, id, includeDeleted: true)?.toJson();

Map<String, String> get _listingExtraLabels => {
  'status': SDetail.status,
  'reject_reason': SDetail.rejectReason,
  'community_id': SDetail.community,
  'availability': SDetail.availability,
};

/// 换了归属、重算时间这类改动不单独说明。
const _silentFields = {
  'updated_at',
  'listing_id',
  'computed_at',
  'origin',
  'mode',
  'distance_m',
  'lng',
  'lat',
  'city_code',
  'district_code',
  'availability_checked_at',
  'owner_entity',
  'content_hash',
  'media_type',
};

String _short(Object? value) {
  final s = value is String ? value : jsonEncode(value);
  return s.length > 40 ? '${s.substring(0, 40)}…' : s;
}

String _coded(List<Coded> values, Object? code) =>
    decodeCoded(values, code as String?)?.label ?? '$code';

String _listingValue(String field, Object? value, RecordLookup lookup) {
  if (value == null) return S.unknown;
  final spec = fieldSpec(field);
  if (spec != null) {
    try {
      return _short(spec.format(value));
    } on Object {
      // 历史里的旧写法无法按现在的字段格式显示时，原样显示。
    }
  }
  return switch (field) {
    'status' => _coded(ListingStatus.values, value),
    'availability' => _coded(Availability.values, value),
    'community_id' =>
      lookup(EntityType.community, value as String)?['name'] as String? ??
          SHistory.communityGone,
    _ => _short(value),
  };
}

/// 房源和租赁条款以外的记录里，一个字段的取值怎么写。
String _otherValue(
  EntityType entity,
  String field,
  Object? value,
  RecordLookup lookup,
) {
  if (value == null || value == '') return SHistory.none;
  switch ((entity, field)) {
    case (EntityType.riskCheck, 'state'):
      return _coded(RiskState.values, value);
    case (EntityType.viewing, 'mode'):
      return _coded(ViewingMode.values, value);
    case (EntityType.contact, 'role'):
      return _coded(ContactRole.values, value);
    case (EntityType.community, 'heating'):
      return _coded(Heating.values, value);
    case (EntityType.project, 'status'):
      return _coded(ProjectStatus.values, value);
    case (EntityType.project, 'budget_max'):
      return formatMoney(value as int);
    case (EntityType.viewing, 'scheduled_at' || 'visited_at'):
      return formatLocalTime(DateTime.tryParse(value as String));
    case (EntityType.viewing, 'contact_id'):
      return lookup(EntityType.contact, value as String)?['name'] as String? ??
          S.unknown;
    case (EntityType.resident, 'destinations'):
      final names = [
        for (final d in value as List) (d as Map)['name'] as String? ?? '',
      ];
      return names.isEmpty ? SHistory.none : names.join(tr('、', ', '));
    case (EntityType.community, 'aliases'):
      final list = (value as List).cast<String>();
      return list.isEmpty ? SHistory.none : list.join(tr('、', ', '));
  }
  return _short(value);
}

String _claimText(Map<String, Object?> json) {
  final key = json['field_key'] as String;
  final spec = fieldSpec(key);
  String value;
  try {
    value = spec?.format(json['value']) ?? _short(json['value']);
  } on Object {
    value = _short(json['value']);
  }
  return SHistory.claim(spec?.label ?? key, _short(value));
}

String _commuteName(Map<String, Object?> json, RecordLookup lookup) {
  final resident = lookup(EntityType.resident, json['resident_id'] as String);
  final index = json['destination_index'] as int;
  final destinations = (resident?['destinations'] as List?) ?? const [];
  return SHistory.commute(
    resident?['name'] as String? ?? SHistory.commuteUnknownWho,
    index < destinations.length
        ? (destinations[index] as Map)['name'] as String? ??
              SHistory.commuteUnknownWhere
        : SHistory.commuteUnknownWhere,
  );
}

/// 一条记录叫什么，例如“风险项“是否隔断房””“联系人“王先生””。
String _name(EntityType type, Map<String, Object?>? json, RecordLookup lookup) {
  final what = type.label;
  if (json == null) return what;
  String named(String? name) =>
      name == null || name.isEmpty ? what : SHistory.quoted(what, name);
  switch (type) {
    case EntityType.riskCheck:
      final key = json['item_key'] as String;
      return SHistory.risk(riskItem(key)?.label ?? key);
    case EntityType.commuteResult:
      return _commuteName(json, lookup);
    case EntityType.contact:
    case EntityType.community:
    case EntityType.resident:
    case EntityType.project:
      return named(json['name'] as String?);
    case EntityType.listingContact:
      return _name(
        EntityType.contact,
        lookup(EntityType.contact, json['contact_id'] as String),
        lookup,
      );
    case EntityType.sourceRecord:
      final platform = json['platform'] as String?;
      return platform == null ? what : SHistory.sourceWith(what, platform);
    case EntityType.criterion:
      try {
        final c = Criterion.fromJson(json);
        final resident = lookup(EntityType.resident, c.residentId);
        return SHistory.criterion(
          resident?['name'] as String? ?? EntityType.resident.label,
          c.kind.label,
          describeCriterion(c),
        );
      } on Object {
        return what;
      }
    case EntityType.attachment:
      return named(json['original_name'] as String?);
    case EntityType.listing:
    case EntityType.lease:
    case EntityType.fieldClaim:
    case EntityType.viewing:
    case EntityType.distinctPair:
      return what;
  }
}

/// 把一批修改写成几行说明，每行写明改的是哪一项、改成了什么。
List<String> describeBatch(ChangeBatch batch, RecordLookup lookup) {
  final lines = <String>[];
  final entries = batch.entries;

  // 这一批里当前值变了的字段：对应的新说法不再单独写一行。
  final changedFields = {
    for (final e in entries)
      if ((e.entity == EntityType.listing || e.entity == EntityType.lease) &&
          !e.isCreation)
        e.field,
  };
  final createdContacts = {
    for (final e in entries)
      if (e.entity == EntityType.contact && e.isCreation) e.entityId,
  };
  final createsListing = entries.any(
    (e) => e.entity == EntityType.listing && e.isCreation,
  );
  // 改了内容却没有写出任何一行的记录，最后补一句“修改某某”。
  final silent = <String, String>{};
  final spoken = <String>{};

  for (final e in entries) {
    final id = '${e.entity.code}:${e.entityId}';
    final json = e.isCreation
        ? (e.newValue as Map?)?.cast<String, Object?>()
        : lookup(e.entity, e.entityId);
    final name = _name(e.entity, json, lookup);
    void say(String line) {
      lines.add(line);
      spoken.add(id);
    }

    if (e.isCreation) {
      switch (e.entity) {
        case EntityType.lease:
          break;
        case EntityType.riskCheck:
          final state = decodeCoded(
            RiskState.values,
            json?['state'] as String?,
          );
          if (state == null || state == RiskState.unknown) {
            if (!createsListing) say(SHistory.created(e.entity.label));
          } else {
            say(SHistory.riskSet(name, state.label));
          }
        case EntityType.commuteResult:
          say(
            SHistory.commuteSet(name, SHistory.minutes(json?['minutes'] ?? '')),
          );
        case EntityType.fieldClaim:
          if (json != null && !changedFields.contains(json['field_key'])) {
            say(SHistory.claimAdded(_claimText(json)));
          }
        case EntityType.listingContact:
          if (!createdContacts.contains(json?['contact_id'])) {
            say(SHistory.contactLinked(name));
          }
        case EntityType.attachment:
          final original = json?['original_name'] as String?;
          if (original == null && json?['source_url'] != null) {
            say(SHistory.platformImageAdded);
          } else if ((json?['media_type'] as String?)?.startsWith('image/') ??
              false) {
            say(SHistory.imageAdded(original ?? ''));
          } else {
            say(SHistory.attachmentAdded(original ?? e.entity.label));
          }
        case EntityType.distinctPair:
          say(SHistory.distinctPair);
        default:
          say(SHistory.created(name));
      }
      continue;
    }

    if (e.field == 'deleted_at') {
      final restored = e.newValue == null;
      switch (e.entity) {
        case EntityType.lease:
          break;
        case EntityType.commuteResult when !restored:
          say(SHistory.commuteCleared(name));
        case EntityType.fieldClaim when !restored && json != null:
          say(SHistory.claimRemoved(_claimText(json)));
        case EntityType.listingContact when !restored:
          say(SHistory.contactUnlinked(name));
        default:
          say(restored ? SHistory.restored(name) : SHistory.deleted(name));
      }
      continue;
    }

    if (e.field == 'updated_at') continue;

    if (_silentFields.contains(e.field) && e.entity == EntityType.listing) {
      continue;
    }
    if (e.entity == EntityType.listing || e.entity == EntityType.lease) {
      final label =
          fieldSpec(e.field)?.label ?? _listingExtraLabels[e.field] ?? e.field;
      say(
        SHistory.changed(
          label,
          _listingValue(e.field, e.oldValue, lookup),
          _listingValue(e.field, e.newValue, lookup),
        ),
      );
      continue;
    }

    String from() => _otherValue(e.entity, e.field, e.oldValue, lookup);
    String to() => _otherValue(e.entity, e.field, e.newValue, lookup);
    switch ((e.entity, e.field)) {
      case (EntityType.riskCheck, 'state'):
        say(SHistory.changed(name, from(), to()));
      case (EntityType.riskCheck, 'note'):
        say(
          SHistory.changed(
            SHistory.fieldOf(name, SHistory.riskNote),
            from(),
            to(),
          ),
        );
      case (EntityType.commuteResult, 'minutes'):
        say(
          SHistory.changed(
            name,
            SHistory.minutes(e.oldValue ?? ''),
            SHistory.minutes(e.newValue ?? ''),
          ),
        );
      case (EntityType.attachment, 'path'):
        say(SHistory.imageSaved);
      case (EntityType.attachment, 'perceptual_hash'):
        // 和保存到本地记在同一批里时不单独写一行。
        if (!entries.any(
          (o) => o.entityId == e.entityId && o.field == 'path',
        )) {
          say(SHistory.imageHashed);
        }
      case (EntityType.attachment, 'is_cover'):
        say(e.newValue == true ? SHistory.coverSet : SHistory.coverUnset);
      case (EntityType.attachment, 'owner_id'):
        say(SHistory.imageMoved);
      case (EntityType.attachment, 'room'):
        say(
          SHistory.changed(
            SHistory.imageRoom,
            e.oldValue == null
                ? SHistory.none
                : _coded(ImageRoom.values, e.oldValue),
            e.newValue == null
                ? SHistory.none
                : _coded(ImageRoom.values, e.newValue),
          ),
        );
      case (EntityType.attachment, 'caption'):
        say(SHistory.changed(SHistory.imageCaption, from(), to()));
      case (EntityType.fieldClaim, 'verified') when json != null:
        say(
          e.newValue == true
              ? SHistory.claimVerified(_claimText(json))
              : SHistory.claimUnverified(_claimText(json)),
        );
      default:
        final label = SHistory.labels[e.entity.code]?[e.field];
        if (label == null) {
          if (!_silentFields.contains(e.field)) silent[id] = name;
        } else {
          say(SHistory.changed(SHistory.fieldOf(name, label), from(), to()));
        }
    }
  }
  for (final s in silent.entries) {
    if (!spoken.contains(s.key)) lines.add(SHistory.edited(s.value));
  }

  // 相同的说明合并成一行。
  final counts = <String, int>{};
  for (final l in lines) {
    counts[l] = (counts[l] ?? 0) + 1;
  }
  return [
    for (final e in counts.entries)
      e.value == 1 ? e.key : '${e.key} ×${e.value}',
  ];
}
