import 'package:flutter_test/flutter_test.dart';
import 'package:real_estate_accounting/core/formatters.dart';

void main() {
  test('validateAmount', () {
    expect(validateAmount('1250000'), isNull);
    expect(validateAmount('1,250,000.50'), isNull);
    expect(validateAmount('0', allowZero: false), isNotNull);
    expect(validateAmount('-5'), isNotNull);
    expect(validateAmount('12.345'), isNotNull);
    expect(validateAmount(''), isNotNull);
  });

  test('formatMoney', () {
    expect(formatMoney(1250000.5), '1,250,000.5 ج.م');
  });
}
