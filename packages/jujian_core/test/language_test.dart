import 'package:jujian_core/jujian_core.dart';
import 'package:test/test.dart';

final _cjk = RegExp('[\u3000-\u303f\u4e00-\u9fff\uff00-\uffef]');

void main() {
  test('默认用中文，指定语言时只在那段代码里生效', () {
    expect(tr('保存', 'Save'), '保存');
    expect(withLanguage(AppLanguage.en, () => tr('保存', 'Save')), 'Save');
    expect(tr('保存', 'Save'), '保存');
  });

  test('目录和取值集合都有英文写法', () {
    withLanguage(AppLanguage.en, () {
      final texts = <String?>[
        for (final f in listingFields) ...[
          f.label,
          f.unit,
          f.defaultQuestion,
          for (final v in f.values ?? const <Coded>[]) v.label,
        ],
        for (final f in criterionFields) ...[
          f.label,
          f.unit,
          for (final v in f.values ?? const <Coded>[]) v.label,
        ],
        for (final r in riskItems) ...[r.label, r.question],
        for (final v in <Coded>[
          ...ProjectStatus.values,
          ...CommuteMode.values,
          ...CriterionKind.values,
          ...CriterionOp.values,
          ...Heating.values,
          ...ListingStatus.values,
          ...Availability.values,
          ...ContactRole.values,
          ...RiskState.values,
          ...ImageRoom.values,
        ])
          v.label,
        for (final v in Verdict.values) v.label,
        for (final v in EntityType.values) v.label,
        for (final v in FieldGroup.values) v.label,
        for (final v in DuplicateTier.values) v.label,
      ];
      expect([
        for (final t in texts)
          if (t != null && _cjk.hasMatch(t)) t,
      ], isEmpty);
    });
  });

  test('取值的中文名在英文界面下仍然认得', () {
    expect(
      withLanguage(
        AppLanguage.en,
        () => lookupCoded(RentalType.values, RentalType.whole.zhLabel),
      ),
      RentalType.whole,
    );
  });
}
