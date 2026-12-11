import 'package:intl/intl.dart';

final _money = NumberFormat('#,##0.##', 'en');
final _number = NumberFormat('#,##0.##', 'en');

String formatMoney(num value) => '${_money.format(value)} ج.م';
String formatNumber(num value) => _number.format(value);

/// بيتأكد إن النص رقم موجب (أو صفر لو allowZero) بحد أقصى رقمين عشريين.
/// المبالغ بتتبعت لقاعدة البيانات كنص علشان متحصلش أخطاء كسور الـ double.
String? validateAmount(String? value, {bool allowZero = true}) {
  final v = (value ?? '').trim().replaceAll(',', '');
  if (v.isEmpty) return 'مطلوب';
  if (!RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(v)) return 'رقم غير صحيح';
  final n = num.parse(v);
  if (!allowZero && n == 0) return 'لازم يكون أكبر من صفر';
  return null;
}

String cleanAmount(String value) => value.trim().replaceAll(',', '');

