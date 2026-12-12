import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

/// مولّد Excel (xlsx) بسيط من غير مكتبات تقيلة:
/// كل شيت = عنوان أعمدة + صفوف، واتجاهه من اليمين للشمال.
/// الأرقام بتتكتب أرقام حقيقية (تتجمع في Excel)، والباقي نص.
class XlsxSheet {
  final String name;
  final List<String> headers;
  final List<List<Object?>> rows;
  XlsxSheet(this.name, this.headers, this.rows);
}

Uint8List buildXlsx(List<XlsxSheet> sheets) {
  final archive = Archive();
  void add(String path, String content) {
    final bytes = utf8.encode(content);
    archive.addFile(ArchiveFile(path, bytes.length, bytes));
  }

  // أسماء الشيتات: 31 حرف كحد أقصى ومن غير رموز ممنوعة
  final names = <String>[];
  for (final s in sheets) {
    var n = s.name.replaceAll(RegExp(r'[\\/?*\[\]:]'), ' ').trim();
    if (n.length > 31) n = n.substring(0, 31);
    if (n.isEmpty) n = 'Sheet${names.length + 1}';
    var unique = n;
    var k = 2;
    while (names.contains(unique)) {
      unique = '${n.length > 28 ? n.substring(0, 28) : n} $k';
      k++;
    }
    names.add(unique);
  }

  add('[Content_Types].xml', '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
      '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
      '<Default Extension="xml" ContentType="application/xml"/>'
      '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
      '<Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>'
      '${[for (var i = 0; i < sheets.length; i++) '<Override PartName="/xl/worksheets/sheet${i + 1}.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'].join()}'
      '</Types>');

  add('_rels/.rels', '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>'
      '</Relationships>');

  add('xl/workbook.xml', '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
      '<sheets>${[for (var i = 0; i < sheets.length; i++) '<sheet name="${_esc(names[i])}" sheetId="${i + 1}" r:id="rId${i + 1}"/>'].join()}</sheets>'
      '</workbook>');

  add('xl/_rels/workbook.xml.rels', '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '${[for (var i = 0; i < sheets.length; i++) '<Relationship Id="rId${i + 1}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet${i + 1}.xml"/>'].join()}'
      '<Relationship Id="rId${sheets.length + 1}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>'
      '</Relationships>');

  // 0 عادي، 1 عنوان عريض بخلفية، 2 رقم بفواصل
  add('xl/styles.xml', '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
      '<numFmts count="1"><numFmt numFmtId="164" formatCode="#,##0.##"/></numFmts>'
      '<fonts count="2"><font><sz val="11"/><name val="Arial"/></font><font><b/><sz val="11"/><color rgb="FFFFFFFF"/><name val="Arial"/></font></fonts>'
      '<fills count="3"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill>'
      '<fill><patternFill patternType="solid"><fgColor rgb="FF0F766E"/><bgColor indexed="64"/></patternFill></fill></fills>'
      '<borders count="1"><border><left/><right/><top/><bottom/><diagonal/></border></borders>'
      '<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>'
      '<cellXfs count="3"><xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>'
      '<xf numFmtId="0" fontId="1" fillId="2" borderId="0" xfId="0" applyFont="1" applyFill="1"/>'
      '<xf numFmtId="164" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/></cellXfs>'
      '<cellStyles count="1"><cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles>'
      '</styleSheet>');

  for (var i = 0; i < sheets.length; i++) {
    final s = sheets[i];
    final buf = StringBuffer('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
        '<sheetViews><sheetView rightToLeft="1" workbookViewId="0"><pane ySplit="1" topLeftCell="A2" activePane="bottomLeft" state="frozen"/></sheetView></sheetViews>'
        '<cols>');
    for (var c = 0; c < s.headers.length; c++) {
      var w = s.headers[c].length + 4;
      for (final r in s.rows.take(200)) {
        if (c < r.length && r[c] != null) w = w < '${r[c]}'.length + 2 ? '${r[c]}'.length + 2 : w;
      }
      buf.write('<col min="${c + 1}" max="${c + 1}" width="${w.clamp(8, 60)}" customWidth="1"/>');
    }
    buf.write('</cols><sheetData>');
    buf.write(_row(1, s.headers, header: true));
    for (var r = 0; r < s.rows.length; r++) {
      buf.write(_row(r + 2, s.rows[r]));
    }
    buf.write('</sheetData>');
    if (s.rows.isNotEmpty && s.headers.isNotEmpty) {
      buf.write('<autoFilter ref="A1:${_col(s.headers.length - 1)}${s.rows.length + 1}"/>');
    }
    buf.write('</worksheet>');
    add('xl/worksheets/sheet${i + 1}.xml', buf.toString());
  }

  return Uint8List.fromList(ZipEncoder().encode(archive));
}

String _row(int n, List<Object?> cells, {bool header = false}) {
  final b = StringBuffer('<row r="$n">');
  for (var c = 0; c < cells.length; c++) {
    final v = cells[c];
    if (v == null || (v is String && v.isEmpty)) continue;
    final ref = '${_col(c)}$n';
    if (v is num && !header) {
      b.write('<c r="$ref" s="2"><v>$v</v></c>');
    } else if (v is bool) {
      b.write('<c r="$ref" t="inlineStr"${header ? ' s="1"' : ''}><is><t>${v ? 'نعم' : 'لا'}</t></is></c>');
    } else {
      b.write('<c r="$ref" t="inlineStr"${header ? ' s="1"' : ''}><is><t xml:space="preserve">${_esc('$v')}</t></is></c>');
    }
  }
  b.write('</row>');
  return b.toString();
}

String _col(int i) {
  var s = '';
  var n = i + 1;
  while (n > 0) {
    final m = (n - 1) % 26;
    s = String.fromCharCode(65 + m) + s;
    n = (n - 1) ~/ 26;
  }
  return s;
}

String _esc(String s) => s
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    .replaceAll(RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F]'), '');
