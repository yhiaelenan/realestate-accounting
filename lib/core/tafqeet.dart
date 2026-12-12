/// تحويل المبلغ لكلام (التفقيط) زي ما بيتكتب في الإيصالات والشيكات:
/// 125000.5 → "مائة وخمسة وعشرون ألف جنيه وخمسون قرشًا"
library;

const _ones = ['', 'واحد', 'اثنان', 'ثلاثة', 'أربعة', 'خمسة', 'ستة', 'سبعة', 'ثمانية', 'تسعة'];
const _teens = ['عشرة', 'أحد عشر', 'اثنا عشر', 'ثلاثة عشر', 'أربعة عشر', 'خمسة عشر', 'ستة عشر', 'سبعة عشر', 'ثمانية عشر', 'تسعة عشر'];
const _tens = ['', '', 'عشرون', 'ثلاثون', 'أربعون', 'خمسون', 'ستون', 'سبعون', 'ثمانون', 'تسعون'];
const _hundreds = ['', 'مائة', 'مائتان', 'ثلاثمائة', 'أربعمائة', 'خمسمائة', 'ستمائة', 'سبعمائة', 'ثمانمائة', 'تسعمائة'];

/// [مفرد، مثنى، جمع (3-10)]
const _scales = [
  ['', '', ''],
  ['ألف', 'ألفان', 'آلاف'],
  ['مليون', 'مليونان', 'ملايين'],
  ['مليار', 'ملياران', 'مليارات'],
];

String _below1000(int n) {
  final parts = <String>[];
  final h = n ~/ 100, rest = n % 100;
  if (h > 0) parts.add(_hundreds[h]);
  if (rest >= 10 && rest < 20) {
    parts.add(_teens[rest - 10]);
  } else if (rest > 0) {
    final t = rest ~/ 10, o = rest % 10;
    if (o > 0 && t > 0) {
      parts.add('${_ones[o]} و${_tens[t]}');
    } else if (t > 0) {
      parts.add(_tens[t]);
    } else {
      parts.add(_ones[o]);
    }
  }
  return parts.join(' و');
}

String _group(int n, int scale) {
  if (scale == 0) return _below1000(n);
  final s = _scales[scale];
  if (n == 1) return s[0];
  if (n == 2) return s[1];
  if (n >= 3 && n <= 10) return '${_below1000(n)} ${s[2]}';
  return '${_below1000(n)} ${s[0]}';
}

/// الرقم الصحيح بالكلام (لحد 999 مليار)
String numberToArabicWords(int n) {
  if (n == 0) return 'صفر';
  final groups = <String>[];
  var scale = 0;
  var rest = n;
  while (rest > 0 && scale < _scales.length) {
    final g = rest % 1000;
    if (g > 0) groups.insert(0, _group(g, scale));
    rest ~/= 1000;
    scale++;
  }
  return groups.join(' و');
}

/// "فقط ... جنيه مصري لا غير"
String amountInWords(num amount) {
  final cents = (amount * 100).round();
  final pounds = cents ~/ 100;
  final piasters = cents % 100;
  final buf = StringBuffer('فقط ');
  if (pounds > 0 || piasters == 0) buf.write('${numberToArabicWords(pounds)} جنيه مصري');
  if (piasters > 0) {
    if (pounds > 0) buf.write(' و');
    buf.write('${numberToArabicWords(piasters)} قرش');
  }
  buf.write(' لا غير');
  return buf.toString();
}
