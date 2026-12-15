import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/errors.dart';
import '../../../core/formatters.dart';
import '../../../core/share/file_share.dart';
import '../../../core/whatsapp.dart';
import '../../../core/widgets/common.dart';
import '../../auth/data/user_profile.dart';
import '../../projects/data/projects_repository.dart';
import '../../sales/data/sales_models.dart' show dbDate, formatDate;
import '../../sales/presentation/contract_screen.dart';
import '../../treasury/data/treasury_models.dart';
import '../../treasury/data/treasury_repository.dart';
import '../data/reports_models.dart';
import '../data/reports_repository.dart';
import '../excel_export.dart';
import '../report_pdfs.dart';
import 'income_report_screen.dart';

/// بيعمل الملف ويبعته، ومعاه رسالة "بيجهّز" وخطأ مفهوم لو فشل
Future<void> runExport(BuildContext context, Future<(Uint8List, String, String)> Function() make) async {
  final messenger = ScaffoldMessenger.of(context);
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(const SnackBar(content: Text('بيجهّز الملف...'), duration: Duration(seconds: 30)));
  try {
    final (bytes, name, mime) = await make();
    messenger.hideCurrentSnackBar();
    await shareFile(bytes, name, mime);
  } catch (e) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(friendlyError(e)), backgroundColor: const Color(0xFFDC2626)));
  }
}

String _stamp() => dbDate(DateTime.now());

class ReportsScreen extends StatelessWidget {
  const ReportsScreen({super.key});

  static Route<void> route(BuildContext context) {
    final user = context.read<UserProfile>();
    return MaterialPageRoute(builder: (_) => RepositoryProvider.value(value: user, child: const ReportsScreen()));
  }

  @override
  Widget build(BuildContext context) {
    final reports = context.read<ReportsRepository>();
    final projects = context.read<ProjectsRepository>();
    Widget tile(IconData icon, String title, String sub, VoidCallback onTap) => Card(
          child: ListTile(
            leading: Icon(icon, color: Theme.of(context).colorScheme.primary),
            title: Text(title),
            subtitle: Text(sub),
            trailing: const Icon(Icons.chevron_left),
            onTap: onTap,
          ),
        );
    return Scaffold(
      appBar: AppBar(title: const Text('التقارير')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          tile(Icons.savings_outlined, 'الفلوس اللي دخلت', 'إجمالي التحصيلات والإيرادات لأي فترة', () => Navigator.push(context, IncomeReportScreen.route(context))),
          tile(Icons.warning_amber_rounded, 'المتأخرات', 'كل الأقساط المتأخرة ومين عليه كام', () => Navigator.push(context, LateReportScreen.route(context))),
          tile(Icons.account_balance_wallet_outlined, 'كشف الخزنة', 'الداخل والخارج ورصيد أول وآخر المدة لفترة', () => _treasury(context)),
          tile(Icons.apartment_outlined, 'تقرير المشاريع', 'المبيعات والمحصّل والمصروف لكل مشروع وحسب البند', () {
            runExport(context, () async {
              final r = await Future.wait([reports.fetchProjectSummaries(), reports.fetchExpenseBreakdown(), projects.fetchProjects()]);
              final names = {for (final p in r[2] as List) p.id as String: p.name as String};
              final bytes = await projectsPdf(r[0] as List<ProjectSummary>, r[1] as List<ExpenseRow>, names);
              return (bytes, 'projects-${_stamp()}.pdf', pdfMime);
            });
          }),
          tile(Icons.table_view_outlined, 'تصدير كل البيانات Excel', 'ملف فيه كل الجداول بالعربي (مشاريع، عملاء، أقساط، خزنة...)', () {
            runExport(context, () async {
              final bytes = buildExportWorkbook(await reports.fetchExportTables());
              return (bytes, 'agyad-backup-${_stamp()}.xlsx', xlsxMime);
            });
          }),
          const SizedBox(height: 8),
          const Text(
            'كشف حساب العميل من صفحة العميل، وكشف حساب المقاول/المورد من صفحته (زرار الطباعة فوق).',
            style: TextStyle(color: Colors.black54, fontSize: 13),
          ),
        ],
      ),
    );
  }

  Future<void> _treasury(BuildContext context) async {
    final treasury = context.read<TreasuryRepository>();
    final reports = context.read<ReportsRepository>();
    List<Account> accounts;
    try {
      accounts = await treasury.fetchAccounts();
    } catch (e) {
      if (context.mounted) showMessage(context, friendlyError(e), error: true);
      return;
    }
    if (!context.mounted) return;
    final choice = await showModalBottomSheet<(String?, DateTimeRange)>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _TreasuryRangeSheet(accounts: accounts),
    );
    if (choice == null || !context.mounted) return;
    final (accountId, range) = choice;
    final names = {for (final a in accounts) a.id: a.name};
    runExport(context, () async {
      final all = await reports.fetchApprovedLedger(accountId: accountId, to: range.end);
      // في "كل الخزن" التحويل الداخلي بيلغي نفسه، فبنشيل الاتنين
      final rows = accountId == null ? all.where((e) => e.kind != 'transfer' && e.kind != 'transfer_in').toList() : all;
      final start = DateTime(range.start.year, range.start.month, range.start.day);
      final openingBase = accounts.where((a) => accountId == null ? true : a.id == accountId).fold<num>(0, (s, a) => s + a.openingBalance);
      final before = rows.where((e) => e.date.isBefore(start)).fold<num>(0, (s, e) => s + e.signedAmount);
      final inRange = rows.where((e) => !e.date.isBefore(start)).toList();
      final bytes = await treasuryStatementPdf(
        title: accountId == null ? 'كشف الخزنة (كل الخزن)' : 'كشف ${names[accountId]}',
        from: range.start,
        to: range.end,
        opening: openingBase + before,
        entries: inRange,
        accountName: (id) => names[id] ?? '',
        showAccount: accountId == null,
      );
      return (bytes, 'treasury-${dbDate(range.start)}-${dbDate(range.end)}.pdf', pdfMime);
    });
  }
}

