import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/formatters.dart';
import '../../../core/widgets/common.dart';
import '../../auth/data/user_profile.dart';
import '../../sales/data/sales_models.dart' show formatDate;
import '../../sales/presentation/contract_screen.dart';
import '../data/reports_models.dart';
import '../logic/dashboard_cubit.dart';
import 'reports_screen.dart';

const _red = Color(0xFFDC2626);
const _green = Color(0xFF16A34A);
const _amber = Color(0xFFD97706);

/// أول اسم حقيقي (من غير "أ." أو "م." أو اللي بين قوسين)
String _firstName(String n) {
  final parts = n.split(' ').where((w) => w.length > 1 && !w.endsWith('.') && !w.startsWith('('));
  return parts.isEmpty ? n : parts.first;
}

/// الشاشة الرئيسية: أهم الأرقام النهارده
class HomeScreen extends StatelessWidget {
  final VoidCallback? onOpenReview;
  final VoidCallback? onOpenTreasury;
  final VoidCallback? onOpenCustomers;
  const HomeScreen({super.key, this.onOpenReview, this.onOpenTreasury, this.onOpenCustomers});

  Future<void> _openContract(BuildContext context, String id) async {
    final cubit = context.read<DashboardCubit>();
    await Navigator.push(context, ContractScreen.route(context, id));
    cubit.load();
  }

  @override
  Widget build(BuildContext context) {
    final user = context.read<UserProfile>();
    return Scaffold(
      appBar: AppBar(title: Text('أهلًا ${_firstName(user.fullName)}')),
      body: BlocBuilder<DashboardCubit, DashboardState>(
        builder: (context, state) {
          final cubit = context.read<DashboardCubit>();
          final s = state.summary;
          if (s == null && state.loading) return const Center(child: CircularProgressIndicator());
          if (s == null) return ErrorView(message: state.error ?? 'حصل خطأ', onRetry: cubit.load);
          return RefreshIndicator(
            onRefresh: cubit.load,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              children: [
                if (user.isReviewer && s.pendingReviews > 0)
                  Card(
                    color: const Color(0xFFFFFBEB),
                    child: ListTile(
                      leading: const Icon(Icons.fact_check_outlined, color: _amber),
                      title: Text('فيه ${s.pendingReviews} حاجة مستنية مراجعتك'),
                      trailing: const Icon(Icons.chevron_left),
                      onTap: onOpenReview,
                    ),
                  ),
                GridView.count(
                  crossAxisCount: 2,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 4,
                  crossAxisSpacing: 4,
                  childAspectRatio: 1.55,
                  children: [
                    _Stat(icon: Icons.savings_outlined, label: 'الفلوس اللي معانا', value: s.cashTotal, onTap: onOpenTreasury),
                    _Stat(icon: Icons.call_received_rounded, label: 'اتحصّل الشهر ده', value: s.collectedMonth, color: _green, onTap: onOpenTreasury),
                    _Stat(
                      icon: Icons.warning_amber_rounded,
                      label: s.lateCustomers == 0 ? 'متأخرات' : 'متأخرات على ${s.lateCustomers} عميل',
                      value: s.lateTotal,
                      color: s.lateTotal > 0 ? _red : null,
                      onTap: () => Navigator.push(context, LateReportScreen.route(context)),
                    ),
                    _Stat(icon: Icons.engineering_outlined, label: 'مستحق للمقاولين والموردين', value: s.dueToParties, color: s.dueToParties > 0 ? _amber : null),
                  ],
                ),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    child: Row(children: [
                      Expanded(child: _Mini('مصروف الشهر', formatMoney(s.expensesMonth), _red)),
                      Expanded(child: _Mini('إيرادات أخرى', formatMoney(s.incomeMonth), _green)),
                    ]),
                  ),
                ),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    child: Row(children: [
                      Expanded(child: _Mini('وحدات متاحة', '${s.unitsAvailable}', _green)),
                      Expanded(child: _Mini('محجوزة', '${s.unitsReserved}', _amber)),
                      Expanded(child: _Mini('مباعة', '${s.unitsSold}', null)),
                    ]),
                  ),
                ),
                const SizedBox(height: 10),
                _ListTitle('أقساط مستحقة خلال أسبوعين', s.upcoming.length),
                if (s.upcoming.isEmpty)
                  const _Empty('مفيش أقساط مستحقة قريب')
                else
                  Card(child: Column(children: [for (final i in s.upcoming) _DueRow(item: i, onTap: () => _openContract(context, i.contractId))])),
                const SizedBox(height: 10),
                Row(children: [
                  Expanded(child: _ListTitle('أكتر الأقساط تأخيرًا', s.late.length)),
                  if (s.late.isNotEmpty)
                    TextButton(onPressed: () => Navigator.push(context, LateReportScreen.route(context)), child: const Text('كل المتأخرات')),
                ]),
                if (s.late.isEmpty)
                  const _Empty('مفيش متأخرات 👌')
                else
                  Card(child: Column(children: [for (final i in s.late) _DueRow(item: i, late: true, onTap: () => _openContract(context, i.contractId))])),
                if (state.error != null)
                  Padding(padding: const EdgeInsets.only(top: 8), child: Text(state.error!, style: const TextStyle(color: _red, fontSize: 12))),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  final IconData icon;
  final String label;
  final num value;
  final Color? color;
  final VoidCallback? onTap;
  const _Stat({required this.icon, required this.label, required this.value, this.color, this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = color ?? Theme.of(context).colorScheme.primary;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(icon, color: c, size: 22),
            const Spacer(),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: Text(formatMoney(value), style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: color)),
            ),
            Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: Colors.black54)),
          ]),
        ),
      ),
    );
  }
}

class _Mini extends StatelessWidget {
  final String label;
  final String value;
  final Color? color;
  const _Mini(this.label, this.value, this.color);

  @override
  Widget build(BuildContext context) => Column(children: [
        Text(value, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: color)),
        Text(label, style: const TextStyle(fontSize: 12, color: Colors.black54)),
      ]);
}

class _ListTitle extends StatelessWidget {
  final String text;
  final int count;
  const _ListTitle(this.text, this.count);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 4, top: 4),
        child: Text(text, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
      );
}

class _Empty extends StatelessWidget {
  final String text;
  const _Empty(this.text);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Text(text, style: const TextStyle(color: Colors.black54)),
      );
}

class _DueRow extends StatelessWidget {
  final DueItem item;
  final bool late;
  final VoidCallback onTap;
  const _DueRow({required this.item, this.late = false, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final i = item;
    final today = DateTime.now();
    final days = DateTime(i.dueDate.year, i.dueDate.month, i.dueDate.day).difference(DateTime(today.year, today.month, today.day)).inDays;
    final when = late
        ? 'متأخر ${i.daysLate} يوم'
        : (days == 0 ? 'النهارده' : (days == 1 ? 'بكرة' : 'بعد $days يوم'));
    return ListTile(
      onTap: onTap,
      dense: true,
      title: Row(children: [
        Expanded(child: Text(i.customerName, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14))),
        Text(formatMoney(i.remaining), style: TextStyle(fontWeight: FontWeight.bold, color: late ? _red : null)),
      ]),
      subtitle: Row(children: [
        Expanded(child: Text('${i.label} • ${i.unitTitle}', overflow: TextOverflow.ellipsis)),
        Text('${formatDate(i.dueDate)} • $when', style: TextStyle(fontSize: 12, color: late ? _red : (days <= 1 ? _amber : Colors.black54))),
      ]),
    );
  }
}
