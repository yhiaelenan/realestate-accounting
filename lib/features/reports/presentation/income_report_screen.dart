import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/errors.dart';
import '../../../core/formatters.dart';
import '../../auth/data/user_profile.dart';
import '../../sales/data/sales_models.dart' show formatDate;
import '../../treasury/data/treasury_models.dart';
import '../../treasury/data/treasury_repository.dart';
import '../data/reports_repository.dart';

/// إجمالي الفلوس اللي دخلت (تحصيلات العملاء + الإيرادات التانية) في فترة
class IncomeReportScreen extends StatefulWidget {
  const IncomeReportScreen({super.key});

  static Route<void> route(BuildContext context) {
    final user = context.read<UserProfile>();
    return MaterialPageRoute(builder: (_) => RepositoryProvider.value(value: user, child: const IncomeReportScreen()));
  }

  @override
  State<IncomeReportScreen> createState() => _IncomeReportScreenState();
}

enum _Preset { month, lastMonth, year, all, custom }

class _IncomeReportScreenState extends State<IncomeReportScreen> {
  late Future<(List<LedgerEntry>, Map<String, String>)> _future = _load();
  _Preset _preset = _Preset.month;
  DateTimeRange? _custom;

  Future<(List<LedgerEntry>, Map<String, String>)> _load() async {
    final r = await Future.wait([
      context.read<ReportsRepository>().fetchApprovedLedger(),
      context.read<TreasuryRepository>().fetchAccounts(),
    ]);
    final entries = (r[0] as List<LedgerEntry>).where((e) => e.kind == 'collection' || e.kind == 'income').toList();
    final names = {for (final a in r[1] as List<Account>) a.id: a.name};
    return (entries, names);
  }

  /// بداية ونهاية الفترة (null = من غير حد)
  (DateTime?, DateTime?) get _range {
    final n = DateTime.now();
    final today = DateTime(n.year, n.month, n.day);
    switch (_preset) {
      case _Preset.month:
        return (DateTime(n.year, n.month, 1), today);
      case _Preset.lastMonth:
        return (DateTime(n.year, n.month - 1, 1), DateTime(n.year, n.month, 0));
      case _Preset.year:
        return (DateTime(n.year, 1, 1), today);
      case _Preset.all:
        return (null, null);
      case _Preset.custom:
        return (_custom?.start, _custom?.end);
    }
  }

  String get _rangeLabel {
    final (from, to) = _range;
    if (from == null) return 'من أول ما البرنامج اشتغل';
    return 'من ${formatDate(from)} إلى ${formatDate(to)}';
  }