class _TreasuryRangeSheet extends StatefulWidget {
  final List<Account> accounts;
  const _TreasuryRangeSheet({required this.accounts});

  @override
  State<_TreasuryRangeSheet> createState() => _TreasuryRangeSheetState();
}

class _TreasuryRangeSheetState extends State<_TreasuryRangeSheet> {
  String? _account;
  late DateTimeRange _range = () {
    final n = DateTime.now();
    return DateTimeRange(start: DateTime(n.year, n.month, 1), end: DateTime(n.year, n.month, n.day));
  }();

  void _preset(int monthsBack) {
    final n = DateTime.now();
    setState(() {
      if (monthsBack == 0) {
        _range = DateTimeRange(start: DateTime(n.year, n.month, 1), end: DateTime(n.year, n.month, n.day));
      } else if (monthsBack == 1) {
        _range = DateTimeRange(start: DateTime(n.year, n.month - 1, 1), end: DateTime(n.year, n.month, 0));
      } else {
        _range = DateTimeRange(start: DateTime(n.year, 1, 1), end: DateTime(n.year, n.month, n.day));
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Text('كشف الخزنة', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        const SizedBox(height: 14),
        DropdownButtonFormField<String?>(
          initialValue: _account,
          decoration: const InputDecoration(labelText: 'الخزنة', prefixIcon: Icon(Icons.account_balance_wallet_outlined)),
          items: [
            const DropdownMenuItem<String?>(value: null, child: Text('كل الخزن والبنوك')),
            for (final a in widget.accounts) DropdownMenuItem<String?>(value: a.id, child: Text(a.name)),
          ],
          onChanged: (v) => setState(() => _account = v),
        ),
        const SizedBox(height: 12),
        Wrap(spacing: 8, children: [
          ActionChip(label: const Text('الشهر ده'), onPressed: () => _preset(0)),
          ActionChip(label: const Text('الشهر اللي فات'), onPressed: () => _preset(1)),
          ActionChip(label: const Text('من أول السنة'), onPressed: () => _preset(12)),
        ]),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          icon: const Icon(Icons.date_range_outlined),
          label: Text('من ${formatDate(_range.start)} إلى ${formatDate(_range.end)}'),
          onPressed: () async {
            final r = await showDateRangePicker(
              context: context,
              firstDate: DateTime(2015),
              lastDate: DateTime.now().add(const Duration(days: 365)),
              initialDateRange: _range,
            );
            if (r != null) setState(() => _range = r);
          },
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          icon: const Icon(Icons.picture_as_pdf_outlined),
          label: const Text('اعمل الكشف'),
          onPressed: () => Navigator.pop(context, (_account, _range)),
        ),
      ]),
    );
  }
}

