import 'package:jujian_core/jujian_core.dart';
import 'package:test/test.dart';

void main() {
  test('清单里的城市代码和名称不重复，代码是六位数字', () {
    expect({for (final c in cities) c.code}, hasLength(cities.length));
    expect({for (final c in cities) c.name}, hasLength(cities.length));
    expect(cities.every((c) => RegExp(r'^\d{6}$').hasMatch(c.code)), isTrue);
    expect(cities.length, greaterThan(330));
  });

  test('按名称找城市，带不带“市”字都可以', () {
    expect(findCity('上海市')?.code, '310000');
    expect(findCity(' 上海 ')?.districts, contains('浦东新区'));
    expect(findCity('不存在的地方'), isNull);
    expect(findCity(null), isNull);
  });

  test('按名称、拼音和首字母搜索', () {
    expect(searchCities('深').first.name, '深圳');
    expect(searchCities('Shenz').first.name, '深圳');
    expect(searchCities('cq').first.name, '重庆');
    expect(
      searchCities('浙江').map((c) => c.name),
      containsAll(['杭州', '宁波', '温州']),
    );
    expect(searchCities(''), hasLength(cities.length));
    expect(searchCities('没有这个地方'), isEmpty);
  });
}