  Future<void> _pickCustom() async {
    final n = DateTime.now();
    final r = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2015),
      lastDate: n.add(const Duration(days: 365)),
      initialDateRange: _custom ?? DateTimeRange(start: DateTime(n.year, n.month, 1), end: DateTime(n.year, n.month, n.day)),
    );
    if (r != null) {
      setState(() {
        _custom = r;
        _preset = _Preset.custom;
      });
    }
  }

  static const _months = ['يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو', 'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر'];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('الفلوس اللي دخلت')),
      body: FutureBuilder(
        future: _future,
        builder: (context, snap) {
          if (snap.hasError) {
            return Center(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text(friendlyError(snap.error!), textAlign: TextAlign.center),
                const SizedBox(height: 12),
                FilledButton(onPressed: () => setState(() => _future = _load()), child: const Text('حاول تاني')),
              ]),
            );
          }
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final (all, names) = snap.data!;
          final (from, to) = _range;
          final rows = all.where((e) {
            final d = DateTime(e.date.year, e.date.month, e.date.day);
            if (from != null && d.isBefore(from)) return false;
            if (to != null && d.isAfter(to)) return false;
            return true;
          }).toList()
            ..sort((a, b) => b.date.compareTo(a.date));

          num sumWhere(bool Function(LedgerEntry) f) => rows.where(f).fold<num>(0, (s, e) => s + e.amount);
          final total = sumWhere((_) => true);
          final downPayments = sumWhere((e) => e.kind == 'collection' && (e.description ?? '').contains('المقدم'));
          final installments = sumWhere((e) => e.kind == 'collection') - downPayments;
          final other = sumWhere((e) => e.kind == 'income');

          final byAccount = <String, num>{};
          final byMonth = <DateTime, num>{};
          for (final e in rows) {
            byAccount[e.accountId] = (byAccount[e.accountId] ?? 0) + e.amount;
            final m = DateTime(e.date.year, e.date.month);
            byMonth[m] = (byMonth[m] ?? 0) + e.amount;
          }
          final months = byMonth.keys.toList()..sort((a, b) => b.compareTo(a));

          Widget line(String label, num value, {bool bold = false}) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(children: [
                  Expanded(child: Text(label, style: TextStyle(fontWeight: bold ? FontWeight.bold : null))),
                  Text(formatMoney(value), style: TextStyle(fontWeight: bold ? FontWeight.bold : FontWeight.w600)),
                ]),
              );
          Widget section(String title, List<Widget> children) => Card(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                    const SizedBox(height: 6),
                    ...children,
                  ]),
                ),
              );

          return RefreshIndicator(
            onRefresh: () async {
              setState(() => _future = _load());
              await _future;
            },
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Wrap(spacing: 8, runSpacing: 4, children: [
                  for (final (p, label) in const [
                    (_Preset.month, 'الشهر ده'),
                    (_Preset.lastMonth, 'الشهر اللي فات'),
                    (_Preset.year, 'السنة دي'),
                    (_Preset.all, 'من الأول'),
                  ])
                    ChoiceChip(label: Text(label), selected: _preset == p, onSelected: (_) => setState(() => _preset = p)),
                  ChoiceChip(
                    avatar: const Icon(Icons.date_range_outlined, size: 18),
                    label: const Text('فترة تانية'),
                    selected: _preset == _Preset.custom,
                    onSelected: (_) => _pickCustom(),
                  ),
                ]),
                const SizedBox(height: 12),
                Card(
                  color: const Color(0xFFECFDF5),
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(children: [
                      const Text('إجمالي الفلوس اللي دخلت', style: TextStyle(color: Colors.black54)),
                      const SizedBox(height: 6),
                      Text(formatMoney(total),
                          style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold, color: Color(0xFF047857))),
                      const SizedBox(height: 4),
                      Text('$_rangeLabel • ${rows.length} حركة', style: const TextStyle(color: Colors.black54, fontSize: 12)),
                    ]),
                  ),
                ),
                section('منين', [
                  line('مقدمات العقود', downPayments),
                  line('أقساط العملاء', installments),
                  line('إيرادات تانية', other),
                  const Divider(),
                  line('الإجمالي', total, bold: true),
                ]),
                if (byAccount.isNotEmpty)
                  section('دخلت فين', [
                    for (final e in (byAccount.entries.toList()..sort((a, b) => b.value.compareTo(a.value))))
                      line(names[e.key] ?? '—', e.value),
                  ]),
                if (months.length > 1)
                  section('كل شهر', [
                    for (final m in months) line('${_months[m.month - 1]} ${m.year}', byMonth[m]!),
                  ]),
                if (rows.isNotEmpty)
                  section('الحركات', [
                    for (final e in rows.take(200))
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        title: Text(e.kind == 'collection' ? (e.description ?? 'تحصيل') : (e.category ?? 'إيراد')),
                        subtitle: Text([
                          formatDate(e.date),
                          names[e.accountId] ?? '',
                          if (e.kind == 'income' && (e.description ?? '').isNotEmpty) e.description!,
                        ].where((s) => s.isNotEmpty).join(' • ')),
                        trailing: Text(formatMoney(e.amount), style: const TextStyle(fontWeight: FontWeight.w600)),
                      ),
                    if (rows.length > 200)
                      Text('ظاهر آخر 200 حركة من ${rows.length}', style: const TextStyle(color: Colors.black54, fontSize: 12)),
                  ])
                else
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Text('مفيش فلوس دخلت في الفترة دي', textAlign: TextAlign.center, style: TextStyle(color: Colors.black54)),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}
