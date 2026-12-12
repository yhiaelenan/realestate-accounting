import 'package:flutter_test/flutter_test.dart';
import 'package:real_estate_accounting/core/tafqeet.dart';

void main() {
  test('أرقام صغيرة', () {
    expect(numberToArabicWords(1), 'واحد');
    expect(numberToArabicWords(11), 'أحد عشر');
    expect(numberToArabicWords(21), 'واحد وعشرون');
    expect(numberToArabicWords(100), 'مائة');
    expect(numberToArabicWords(205), 'مائتان وخمسة');
  });

  test('آلاف وملايين', () {
    expect(numberToArabicWords(1000), 'ألف');
    expect(numberToArabicWords(2000), 'ألفان');
    expect(numberToArabicWords(3000), 'ثلاثة آلاف');
    expect(numberToArabicWords(40000), 'أربعون ألف');
    expect(numberToArabicWords(125000), 'مائة وخمسة وعشرون ألف');
    expect(numberToArabicWords(1250000), 'مليون ومائتان وخمسون ألف');
    expect(numberToArabicWords(7500000), 'سبعة ملايين وخمسمائة ألف');
  });

  test('المبلغ كامل', () {
    expect(amountInWords(40000), 'فقط أربعون ألف جنيه مصري لا غير');
    expect(amountInWords(133333.33), 'فقط مائة وثلاثة وثلاثون ألف وثلاثمائة وثلاثة وثلاثون جنيه مصري وثلاثة وثلاثون قرش لا غير');
  });
}
