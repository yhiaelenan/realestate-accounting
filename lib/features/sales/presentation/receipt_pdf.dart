import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../../core/config.dart';
import '../../../core/formatters.dart';
import '../../../core/review_status.dart';
import '../../../core/tafqeet.dart';
import '../data/sales_models.dart';

const _teal = PdfColor.fromInt(0xFF0F766E);
const _grey = PdfColor.fromInt(0xFF64748B);
const _line = PdfColor.fromInt(0xFFE2E8F0);
const _amber = PdfColor.fromInt(0xFFD97706);

pw.ThemeData? _theme;

Future<pw.ThemeData> _loadTheme() async {
  if (_theme != null) return _theme!;
  Future<pw.Font> f(String name) async => pw.Font.ttf(await rootBundle.load('assets/fonts/$name.ttf'));
  _theme = pw.ThemeData.withFont(
    base: await f('NotoSansArabic_400Regular'),
    bold: await f('NotoSansArabic_700Bold'),
    fontFallback: [await f('NotoSans_400Regular')],
  );
  return _theme!;
}

/// إيصال استلام نقدية لقسط (A5) — بيرجع بايتات الـ PDF
Future<Uint8List> buildReceiptPdf(Payment p, Contract k) async {
  final doc = pw.Document(theme: await _loadTheme(), title: 'إيصال ${p.receiptNo}', author: AppConfig.companyName);
  final provisional = p.status != ReviewStatus.approved;
  final remainingAfter = k.remaining - (provisional ? p.amount : 0);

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
Future<void> shareReceipt(Payment p, Contract k) async {
  final bytes = await buildReceiptPdf(p, k);
  await Printing.sharePdf(bytes: bytes, filename: 'receipt-${p.receiptNo}.pdf');
}
