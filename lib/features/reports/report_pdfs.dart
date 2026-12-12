import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../core/pdf_kit.dart';
import '../../core/review_status.dart';
import '../parties/data/party_models.dart';
import '../sales/data/sales_models.dart';
import '../treasury/data/treasury_models.dart';
import 'data/reports_models.dart';

/// الأرقام اللي فيها مسافات بتتلخبط في الـ PDF العربي، فبنشيل المسافات
String? _phone(String? p) => p?.replaceAll(' ', '');

String _status(ReviewStatus s) => s == ReviewStatus.approved ? '' : s.label;

pw.Widget _note(String t) => pw.Padding(
      padding: const pw.EdgeInsets.only(top: 6),
      child: pw.Text(t, style: const pw.TextStyle(fontSize: 8.5, color: pdfGrey)),
    );

// ------------------------------------------------------------ كشف حساب عميل
class ContractStatement {
  final Contract contract;
  final List<Installment> installments;
  final List<Payment> payments;
  ContractStatement(this.contract, this.installments, this.payments);
}

Future<Uint8List> customerStatementPdf(Customer c, List<ContractStatement> contracts) {
  final total = contracts.fold<num>(0, (s, k) => s + k.contract.totalPrice);
  final paid = contracts.fold<num>(0, (s, k) => s + k.contract.paid);
  final late = contracts.fold<num>(0, (s, k) => s + k.contract.lateAmount);
  return buildReportPdf('كشف حساب عميل', subtitle: c.fullName, () => [
        pw.Text([c.fullName, if ((c.phone ?? '').isNotEmpty) 'موبايل: ${_phone(c.phone)}', if ((c.nationalId ?? '').isNotEmpty) 'رقم قومي: ${c.nationalId}'].join('   •   '),
            style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold)),
        pw.SizedBox(height: 8),
        pdfStats([('إجمالي العقود', total, null), ('المدفوع', paid, pdfGreen), ('الباقي', total - paid, null), ('المتأخر', late, late > 0 ? pdfRed : null)]),
        for (final k in contracts) ...[
          pdfSectionTitle('${k.contract.unitTitle ?? ''} • ${k.contract.projectName ?? ''}'),
          pw.Text(
            'تاريخ العقد ${pdfDate(k.contract.contractDate)} • السعر ${pdfMoney(k.contract.totalPrice)} • المقدم ${pdfMoney(k.contract.downPayment)}'
            ' • ${k.contract.installmentsCount} قسط ${k.contract.frequency.label}${k.contract.status == ReviewStatus.approved ? '' : ' • ${k.contract.status.label}'}',
            style: const pw.TextStyle(fontSize: 9),
          ),
          pw.SizedBox(height: 5),
          if (k.installments.isNotEmpty)
            pdfTable(
              ['القسط', 'تاريخ الاستحقاق', 'القيمة', 'المدفوع', 'الباقي', 'الحالة'],
              [for (final i in k.installments) [i.label, i.dueDate, i.amount, i.paid, i.amount - i.paid, i.payState.label]],
              numeric: {2, 3, 4},
              totalRow: [
                'الإجمالي', null,
                k.installments.fold<num>(0, (s, i) => s + i.amount),
                k.installments.fold<num>(0, (s, i) => s + i.paid),
                k.installments.fold<num>(0, (s, i) => s + i.amount - i.paid), null,
              ],
              flex: {0: 0.9, 1: 1.2, 5: 0.9},
            ),
          if (k.payments.isNotEmpty) ...[
            pw.SizedBox(height: 6),
            pw.Text('الإيصالات', style: pw.TextStyle(fontSize: 9.5, fontWeight: pw.FontWeight.bold)),
            pw.SizedBox(height: 3),
            pdfTable(
              ['رقم الإيصال', 'التاريخ', 'عن', 'الطريقة', 'المبلغ', 'ملاحظة'],
              [for (final p in k.payments) [p.receiptNo, p.paidOn, p.installmentLabel, p.method.label, p.amount, _status(p.status)]],
              numeric: {4},
              flex: {0: 0.8, 2: 0.9, 3: 0.9},
            ),
          ],
        ],
        _note('الأرقام المعتمدة بس هي اللي بتتحسب في المدفوع والمتأخر.'),
      ]);
}

