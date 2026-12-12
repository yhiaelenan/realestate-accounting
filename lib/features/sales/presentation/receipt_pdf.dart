import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../core/config.dart';
import '../../../core/pdf_kit.dart';
import '../../../core/share/file_share.dart';
import '../../../core/formatters.dart';
import '../../../core/review_status.dart';
import '../../../core/tafqeet.dart';
import '../data/sales_models.dart';

const _teal = pdfTeal;
const _grey = pdfGrey;
const _line = pdfLine;
const _amber = pdfAmber;

/// إيصال استلام نقدية لقسط (A5) — بيرجع بايتات الـ PDF
/// [all] = كل تحصيلات العقد، علشان "الباقي" يتحسب وقت الإيصال ده مش النهارده
Future<Uint8List> buildReceiptPdf(Payment p, Contract k, {List<Payment> all = const []}) async {
  final doc = pw.Document(theme: await loadPdfTheme(), title: 'إيصال ${p.receiptNo}', author: AppConfig.companyName);
  final provisional = p.status != ReviewStatus.approved;
  final remainingAfter = remainingAfterPayment(p, k, all);

  pw.Widget row(String label, String value, {bool bold = false}) => pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 2.5),
        child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.SizedBox(width: 95, child: pw.Text(label, style: const pw.TextStyle(color: _grey, fontSize: 10.5))),
          pw.Expanded(
            child: pw.Text(value, style: pw.TextStyle(fontSize: 11.5, fontWeight: bold ? pw.FontWeight.bold : null)),
          ),
        ]),
      );

  doc.addPage(pw.Page(
    pageFormat: PdfPageFormat.a5,
    textDirection: pw.TextDirection.rtl,
    margin: const pw.EdgeInsets.fromLTRB(26, 24, 26, 20),
    build: (_) => pw.Stack(children: [
      if (provisional)
        pw.Center(
          child: pw.Transform.rotateBox(
            angle: 0.5,
            child: pw.Opacity(
              opacity: 0.12,
              child: pw.Text('مبدئي - لم يعتمد بعد', style: pw.TextStyle(fontSize: 38, fontWeight: pw.FontWeight.bold, color: _amber)),
            ),
          ),
        ),
      pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
        // الهيدر
        pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Expanded(
            child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              pw.Text(AppConfig.companyName, style: pw.TextStyle(fontSize: 17, fontWeight: pw.FontWeight.bold, color: _teal)),
              if (AppConfig.companyInfo.isNotEmpty)
                pw.Text(AppConfig.companyInfo, style: const pw.TextStyle(fontSize: 9.5, color: _grey)),
            ]),
          ),
          pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
            pw.Text('إيصال استلام نقدية', style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold)),
            pw.Text('رقم ${p.receiptNo}', style: pw.TextStyle(fontSize: 12, color: _teal, fontWeight: pw.FontWeight.bold)),
          ]),
        ]),
        pw.SizedBox(height: 10),
        pw.Container(height: 2, color: _teal),
        pw.SizedBox(height: 10),

        // المبلغ
        pw.Container(
          padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: pw.BoxDecoration(
            color: const PdfColor.fromInt(0xFFF0FDFA),
            border: pw.Border.all(color: _teal, width: 0.8),
            borderRadius: pw.BorderRadius.circular(8),
          ),
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Text('المبلغ المستلم', style: const pw.TextStyle(fontSize: 10, color: _grey)),
            pw.Text(formatMoney(p.amount), style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold, color: _teal)),
            pw.SizedBox(height: 2),
            pw.Text(amountInWords(p.amount), style: const pw.TextStyle(fontSize: 10.5)),
          ]),
        ),
        pw.SizedBox(height: 8),

        row('استلمنا من', k.customerName ?? p.customerName ?? '', bold: true),
        row('وذلك عن', '${p.installmentLabel} من ثمن ${k.unitTitle ?? 'الوحدة'}'),
        if ((k.projectName ?? '').isNotEmpty) row('المشروع', k.projectName!),
        row('طريقة الدفع', p.method.label),
        row('تاريخ الاستلام', formatDate(p.paidOn)),
        if ((p.notes ?? '').isNotEmpty) row('ملاحظات', p.notes!),
        pw.SizedBox(height: 8),
        pw.Container(height: 0.8, color: _line),
        pw.SizedBox(height: 4),
        row('إجمالي العقد', formatMoney(k.totalPrice)),
        row('الباقي على العميل', formatMoney(remainingAfter < 0 ? 0 : remainingAfter), bold: true),
        if (provisional)
          pw.Padding(
            padding: const pw.EdgeInsets.only(top: 6),
            child: pw.Text('هذا الإيصال مبدئي، ويصبح نهائيًا بعد اعتماد الإدارة.',
                style: const pw.TextStyle(fontSize: 9.5, color: _amber)),
          ),
        pw.Spacer(),

        // التوقيعات
        pw.Row(children: [
          pw.Expanded(child: _signature('المستلم', p.creatorName ?? '')),
          pw.SizedBox(width: 24),
          pw.Expanded(child: _signature('توقيع العميل', '')),
        ]),
        pw.SizedBox(height: 10),
        pw.Text('صدر من برنامج الحسابات • ${formatDate(DateTime.now())}',
            textAlign: pw.TextAlign.center, style: const pw.TextStyle(fontSize: 8, color: _grey)),
      ]),
    ]),
  ));
  return doc.save();
}

pw.Widget _signature(String label, String name) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
      pw.SizedBox(height: 20, child: pw.Text(name, textAlign: pw.TextAlign.center, style: const pw.TextStyle(fontSize: 10))),
      pw.Container(height: 0.8, color: _grey),
      pw.SizedBox(height: 3),
      pw.Text(label, textAlign: pw.TextAlign.center, style: const pw.TextStyle(fontSize: 9.5, color: _grey)),
    ]);

/// بيفتح قايمة المشاركة (واتساب وغيره) على الموبايل، وبينزّل الملف على الويب
/// الباقي على العميل بعد الدفعة دي بالظبط: السعر − (المقدم والأقساط المعتمدة اللي قبلها + الدفعة دي)
num remainingAfterPayment(Payment p, Contract k, List<Payment> all) {
  if (all.isEmpty) return k.remaining - (p.status == ReviewStatus.approved ? 0 : p.amount);
  bool upTo(Payment x) {
    final c = x.paidOn.compareTo(p.paidOn);
    return c < 0 || (c == 0 && x.receiptNo <= p.receiptNo);
  }

  final before = all
      .where((x) => x.id != p.id && x.status == ReviewStatus.approved && upTo(x))
      .fold<num>(0, (s, x) => s + x.amount);
  final r = k.totalPrice - before - p.amount;
  return r < 0 ? 0 : r;
}

Future<void> shareReceipt(Payment p, Contract k, {List<Payment> all = const []}) async {
  final bytes = await buildReceiptPdf(p, k, all: all);
  await shareFile(bytes, 'receipt-${p.receiptNo}.pdf', pdfMime);
}
