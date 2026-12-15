import 'dart:typed_data';

import '../../core/xlsx_writer.dart';

num? _n(Object? v) => v == null ? null : (v is num ? v : num.tryParse('$v'));
String? _d(Object? v) => v == null ? null : '$v'.split('T').first;

const _status = {'pending': 'قيد المراجعة', 'approved': 'معتمد', 'rejected': 'مرفوض'};
const _sale = {'available': 'متاحة', 'reserved': 'محجوزة', 'sold': 'مباعة'};
const _freq = {'monthly': 'شهري', 'quarterly': 'ربع سنوي', 'semiannual': 'نصف سنوي', 'annual': 'سنوي'};
const _method = {'cash': 'نقدي', 'bank_transfer': 'تحويل بنكي', 'cheque': 'شيك'};
const _payState = {'paid': 'مدفوع', 'late': 'متأخر', 'partial': 'مدفوع جزء', 'upcoming': 'قادم'};
const _accKind = {'cash': 'خزنة نقدي', 'bank': 'حساب بنك'};
const _ledgerKind = {'expense': 'مصروف', 'income': 'إيراد', 'transfer': 'تحويل (خارج)', 'transfer_in': 'تحويل (داخل)', 'collection': 'تحصيل قسط'};
const _partyKind = {'contractor': 'مقاول', 'supplier': 'مورد'};
const _role = {'entry': 'مدخل بيانات', 'reviewer': 'مراجع'};

