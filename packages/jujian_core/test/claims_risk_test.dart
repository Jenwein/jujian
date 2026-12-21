import 'package:jujian_core/jujian_core.dart';
import 'package:test/test.dart';

import 'fixtures.dart';

void main() {
  group('字段出处', () {
    test('当前值取经本人核实的最新一条，其次取最新一条', () {
      expect(currentClaim(<FieldClaim>[]), isNull);
      expect(
        currentClaim([
          claim('a', 'monthly_rent', 650000, hour: 1),
          claim('b', 'monthly_rent', 630000, hour: 2),
        ])!.id,
        'b',
      );
      expect(
        currentClaim([
          claim('a', 'monthly_rent', 650000, hour: 1, verified: true),
          claim('b', 'monthly_rent', 630000, hour: 2),
          claim('c', 'monthly_rent', 640000, hour: 0, verified: true),
        ])!.id,
        'a',
      );
    });

    test('取值不同的说法算不一致', () {
      final same = [claim('a', 'floor', 5), claim('b', 'floor', 5, hour: 1)];
      final diff = [...same, claim('c', 'floor', 6, hour: 2)];
      expect(claimsConflict(same), isFalse);
      expect(claimsConflict(diff), isTrue);
      expect(conflictingFields([...diff, claim('d', 'monthly_rent', 1)]), {
        'floor',
      });
    });
  });

  group('风险清单', () {
    test('按出租方类型和出租方式决定适用的项', () {
      List<String> keys(Map<String, Object?> f) => [
        for (final i in applicableRiskItems(listing('l1', f))) i.key,
      ];
      expect(keys({}), hasLength(13));
      expect(keys({}), isNot(contains('sublease_consent')));
      expect(
        keys({'landlord_type': 'sublessor'}),
        contains('sublease_consent'),
      );
      expect(keys({'landlord_type': 'sublet'}), contains('sublease_consent'));
      expect(keys({'landlord_type': 'brand'}), contains('payment_loan'));
      expect(
        keys({'rental_type': 'shared_room'}),
        containsAll(['roommates', 'bathroom_sharing']),
      );
      expect(riskItems, hasLength(17));
    });

    test('合并时取更严重的状态并保留双方备注', () {
      expect(
        worseRiskState(RiskState.ok, RiskState.problem),
        RiskState.problem,
      );
      expect(worseRiskState(RiskState.unknown, RiskState.ok), RiskState.ok);
      expect(
        worseRiskState(RiskState.unknown, RiskState.unknown),
        RiskState.unknown,
      );
      expect(mergeRiskNotes('临街', '有霉味'), '临街\n有霉味');
      expect(mergeRiskNotes('临街', '临街'), '临街');
      expect(mergeRiskNotes(null, ' '), isNull);
    });
  });

  group('未知项', () {
    test('列出未知字段、未知风险项和没填的通勤，并生成不重复的提问', () {
      final ctx = ProjectContext(
        project: project(),
        residents: [resident('r1')],
      );
      final b = bundle(
        'l1',
        fields: {'rental_type': 'whole', 'area_sqm': 78},
        risks: [risk('l1', 'lighting', RiskState.ok)],
      );
      final eval = evaluateListing(b, ctx);
      final keys = eval.unknowns.map((u) => u.key).toSet();
      expect(keys, contains('monthly_rent'));
      expect(keys, contains('noise'));
      expect(keys, contains('r1:0'));
      expect(keys, contains('community_id'));
      expect(keys, isNot(contains('area_sqm')));
      expect(keys, isNot(contains('lighting')));
      expect(keys, isNot(contains('room_kind')), reason: '整租不问房间类型');
      expect(keys, isNot(contains('title')));
      expect(eval.questions.toSet(), hasLength(eval.questions.length));
      expect(eval.questions, contains('月租是多少？'));
      expect(eval.questions.where((q) => q == '整套是几室几厅几卫？'), hasLength(1));
    });

    test('合租单间要问房间和室友的情况', () {
      final ctx = ProjectContext(project: project());
      final eval = evaluateListing(
        bundle('l1', fields: {'rental_type': 'shared_room'}),
        ctx,
      );
      final keys = eval.unknowns.map((u) => u.key).toSet();
      expect(keys, containsAll(['room_kind', 'roommate_count', 'roommates']));
    });
  });
}
