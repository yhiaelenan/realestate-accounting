import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'config.dart';
import 'formatters.dart';
import 'widgets/common.dart';

const _months = ['يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو', 'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر'];

/// رقم مصري بأي شكل (010..., +20 10..., 0020...) → 2010... (صيغة واتساب). null لو مش رقم صالح
String? whatsappNumber(String? phone) {
  if (phone == null) return null;
  var d = phone.replaceAll(RegExp(r'[^0-9]'), '');
  if (d.startsWith('00')) d = d.substring(2);
  if (d.startsWith('0')) d = '20${d.substring(1)}';
  if (d.length == 10 && d.startsWith('1')) d = '20$d';
  return d.length >= 11 ? d : null;
}

/// قسط واحد متأخر أو أكتر في نفس العقد
class ReminderItem {
  final int seq;
  final DateTime dueDate;
  final num remaining;
  const ReminderItem(this.seq, this.dueDate, this.remaining);

  String get label => seq == 0 ? 'المقدم' : 'قسط شهر ${_months[dueDate.month - 1]}';
}

String _d(DateTime d) => '${d.day}/${d.month}/${d.year}';

String _first(String name) {
  final parts = name.trim().split(RegExp(r'\s+'));
  return parts.isEmpty ? name : parts.first;
}

/// نص التذكير
String reminderText({
  required String customerName,
  required List<ReminderItem> items,
  String? unitTitle,
  String? projectName,
}) {
  final unit = [if ((unitTitle ?? '').isNotEmpty) unitTitle!, if ((projectName ?? '').isNotEmpty) 'في $projectName'].join(' ');
  final where = unit.isEmpty ? '' : ' ل$unit';
  final sign = 'شركة ${AppConfig.companyName.replaceFirst('شركة ', '')}${AppConfig.companyInfo.isEmpty ? '' : ' ${AppConfig.companyInfo}'}';
  final hello = 'السلام عليكم أ/ ${_first(customerName)}،';
  if (items.length == 1) {
    final i = items.first;
    return '$hello نذكّر حضرتك ب${i.label} بمبلغ ${formatNumber(i.remaining)} جنيه اللي كان مستحق يوم ${_d(i.dueDate)}$where. '
        'برجاء السداد في أقرب وقت. $sign';
  }
  final sorted = [...items]..sort((a, b) => a.dueDate.compareTo(b.dueDate));
  final total = items.fold<num>(0, (s, i) => s + i.remaining);
  final lines = sorted.map((i) => '- ${i.label} (${_d(i.dueDate)}): ${formatNumber(i.remaining)} جنيه').join('\n');
  return '$hello نذكّر حضرتك إن عليك ${items.length} أقساط متأخرة$where بإجمالي ${formatNumber(total)} جنيه:\n$lines\n'
      'برجاء السداد في أقرب وقت. $sign';
}

/// بيفتح واتساب على رقم العميل والرسالة مكتوبة. false لو مفيش رقم أو الواتساب مفتحش
Future<bool> openWhatsApp(BuildContext context, String? phone, String text) async {
  final n = whatsappNumber(phone);
  if (n == null) {
    showMessage(context, 'مفيش رقم موبايل صحيح للعميل ده. ضيفه من صفحة العميل', error: true);
    return false;
  }
  final uri = Uri.parse('https://wa.me/$n?text=${Uri.encodeComponent(text)}');
  final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
  if (!ok && context.mounted) showMessage(context, 'الواتساب مفتحش', error: true);
  return ok;
}

/// أيقونة واتساب خضرا صغيرة
class WhatsAppButton extends StatelessWidget {
  final VoidCallback onPressed;
  final String tooltip;
  const WhatsAppButton({super.key, required this.onPressed, this.tooltip = 'ابعت تذكير واتساب'});

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: tooltip,
        visualDensity: VisualDensity.compact,
        onPressed: onPressed,
        icon: const Icon(Icons.chat_rounded, color: Color(0xFF16A34A), size: 22),
      );
}
