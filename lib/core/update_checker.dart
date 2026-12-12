import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

import 'version.dart';

/// ملف بيتحدّث مع كل نسخة جديدة على GitHub
const _latestUrl = 'https://raw.githubusercontent.com/yhiaelenan/realestate-accounting/main/releases/latest.json';

/// على الأندرويد بس: لو فيه نسخة أحدث، بيظهر رسالة فيها زرار التحميل.
/// (الويب بيتحدّث لوحده، فمش محتاج)
Future<void> checkForUpdate(BuildContext context) async {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
  try {
    final res = await http.get(Uri.parse(_latestUrl)).timeout(const Duration(seconds: 10));
    if (res.statusCode != 200) return;
    final j = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
    final build = (j['build'] as num?)?.toInt() ?? 0;
    if (build <= appBuild || !context.mounted) return;
    final url = j['apk_url'] as String?;
    if (url == null) return;
    final notes = (j['notes'] as String?) ?? '';
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('فيه نسخة جديدة (${j['version'] ?? ''})'),
        content: Text(
          '${notes.isEmpty ? '' : '$notes\n\n'}نزّل الملف وافتحه، ودوس "تحديث". بياناتك مش هتتأثر لأنها محفوظة أونلاين.',
          style: const TextStyle(height: 1.6),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('بعدين')),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(88, 40)),
            onPressed: () {
              Navigator.pop(ctx);
              launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
            },
            child: const Text('نزّل التحديث'),
          ),
        ],
      ),
    );
  } catch (_) {
    // مفيش نت أو الملف مش موجود: مش مشكلة، نجرب المرة الجاية
  }
}