// ------------------------------------------------------------ كشف حساب مقاول/مورد
Future<Uint8List> partyStatementPdf(Party p, List<Claim> claims, List<PartyPayment> payments) {
  final approvedClaims = claims.where((c) => c.status == ReviewStatus.approved).toList()..sort((a, b) => a.date.compareTo(b.date));
  final approvedPays = payments.where((x) => x.status == ReviewStatus.approved).toList()..sort((a, b) => a.date.compareTo(b.date));
  // كشف حساب بالترتيب: مستخلص (له) ودفعة (عليه) ورصيد متحرك
  final moves = <(DateTime, String, num, num)>[
    for (final c in approvedClaims) (c.date, '${p.kind.claimLabel}${c.claimNo == null ? '' : ' ${c.claimNo}'} • ${c.description ?? ''}', c.netAmount, 0),
    for (final x in approvedPays) (x.date, 'دفعة${x.accountName == null ? '' : ' من ${x.accountName}'}${(x.description ?? '').isEmpty ? '' : ' • ${x.description}'}', 0, x.amount),
  ]..sort((a, b) => a.$1.compareTo(b.$1));
  num running = 0;
  final rows = <List<Object?>>[];
  for (final m in moves) {
    running += m.$3 - m.$4;
    rows.add([m.$1, m.$2, m.$3 == 0 ? null : m.$3, m.$4 == 0 ? null : m.$4, running]);
  }
  final pendingClaims = claims.where((c) => c.status == ReviewStatus.pending).fold<num>(0, (s, c) => s + c.netAmount);
  final pendingPays = payments.where((x) => x.status == ReviewStatus.pending).fold<num>(0, (s, x) => s + x.amount);
  return buildReportPdf('كشف حساب ${p.kind.label}', subtitle: p.name, () => [
        pw.Text([p.name, p.kind.label, if ((p.specialty ?? '').isNotEmpty) p.specialty!, if ((p.phone ?? '').isNotEmpty) _phone(p.phone)!].join('   •   '),
            style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold)),
        pw.SizedBox(height: 8),
        pdfStats([(p.kind.claimsLabel, p.claimsTotal, null), ('المدفوع', p.paidTotal, pdfGreen), (p.balance >= 0 ? 'الباقي له' : 'واخد مقدم', p.balance.abs(), p.balance > 0 ? pdfRed : pdfGreen)]),
        pdfSectionTitle('الحركة'),
        if (rows.isEmpty)
          pw.Text('مفيش حركات معتمدة', style: const pw.TextStyle(fontSize: 9, color: pdfGrey))
        else
          pdfTable(['التاريخ', 'البيان', 'له', 'اتدفع', 'الرصيد'], rows, numeric: {2, 3, 4}, flex: {0: 1.1, 1: 3}),
        if (pendingClaims > 0 || pendingPays > 0)
          _note('مستني مراجعة (مش محسوب فوق): ${pendingClaims > 0 ? '${p.kind.claimsLabel} ${pdfMoney(pendingClaims)}' : ''}'
              '${pendingClaims > 0 && pendingPays > 0 ? ' • ' : ''}${pendingPays > 0 ? 'دفعات ${pdfMoney(pendingPays)}' : ''}'),
      ]);
}

// ------------------------------------------------------------ المتأخرات
Future<Uint8List> latePdf(List<DueItem> items) {
  final total = items.fold<num>(0, (s, i) => s + i.remaining);
  final customers = items.map((i) => i.customerName).toSet().length;
  return buildReportPdf('تقرير المتأخرات', subtitle: '$customers عميل • ${items.length} قسط', () => [
        pdfStats([('إجمالي المتأخر', total, pdfRed)]),
        pw.SizedBox(height: 8),
        pdfTable(
          ['العميل', 'الموبايل', 'الوحدة', 'القسط', 'كان مستحق', 'متأخر', 'المبلغ'],
          [for (final i in items) [i.customerName, _phone(i.phone), '${i.unitTitle}${i.projectName == null ? '' : ' • ${i.projectName}'}', i.label, i.dueDate, '${i.daysLate} يوم', i.remaining]],
          numeric: {6},
          totalRow: ['الإجمالي', null, null, null, null, null, total],
          flex: {0: 1.5, 1: 1.2, 2: 2, 3: 0.8, 4: 1.1, 5: 0.8, 6: 1},
        ),
      ]);
}