// ------------------------------------------------------------ شاشة المتأخرات
class LateReportScreen extends StatefulWidget {
  const LateReportScreen({super.key});

  static Route<void> route(BuildContext context) {
    final user = context.read<UserProfile>();
    return MaterialPageRoute(builder: (_) => RepositoryProvider.value(value: user, child: const LateReportScreen()));
  }

  @override
  State<LateReportScreen> createState() => _LateReportScreenState();
}

class _LateReportScreenState extends State<LateReportScreen> {
  late Future<List<DueItem>> _future = context.read<ReportsRepository>().fetchLate();

  void _reload() => setState(() => _future = context.read<ReportsRepository>().fetchLate());

  /// المتأخرات مجمّعة لكل عقد، الأكبر الأول
  List<List<DueItem>> _groups(List<DueItem> items) {
    final groups = <String, List<DueItem>>{};
    for (final i in items) {
      groups.putIfAbsent(i.contractId, () => []).add(i);
    }
    num sum(List<DueItem> g) => g.fold<num>(0, (s, i) => s + i.remaining);
    return groups.values.toList()..sort((a, b) => sum(b).compareTo(sum(a)));
  }

  String _text(List<DueItem> g) => reminderText(
        customerName: g.first.customerName,
        unitTitle: g.first.unitTitle,
        projectName: g.first.projectName,
        items: [for (final i in g) ReminderItem(i.seq, i.dueDate, i.remaining)],
      );

