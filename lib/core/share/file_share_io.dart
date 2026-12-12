import 'dart:typed_data';

import 'package:share_plus/share_plus.dart';

Future<void> shareFile(Uint8List bytes, String filename, String mimeType) async {
  await SharePlus.instance.share(ShareParams(
    files: [XFile.fromData(bytes, name: filename, mimeType: mimeType)],
    fileNameOverrides: [filename],
  ));
}
