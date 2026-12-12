import 'package:flutter_test/flutter_test.dart';
import 'package:real_estate_accounting/features/sales/data/sales_models.dart';
import 'package:real_estate_accounting/features/sales/presentation/receipt_pdf.dart';

Payment pay(String id, int no, num amount, String date, {String status = 'approved'}) => Payment.fromMap({
      'id': id, 'receipt_no': no, 'installment_id': 'i', 'amount': amount, 'paid_on': date, 'method': 'cash', 'status': status,
    });

void main() {
  final k = Contract.fromMap({
    'id': 'k', 'customer_id': 'c', 'unit_id': 'u', 'contract_date': '2026-04-10', 'total_price': 1200000, 'down_payment': 400000,
    'installments_count': 24, 'frequency': 'monthly', 'first_due_date': '2026-05-10', 'paid': 631000, 'status': 'approved',
  });
  // الإيصالات اتسجلت النهارده بس تواريخها قديمة، ورقم الإيصال مش بالترتيب
  final all = [
    pay('a', 9, 400000, '2026-04-10'),
    pay('b', 2, 33000, '2026-05-10'),
    pay('c', 3, 33000, '2026-06-10'),
    pay('d', 8, 33000, '2026-11-10'),
    pay('x', 1, 33333.33, '2026-12-12', status: 'rejected'),
  ];
  test('الباقي بعد كل إيصال', () {
    expect(remainingAfterPayment(all[0], k, all), 800000);
    expect(remainingAfterPayment(all[1], k, all), 767000);
    expect(remainingAfterPayment(all[2], k, all), 734000);
    expect(remainingAfterPayment(all[3], k, all), 701000);
  });
  test('إيصال مستني مراجعة بيتحسب على نفسه', () {
    final p = pay('p', 10, 33000, '2026-12-10', status: 'pending');
    expect(remainingAfterPayment(p, k, [...all, p]), 668000);
  });
}