  /// "فكّر الكل": واحد ورا التاني، والموظف بيدوس إرسال في الواتساب ويرجع
  Future<void> _remindAll(List<List<DueItem>> groups) async {
    final withPhone = groups.where((g) => whatsappNumber(g.first.phone) != null).toList();
    final missing = groups.length - withPhone.length;
    if (withPhone.isEmpty) {
      showMessage(context, 'مفيش ولا عميل متأخر عنده رقم موبايل', error: true);
      return;
    }
    for (var n = 0; n < withPhone.length; n++) {
      final g = withPhone[n];
      if (!mounted) return;
      final action = await showDialog<String>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => AlertDialog(
          title: Text('تذكير ${n + 1} من ${withPhone.length}'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(g.first.customerName, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              Text('\u2066${g.first.phone}\u2069', style: const TextStyle(color: Colors.black54)),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: const Color(0xFFF0FDF4), borderRadius: BorderRadius.circular(8)),
                child: Text(_text(g), style: const TextStyle(fontSize: 13, height: 1.5)),
              ),
              if (n == 0 && missing > 0)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text('فيه $missing عميل متأخر من غير رقم، هيتعدّوا.', style: const TextStyle(fontSize: 12, color: Colors.black54)),
                ),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, 'stop'), child: const Text('وقّف')),
            TextButton(onPressed: () => Navigator.pop(ctx, 'skip'), child: const Text('تخطّي')),
            FilledButton.icon(
              style: FilledButton.styleFrom(minimumSize: const Size(88, 40), backgroundColor: const Color(0xFF16A34A)),
              onPressed: () => Navigator.pop(ctx, 'send'),
              icon: const Icon(Icons.chat_rounded, size: 18),
              label: const Text('افتح واتساب'),
            ),
          ],
        ),
      );
      if (action == 'stop' || action == null) return;
      if (action == 'send' && mounted) await openWhatsApp(context, g.first.phone, _text(g));
    }
    if (mounted) showMessage(context, 'خلصت التذكيرات ✓');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('المتأخرات'),
        actions: [
          FutureBuilder<List<DueItem>>(
            future: _future,
            builder: (context, snap) => !snap.hasData || snap.data!.isEmpty
                ? const SizedBox()
                : TextButton.icon(
                    onPressed: () => _remindAll(_groups(snap.data!)),
                    icon: const Icon(Icons.chat_rounded, color: Color(0xFF16A34A)),
                    label: const Text('فكّر الكل'),
                  ),
          ),
          FutureBuilder<List<DueItem>>(
            future: _future,
            builder: (context, snap) => IconButton(
              tooltip: 'PDF',
              icon: const Icon(Icons.picture_as_pdf_outlined),
              onPressed: !snap.hasData || snap.data!.isEmpty
                  ? null
                  : () => runExport(context, () async => (await latePdf(snap.data!), 'late-${_stamp()}.pdf', pdfMime)),
            ),
          ),
        ],
      ),
      body: FutureBuilder<List<DueItem>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
          if (snap.hasError) return ErrorView(message: friendlyError(snap.error!), onRetry: _reload);
          final items = snap.data!;
          if (items.isEmpty) return const EmptyView(icon: Icons.task_alt_rounded, message: 'مفيش متأخرات 👌');
          // تجميع حسب العميل
          final groups = <String, List<DueItem>>{};
          for (final i in items) {
            groups.putIfAbsent('${i.customerName}|${i.contractId}', () => []).add(i);
          }
          final entries = groups.entries.toList()
            ..sort((a, b) => b.value.fold<num>(0, (s, i) => s + i.remaining).compareTo(a.value.fold<num>(0, (s, i) => s + i.remaining)));
          final total = items.fold<num>(0, (s, i) => s + i.remaining);
          return RefreshIndicator(
            onRefresh: () async => _reload(),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Card(
                  color: const Color(0xFFFEF2F2),
                  child: ListTile(
                    title: Text('${entries.length} عقد متأخر • ${items.length} قسط'),
                    trailing: Text(formatMoney(total), style: const TextStyle(color: Color(0xFFDC2626), fontWeight: FontWeight.bold, fontSize: 16)),
                  ),
                ),
                for (final g in entries)
                  Card(
                    child: ListTile(
                      contentPadding: const EdgeInsetsDirectional.only(start: 16, end: 4),
                      trailing: WhatsAppButton(onPressed: () => openWhatsApp(context, g.value.first.phone, _text(g.value))),
                      onTap: () async {
                        await Navigator.push(context, ContractScreen.route(context, g.value.first.contractId));
                        _reload();
                      },
                      title: Row(children: [
                        Expanded(child: Text(g.value.first.customerName, style: const TextStyle(fontWeight: FontWeight.bold))),
                        Text(formatMoney(g.value.fold<num>(0, (s, i) => s + i.remaining)),
                            style: const TextStyle(color: Color(0xFFDC2626), fontWeight: FontWeight.bold)),
                      ]),
                      subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('${g.value.first.unitTitle}${g.value.first.projectName == null ? '' : ' • ${g.value.first.projectName}'}'),
                        Text(
                          '${g.value.length == 1 ? g.value.first.label : '${g.value.length} أقساط'} • أقدم تأخير ${g.value.map((i) => i.daysLate).reduce((a, b) => a > b ? a : b)} يوم'
                          '${(g.value.first.phone ?? '').isEmpty ? '' : ' • \u2066${g.value.first.phone}\u2069'}',
                          style: const TextStyle(fontSize: 12.5),
                        ),
                      ]),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}
