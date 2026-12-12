import 'dart:typed_data';

import 'file_share_io.dart' if (dart.library.js_interop) 'file_share_web.dart' as impl;

/// على الموبايل: قايمة المشاركة (واتساب/إيميل/درايف...). على الويب: بينزّل الملف.
Future<void> shareFile(Uint8List bytes, String filename, String mimeType) =>
    impl.shareFile(bytes, filename, mimeType);

const xlsxMime = 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
const pdfMime = 'application/pdf';