// ------------------------------------------------------------ كشف الخزنة لفترة
Future<Uint8List> treasuryStatementPdf({
  required String title,
  required DateTime from,
  required DateTime to,
  required num opening,
  required List<LedgerEntry> entries,
  required String Function(String id) accountName,
  required bool showAccount,
}) {
  num running = opening;
  final rows = <List<Object?>>[];
  for (final e in entries) {
    running += e.signedAmount;
    rows.add([
      e.date,
      if (showAccount) accountName(e.accountId),
      [e.title, if ((e.description ?? '').isNotEmpty) e.description!].join(' • '),
      e.signedAmount > 0 ? e.signedAmount : null,
      e.signedAmount < 0 ? -e.signedAmount : null,
      running,
    ]);
  }
  final inSum = entries.where((e) => e.signedAmount > 0).fold<num>(0, (s, e) => s + e.signedAmount);
  final outSum = entries.where((e) => e.signedAmount < 0).fold<num>(0, (s, e) => s - e.signedAmount);
  final headers = ['التاريخ', if (showAccount) 'الخزنة', 'البيان', 'داخل', 'خارج', 'الرصيد'];
  final o = showAccount ? 1 : 0;
  return buildReportPdf(title, subtitle: 'من ${pdfDate(from)} إلى ${pdfDate(to)}', () => [
        pdfStats([('رصيد أول المدة', opening, null), ('الداخل', inSum, pdfGreen), ('الخارج', outSum, pdfRed), ('رصيد آخر المدة', opening + inSum - outSum, pdfTeal)]),
        pw.SizedBox(height: 8),
        if (rows.isEmpty)
          pw.Text('مفيش حركات معتمدة في الفترة دي', style: const pw.TextStyle(fontSize: 9, color: pdfGrey))
        else
          pdfTable(headers, rows,
              numeric: {2 + o, 3 + o, 4 + o},
              totalRow: ['الإجمالي', if (showAccount) null, null, inSum, outSum, opening + inSum - outSum],
              flex: {0: 1.1, if (showAccount) 1: 1.1, 1 + o: 3}),
        _note('الكشف فيه الحركات المعتمدة بس. التحويل بين خزنتين بيظهر في الاتنين.'),
      ]);
}

// ------------------------------------------------------------ المشاريع والمصروفات
Future<Uint8List> projectsPdf(List<ProjectSummary> projects, List<ExpenseRow> expenses, Map<String, String> projectNames) {
  final byCategory = <String, num>{};
  final byProjectCategory = <String, Map<String, num>>{};
  for (final e in expenses) {
    byCategory[e.category] = (byCategory[e.category] ?? 0) + e.total;
    final pk = e.projectId == null ? 'عام' : (projectNames[e.projectId] ?? '—');
    final m = byProjectCategory.putIfAbsent(pk, () => {});
    m[e.category] = (m[e.category] ?? 0) + e.total;
  }
  final cats = byCategory.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
  num sum(num Function(ProjectSummary) f) => projects.fold<num>(0, (s, p) => s + f(p));
  return buildReportPdf('تقرير المشاريع', landscape: true, () => [
        pdfStats([
          ('إجمالي المبيعات', sum((p) => p.salesTotal), null),
          ('المحصّل', sum((p) => p.collected), pdfGreen),
          ('الباقي على العملاء', sum((p) => p.remainingSales), null),
          ('المتأخر', sum((p) => p.lateAmount), pdfRed),
          ('المصروف على المشاريع', sum((p) => p.expenses), pdfRed),
        ]),
        pdfSectionTitle('ملخص كل مشروع'),
        pdfTable(
          ['المشروع', 'الوحدات', 'مباع', 'محجوز', 'متاح', 'المبيعات', 'المحصّل', 'الباقي', 'المتأخر', 'المصروف', 'المستخلصات', 'صافي النقدية'],
          [
            for (final p in projects)
              [p.name, p.unitsTotal, p.unitsSold, p.unitsReserved, p.unitsAvailable, p.salesTotal, p.collected, p.remainingSales, p.lateAmount, p.expenses, p.claimsTotal, p.net],
          ],
          numeric: {5, 6, 7, 8, 9, 10, 11},
          totalRow: [
            'الإجمالي', sum((p) => p.unitsTotal), sum((p) => p.unitsSold), sum((p) => p.unitsReserved), sum((p) => p.unitsAvailable),
            sum((p) => p.salesTotal), sum((p) => p.collected), sum((p) => p.remainingSales), sum((p) => p.lateAmount),
            sum((p) => p.expenses), sum((p) => p.claimsTotal), sum((p) => p.net),
          ],
          flex: {0: 1.6, 1: 0.6, 2: 0.5, 3: 0.5, 4: 0.5},
        ),
        _note('صافي النقدية = المحصّل + الإيرادات الأخرى − المصروف المعتمد على المشروع.'),
        if (cats.isNotEmpty) ...[
          pdfSectionTitle('المصروف حسب البند'),
          pdfTable(
            ['البند', ...byProjectCategory.keys, 'الإجمالي'],
            [
              for (final c in cats) [c.key, for (final pk in byProjectCategory.keys) byProjectCategory[pk]![c.key], c.value],
            ],
            numeric: {for (var i = 1; i <= byProjectCategory.length + 1; i++) i},
            totalRow: [
              'الإجمالي',
              for (final pk in byProjectCategory.keys) byProjectCategory[pk]!.values.fold<num>(0, (s, v) => s + v),
              cats.fold<num>(0, (s, c) => s + c.value),
            ],
            flex: {0: 1.4},
          ),
        ],
      ]);
}

/// للاستخدام في الواجهة: لون الحالة في الـ PDF
PdfColor statusColor(ReviewStatus s) => s == ReviewStatus.approved ? pdfGreen : (s == ReviewStatus.rejected ? pdfRed : pdfAmber);
