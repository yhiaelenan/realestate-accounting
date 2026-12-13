import 'package:flutter_test/flutter_test.dart';
import 'package:real_estate_accounting/core/whatsapp.dart';

void main() {
  test('أرقام مصرية لصيغة واتساب', () {
    expect(whatsappNumber('01015299593'), '201015299593');
    expect(whatsappNumber('0101 529 9593'), '201015299593');
    expect(whatsappNumber('+20 101 529 9593'), '201015299593');
    expect(whatsappNumber('00201015299593'), '201015299593');
    expect(whatsappNumber('1015299593'), '201015299593');
    expect(whatsappNumber('123'), isNull);
    expect(whatsappNumber(null), isNull);
  });

  test('نص التذكير', () {
    final one = reminderText(customerName: 'عبد الله زقزوق', unitTitle: 'شقة 5', projectName: 'برج النيل',
        items: [ReminderItem(8, DateTime(2026, 12, 10), 33000)]);
    expect(one, contains('أ/ عبد'));
    expect(one, contains('قسط شهر ديسمبر بمبلغ 33,000 جنيه'));
    expect(one, contains('10/12/2026'));
    expect(one, contains('لشقة 5 في برج النيل'));
    expect(one, contains('أجياد'));
    final many = reminderText(customerName: 'محمد', items: [
      ReminderItem(9, DateTime(2027, 1, 10), 33000),
      ReminderItem(8, DateTime(2026, 12, 10), 33000),
    ]);
    expect(many, contains('2 أقساط متأخرة'));
    expect(many, contains('66,000'));
    expect(many.indexOf('ديسمبر') < many.indexOf('يناير'), isTrue);
  });
}