/// بيحوّل الجداول لملف Excel مقروء بالعربي (أسماء بدل الأرقام التعريفية)
Uint8List buildExportWorkbook(Map<String, List<Map<String, dynamic>>> t) {
  // الحركات اللي اتلغى اعتمادها (اتعملها استرجاع) مبتطلعش في الملف
  List<Map<String, dynamic>> rows(String k) =>
      (t[k] ?? const <Map<String, dynamic>>[]).where((r) => r['cancelled_at'] == null && !'${r['reject_reason'] ?? ''}'.startsWith('اتلغى بعد الاعتماد')).toList();
  Map<String, Map<String, dynamic>> byId(String k) => {for (final r in rows(k)) '${r['id']}': r};

  final users = {for (final r in rows('profiles')) '${r['id']}': r['full_name']};
  final projects = byId('projects');
  final contracts = byId('contracts_view');
  final installments = byId('installments_view');
  final accounts = byId('account_balances');
  final parties = byId('parties_view');
  String? proj(Object? id) => projects['$id']?['name'] as String?;
  String? user(Object? id) => users['$id'] as String?;
  String? acc(Object? id) => accounts['$id']?['name'] as String?;

  final sheets = <XlsxSheet>[
    XlsxSheet('المشاريع', ['المشروع', 'الموقع', 'ملاحظات', 'الحالة', 'أضافه', 'تاريخ الإضافة'], [
      for (final r in rows('projects'))
        [r['name'], r['location'], r['notes'], _status[r['status']], user(r['created_by']), _d(r['created_at'])],
    ]),
    XlsxSheet('الوحدات', ['المشروع', 'العمارة', 'الدور', 'رقم الوحدة', 'النوع', 'المساحة م²', 'السعر', 'حالة البيع', 'الحالة', 'أضافه'], [
      for (final r in rows('units'))
        [proj(r['project_id']), r['building'], r['floor'], r['unit_number'], r['unit_type'], _n(r['area']), _n(r['price']), _sale[r['sale_state']], _status[r['status']], user(r['created_by'])],
    ]),
    XlsxSheet('العملاء', ['الاسم', 'الموبايل', 'الرقم القومي', 'العنوان', 'عدد العقود', 'متأخرات', 'الحالة', 'ملاحظات'], [
      for (final r in rows('customers_view'))
        [r['full_name'], r['phone'], r['national_id'], r['address'], _n(r['contracts_count']), _n(r['late_amount']), _status[r['status']], r['notes']],
    ]),
    XlsxSheet('العقود', ['العميل', 'الوحدة', 'المشروع', 'تاريخ العقد', 'سعر البيع', 'المقدم', 'عدد الأقساط', 'النظام', 'أول قسط', 'المدفوع', 'الباقي', 'المتأخر', 'القسط الجاي', 'الحالة'], [
      for (final r in rows('contracts_view'))
        [
          r['customer_name'], r['unit_title'], r['project_name'], _d(r['contract_date']), _n(r['total_price']), _n(r['down_payment']),
          _n(r['installments_count']), _freq[r['frequency']], _d(r['first_due_date']), _n(r['paid']),
          (_n(r['total_price']) ?? 0) - (_n(r['paid']) ?? 0), _n(r['late_amount']), _d(r['next_due_date']), _status[r['status']],
        ],
    ]),
    XlsxSheet('الأقساط', ['العميل', 'الوحدة', 'القسط', 'تاريخ الاستحقاق', 'القيمة', 'المدفوع', 'الباقي', 'مستني مراجعة', 'الحالة'], [
      for (final r in rows('installments_view'))
        [
          contracts['${r['contract_id']}']?['customer_name'], contracts['${r['contract_id']}']?['unit_title'],
          r['seq'] == 0 ? 'المقدم' : 'القسط ${r['seq']}', _d(r['due_date']), _n(r['amount']), _n(r['paid']),
          (_n(r['amount']) ?? 0) - (_n(r['paid']) ?? 0), _n(r['pending_amount']), _payState[r['pay_state']],
        ],
    ]),
    XlsxSheet('التحصيلات', ['رقم الإيصال', 'العميل', 'الوحدة', 'القسط', 'المبلغ', 'التاريخ', 'طريقة الدفع', 'الخزنة', 'الحالة', 'سجّله', 'ملاحظات'], [
      for (final r in rows('payments'))
        () {
          final inst = installments['${r['installment_id']}'];
          final k = contracts['${inst?['contract_id']}'];
          return [
            _n(r['receipt_no']), k?['customer_name'], k?['unit_title'],
            inst == null ? null : (inst['seq'] == 0 ? 'المقدم' : 'القسط ${inst['seq']}'),
            _n(r['amount']), _d(r['paid_on']), _method[r['method']], acc(r['account_id']), _status[r['status']], user(r['created_by']), r['notes'],
          ];
        }(),
    ]),
    XlsxSheet('الخزن والبنوك', ['الاسم', 'النوع', 'الرصيد الافتتاحي', 'الرصيد المعتمد', 'مستني مراجعة', 'شغّالة'], [
      for (final r in rows('account_balances'))
        [r['name'], _accKind[r['kind']], _n(r['opening_balance']), _n(r['balance']), _n(r['pending_amount']), r['is_active'] == true],
    ]),
    XlsxSheet('دفتر الخزنة', ['التاريخ', 'الخزنة', 'النوع', 'البند', 'المقاول/المورد', 'داخل', 'خارج', 'المشروع', 'التفاصيل', 'الحالة', 'سجّله'], [
      for (final r in rows('ledger_view'))
        () {
          final s = _n(r['signed_amount']) ?? 0;
          return [
            _d(r['entry_date']), acc(r['account_id']), _ledgerKind[r['kind']], r['category'], r['party_name'],
            s > 0 ? s : null, s < 0 ? -s : null, proj(r['project_id']), r['description'], _status[r['status']], user(r['created_by']),
          ];
        }(),
    ]),
    XlsxSheet('المقاولين والموردين', ['الاسم', 'النوع', 'التخصص', 'الموبايل', 'المستخلصات المعتمدة', 'المدفوع', 'الباقي له', 'الحالة', 'ملاحظات'], [
      for (final r in rows('parties_view'))
        [r['name'], _partyKind[r['kind']], r['specialty'], r['phone'], _n(r['claims_total']), _n(r['paid_total']), _n(r['balance']), _status[r['status']], r['notes']],
    ]),
    XlsxSheet('المستخلصات والفواتير', ['المقاول/المورد', 'الرقم', 'التاريخ', 'المشروع', 'البيان', 'الإجمالي', 'الخصم', 'الصافي', 'الحالة', 'سجّله'], [
      for (final r in rows('claims'))
        [
          parties['${r['party_id']}']?['name'], r['claim_no'], _d(r['claim_date']), proj(r['project_id']), r['description'],
          _n(r['gross_amount']), _n(r['deductions']), _n(r['net_amount']), _status[r['status']], user(r['created_by']),
        ],
    ]),
    XlsxSheet('المستخدمين', ['الاسم', 'الدور'], [
      for (final r in rows('profiles')) [r['full_name'], _role[r['role']]],
    ]),
  ];
  return buildXlsx(sheets);
}
