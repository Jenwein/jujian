import 'package:jujian_core/jujian_core.dart';
import 'package:test/test.dart';

void main() {
  test('付款周期用日付、月付、季付、半年付、年付的叫法', () {
    expect(
      [for (final m in standardPayCycles) payCycleLabel(m)],
      ['日付', '月付', '季付', '半年付', '年付'],
    );
    expect(payCycleLabel(2), '2 个月一付');
    expect(fieldSpec('pay_cycle_months')!.format(3), '季付');
    expect(fieldSpec('pay_cycle_months')!.format(2), '2 个月一付');
  });

  test('导入时付款周期既可以写月数也可以写叫法', () {
    Object? cycle(Object v) => normalizeDraft({
      'title': '甲',
      'lease': {'pay_cycle_months': v},
    }).lease['pay_cycle_months'];
    expect(cycle('季付'), 3);
    expect(cycle('日付'), 0);
    expect(cycle('半年付'), 6);
    expect(cycle(2), 2);
    expect(cycle('2'), 2);
  });
}
