import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'config.dart';
import 'formatters.dart';

const pdfTeal = PdfColor.fromInt(0xFF0F766E);
const pdfGrey = PdfColor.fromInt(0xFF64748B);
const pdfLine = PdfColor.fromInt(0xFFE2E8F0);
const pdfRed = PdfColor.fromInt(0xFFDC2626);
const pdfGreen = PdfColor.fromInt(0xFF16A34A);
const pdfAmber = PdfColor.fromInt(0xFFD97706);

pw.ThemeData? _theme;

Future<pw.ThemeData> loadPdfTheme() async {
  if (_theme != null) return _theme!;
  Future<pw.Font> f(String name) async => pw.Font.ttf(await rootBundle.load('assets/fonts/$name.ttf'));
  _theme = pw.ThemeData.withFont(
    base: await f('NotoSansArabic_400Regular'),
    bold: await f('NotoSansArabic_700Bold'),
    fontFallback: [await f('NotoSans_400Regular')],
  );
  return _theme!;
}

const _months = ['يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو', 'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر'];
String pdfDate(DateTime? d) => d == null ? '—' : '${d.day} ${_months[d.month - 1]} ${d.year}';
String pdfMoney(num v) => formatNumber(v);

/// هيدر التقارير: اسم الشركة + عنوان التقرير + تاريخ الطباعة
pw.Widget pdfHeader(String title, {String? subtitle}) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
      pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Expanded(
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Text(AppConfig.companyName, style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold, color: pdfTeal)),
            if (AppConfig.companyInfo.isNotEmpty) pw.Text(AppConfig.companyInfo, style: const pw.TextStyle(fontSize: 9, color: pdfGrey)),
          ]),
        ),
        pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
          pw.Text(title, style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
          if (subtitle != null) pw.Text(subtitle, style: const pw.TextStyle(fontSize: 10, color: pdfGrey)),
        ]),
      ]),
      pw.SizedBox(height: 8),
      pw.Container(height: 2, color: pdfTeal),
      pw.SizedBox(height: 10),
    ]);

pw.Widget pdfSectionTitle(String t) => pw.Padding(
      padding: const pw.EdgeInsets.only(top: 10, bottom: 6),
      child: pw.Text(t, style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold, color: pdfTeal)),
    );

/// كروت أرقام صغيرة جنب بعض (إجمالي/مدفوع/باقي...)
pw.Widget pdfStats(List<(String, num, PdfColor?)> items) => pw.Row(children: [
      for (var i = 0; i < items.length; i++) ...[
        if (i > 0) pw.SizedBox(width: 8),
        pw.Expanded(
          child: pw.Container(
            padding: const pw.EdgeInsets.symmetric(vertical: 7, horizontal: 8),
            decoration: pw.BoxDecoration(border: pw.Border.all(color: pdfLine), borderRadius: pw.BorderRadius.circular(6)),
            child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              pw.Text(items[i].$1, style: const pw.TextStyle(fontSize: 8.5, color: pdfGrey)),
              pw.Text('${pdfMoney(items[i].$2)} ج.م',
                  style: pw.TextStyle(fontSize: 11.5, fontWeight: pw.FontWeight.bold, color: items[i].$3)),
            ]),
          ),
        ),
      ],
    ]);

/// جدول من اليمين للشمال. numeric = أرقام الأعمدة اللي فيها فلوس (بتتكتب بفواصل ومحاذاة)
pw.Widget pdfTable(List<String> headers, List<List<Object?>> rows,
    {Set<int> numeric = const {}, List<Object?>? totalRow, Map<int, double>? flex}) {
  String cell(Object? v, int c) => v == null ? '' : (v is num && numeric.contains(c) ? pdfMoney(v) : (v is DateTime ? pdfDate(v) : '$v'));
  pw.Widget text(String s, int c, {bool bold = false, PdfColor? color}) => pw.Padding(
        padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 3.5),
        child: pw.Text(s,
            textAlign: numeric.contains(c) ? pw.TextAlign.left : pw.TextAlign.right,
            style: pw.TextStyle(fontSize: 8.5, fontWeight: bold ? pw.FontWeight.bold : null, color: color)),
      );
  // الجدول في الـ pdf مش بيقلب الأعمدة لوحده في RTL، فبنعكسها
  List<T> rtl<T>(List<T> l) => l.reversed.toList();
  final n = headers.length;
  return pw.Table(
    border: const pw.TableBorder(horizontalInside: pw.BorderSide(color: pdfLine, width: 0.5), bottom: pw.BorderSide(color: pdfLine, width: 0.5)),
    columnWidths: {for (var c = 0; c < n; c++) n - 1 - c: pw.FlexColumnWidth(flex?[c] ?? 1)},
    children: [
      pw.TableRow(
        decoration: const pw.BoxDecoration(color: pdfTeal),
        children: rtl([for (var c = 0; c < n; c++) text(headers[c], c, bold: true, color: PdfColors.white)]),
      ),
      for (var r = 0; r < rows.length; r++)
        pw.TableRow(
          decoration: r.isOdd ? const pw.BoxDecoration(color: PdfColor.fromInt(0xFFF8FAFC)) : null,
          children: rtl([for (var c = 0; c < n; c++) text(cell(c < rows[r].length ? rows[r][c] : null, c), c)]),
        ),
      if (totalRow != null)
        pw.TableRow(
          decoration: const pw.BoxDecoration(color: PdfColor.fromInt(0xFFF0FDFA)),
          children: rtl([for (var c = 0; c < n; c++) text(cell(c < totalRow.length ? totalRow[c] : null, c), c, bold: true)]),
        ),
    ],
  );
}

/// تقرير A4 بأكتر من صفحة، فيه رقم الصفحة تحت
Future<Uint8List> buildReportPdf(String title, List<pw.Widget> Function() body, {String? subtitle, bool landscape = false}) async {
  final doc = pw.Document(theme: await loadPdfTheme(), title: title, author: AppConfig.companyName);
  doc.addPage(pw.MultiPage(
    pageFormat: landscape ? PdfPageFormat.a4.landscape : PdfPageFormat.a4,
    textDirection: pw.TextDirection.rtl,
    margin: const pw.EdgeInsets.fromLTRB(28, 26, 28, 24),
    header: (ctx) => ctx.pageNumber == 1 ? pdfHeader(title, subtitle: subtitle) : pw.SizedBox(),
    footer: (ctx) => pw.Row(children: [
      pw.Text('${AppConfig.companyName} • $title', style: const pw.TextStyle(fontSize: 7.5, color: pdfGrey)),
      pw.Spacer(),
      pw.Text('صفحة ${ctx.pageNumber} من ${ctx.pagesCount} • طُبع ${pdfDate(DateTime.now())}',
          style: const pw.TextStyle(fontSize: 7.5, color: pdfGrey)),
    ]),
    build: (_) => body(),
  ));
  return doc.save();
}
