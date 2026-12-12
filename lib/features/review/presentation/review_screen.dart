import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/errors.dart';
import '../../../core/formatters.dart';
import '../../../core/widgets/common.dart';
import '../../parties/data/parties_repository.dart';
import '../../parties/data/party_models.dart';
import '../../parties/presentation/claim_form_screen.dart';
import '../../parties/presentation/party_form_screen.dart';
import '../../projects/data/projects_repository.dart';
import '../../projects/presentation/project_form_screen.dart';
import '../../projects/presentation/unit_form_screen.dart';
import '../../sales/data/sales_models.dart';
import '../../sales/data/sales_repository.dart';
import '../../sales/presentation/contract_form_screen.dart';
import '../../sales/presentation/customer_form_screen.dart';
import '../../treasury/data/treasury_models.dart';
import '../../treasury/data/treasury_repository.dart';
import '../../treasury/presentation/txn_form_screen.dart';
import '../logic/review_cubit.dart';

/// شاشة المراجع: كل اللي مستني موافقة في مكان واحد
class ReviewScreen extends StatelessWidget {
  const ReviewScreen({super.key});

  Future<void> _approve(BuildContext context, String table, String id) async {
    final error =
        await context.read<ReviewCubit>().decide(table, id, approve: true);
    if (!context.mounted) return;
    showMessage(context, error ?? 'اتعتمد ✓', error: error != null);
  }

  Future<void> _reject(BuildContext context, String table, String id) async {
    final reason = await askRejectReason(context);
    if (reason == null || !context.mounted) return;
    final error = await context
        .read<ReviewCubit>()
        .decide(table, id, approve: false, reason: reason);
    if (!context.mounted) return;
    showMessage(context, error ?? 'اترفض ورجع للمدخل', error: error != null);
  }

  /// التعديل بيحفظ التغيير ويسيبه قيد المراجعة، وبعدها المراجع يعتمده
  Future<String?> Function(Map<String, dynamic>) _saver(
      BuildContext context, Future<void> Function(Map<String, dynamic>) save) {
    final cubit = context.read<ReviewCubit>();
    return (data) async {
      try {
        await save(data);
        await cubit.load();
        return null;
      } catch (e) {
        return friendlyError(e);
      }
    };
  }

  @override
  Widget build(BuildContext context) {
    final repo = context.read<ProjectsRepository>();
    final sales = context.read<SalesRepository>();
    final treasury = context.read<TreasuryRepository>();
    final parties = context.read<PartiesRepository>();
    return Scaffold(
      appBar: AppBar(title: const Text('المراجعة')),
      body: BlocBuilder<ReviewCubit, ReviewState>(
        builder: (context, state) {
          final cubit = context.read<ReviewCubit>();
          if (state.loading && state.total == 0) {
            return const Center(child: CircularProgressIndicator());
          }
          if (state.error != null && state.total == 0) {
            return ErrorView(message: state.error!, onRetry: cubit.load);
          }
          if (state.total == 0) {
            return RefreshIndicator(
              onRefresh: cubit.load,
              child: const EmptyView(
                icon: Icons.task_alt_rounded,
                message: 'مفيش حاجة مستنية مراجعة 👌',
              ),
            );
          }
          return RefreshIndicator(
            onRefresh: cubit.load,
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (state.projects.isNotEmpty) ...[
                  _SectionTitle('مشاريع (${state.projects.length})'),
                  for (final p in state.projects)
                    _ReviewCard(
                      kind: 'مشروع',
                      title: p.name,
                      lines: [
                        if ((p.location ?? '').isNotEmpty) p.location!,
                        if ((p.notes ?? '').isNotEmpty) p.notes!,
                      ],
                      by: p.creatorName,
                      onApprove: () => _approve(context, 'projects', p.id),
                      onReject: () => _reject(context, 'projects', p.id),
                      onEdit: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => ProjectFormScreen(
                            project: p,
                            onSave: _saver(
                                context, (d) => repo.updateProject(p.id, d)),
                          ),
                        ),
                      ),
                    ),
                ],
                if (state.units.isNotEmpty) ...[
                  _SectionTitle('وحدات (${state.units.length})'),
                  for (final u in state.units)
                    _ReviewCard(
                      kind: 'وحدة',
                      title: u.title,
                      lines: [
                        if (u.projectName != null) 'المشروع: ${u.projectName}',
                        '${formatNumber(u.area)} م²  •  ${formatMoney(u.price)}  •  ${u.saleState.label}',
                      ],
                      by: u.creatorName,
                      onApprove: () => _approve(context, 'units', u.id),
                      onReject: () => _reject(context, 'units', u.id),
                      onEdit: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => UnitFormScreen(
                            unit: u,
                            onSave:
                                _saver(context, (d) => repo.updateUnit(u.id, d)),
                          ),
                        ),
                      ),
                    ),
                ],
                if (state.customers.isNotEmpty) ...[
                  _SectionTitle('عملاء (${state.customers.length})'),
                  for (final c in state.customers)
                    _ReviewCard(
                      kind: 'عميل',
                      title: c.fullName,
                      lines: [
                        if ((c.phone ?? '').isNotEmpty) '\u2066${c.phone!}\u2069',
                        if ((c.nationalId ?? '').isNotEmpty) 'رقم قومي: ${c.nationalId}',
                        if ((c.address ?? '').isNotEmpty) c.address!,
                      ],
                      by: c.creatorName,
                      onApprove: () => _approve(context, 'customers', c.id),
                      onReject: () => _reject(context, 'customers', c.id),
                      onEdit: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => CustomerFormScreen(
                            customer: c,
                            onSave: _saver(context, (d) => sales.updateCustomer(c.id, d)),
                          ),
                        ),
                      ),
                    ),
                ],
                if (state.contracts.isNotEmpty) ...[
                  _SectionTitle('عقود بيع (${state.contracts.length})'),
                  for (final k in state.contracts)
                    _ReviewCard(
                      kind: 'عقد',
                      title: '${k.customerName} • ${k.unitTitle}',
                      lines: [
                        'المشروع: ${k.projectName}',
                        'السعر ${formatMoney(k.totalPrice)} • مقدم ${formatMoney(k.downPayment)}',
                        '${k.installmentsCount} قسط ${k.frequency.label} من ${formatDate(k.firstDueDate)}',
                      ],
                      by: null,
                      onApprove: () => _approve(context, 'contracts', k.id),
                      onReject: () => _reject(context, 'contracts', k.id),
                      onEdit: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => ContractFormScreen(
                            repo: sales,
                            customerName: k.customerName ?? '',
                            contract: k,
                            onSave: _saver(context, (d) => sales.updateContract(k.id, d)),
                          ),
                        ),
                      ),
                    ),
                ],
                if (state.payments.isNotEmpty) ...[
                  _SectionTitle('تحصيلات (${state.payments.length})'),
                  for (final p in state.payments)
                    _ReviewCard(
                      kind: 'تحصيل',
                      title: '${formatMoney(p.amount)} من ${p.customerName ?? ''}',
                      lines: [
                        '${p.installmentLabel} • ${p.method.label} • ${formatDate(p.paidOn)}',
                        'إيصال رقم ${p.receiptNo}${(p.notes ?? '').isEmpty ? '' : ' • ${p.notes}'}',
                      ],
                      by: p.creatorName,
                      onApprove: () => _approve(context, 'payments', p.id),
                      onReject: () => _reject(context, 'payments', p.id),
                      onEdit: null,
                    ),
                ],
                if (state.parties.isNotEmpty) ...[
                  _SectionTitle('مقاولين وموردين (${state.parties.length})'),
                  for (final p in state.parties)
                    _ReviewCard(
                      kind: p.kind.label,
                      title: p.name,
                      lines: [
                        if ((p.specialty ?? '').isNotEmpty) p.specialty!,
                        if ((p.phone ?? '').isNotEmpty) '\u2066${p.phone!}\u2069',
                      ],
                      by: p.creatorName,
                      onApprove: () => _approve(context, 'parties', p.id),
                      onReject: () => _reject(context, 'parties', p.id),
                      onEdit: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => PartyFormScreen(party: p, onSave: _saver(context, (d) => parties.updateParty(p.id, d))),
                        ),
                      ),
                    ),
                ],
                if (state.claims.isNotEmpty) ...[
                  _SectionTitle('مستخلصات وفواتير (${state.claims.length})'),
                  for (final c in state.claims)
                    _ReviewCard(
                      kind: c.partyKind?.claimLabel ?? 'مستخلص',
                      title: '${formatMoney(c.netAmount)} • ${c.partyName ?? ''}',
                      lines: [
                        [if (c.claimNo != null) 'رقم ${c.claimNo}', formatDate(c.date), if (c.projectName != null) c.projectName!].join(' • '),
                        if ((c.description ?? '').isNotEmpty) c.description!,
                        if (c.deductions > 0) 'الإجمالي ${formatMoney(c.grossAmount)} − خصم ${formatMoney(c.deductions)}',
                      ],
                      by: c.creatorName,
                      onApprove: () => _approve(context, 'claims', c.id),
                      onReject: () => _reject(context, 'claims', c.id),
                      onEdit: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => RepositoryProvider.value(
                            value: repo,
                            child: ClaimFormScreen(
                              kind: c.partyKind ?? PartyKind.contractor,
                              partyName: c.partyName ?? '',
                              claim: c,
                              onSave: _saver(context, (d) => parties.updateClaim(c.id, d)),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
                if (state.txns.isNotEmpty) ...[
                  _SectionTitle('حركات الخزنة (${state.txns.length})'),
                  for (final t in state.txns)
                    _ReviewCard(
                      kind: t.kind.label,
                      title: '${formatMoney(t.amount)}${t.kind == TxnKind.transfer ? '' : ' • ${t.category ?? ''}'}',
                      lines: [
                        t.kind == TxnKind.transfer
                            ? 'من ${t.accountName} إلى ${t.toAccountName}'
                            : t.partyName != null
                            ? 'دفعة لـ ${t.partyName} من ${t.accountName}'
                            : '${t.kind == TxnKind.expense ? 'من' : 'في'} ${t.accountName}${t.projectName == null ? '' : ' • مشروع ${t.projectName}'}',
                        '${formatDate(t.date)}${(t.description ?? '').isEmpty ? '' : ' • ${t.description}'}',
                      ],
                      by: t.creatorName,
                      onApprove: () => _approve(context, 'transactions', t.id),
                      onReject: () => _reject(context, 'transactions', t.id),
                      onEdit: () async {
                        final accounts = await treasury.fetchAccounts();
                        if (!context.mounted) return;
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => TxnFormScreen(
                              accounts: accounts.where((a) => a.isActive).toList(),
                              txn: t,
                              onSave: _saver(context, (d) => treasury.updateTxn(t.id, d)),
                            ),
                          ),
                        );
                      },
                    ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String text;
  const _SectionTitle(this.text);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8, top: 4),
        child: Text(text,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
      );
}

class _ReviewCard extends StatelessWidget {
  final String kind;
  final String title;
  final List<String> lines;
  final String? by;
  final VoidCallback onApprove;
  final VoidCallback onReject;
  final VoidCallback? onEdit;

  const _ReviewCard({
    required this.kind,
    required this.title,
    required this.lines,
    required this.by,
    required this.onApprove,
    required this.onReject,
    required this.onEdit,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('$kind: $title',
                style:
                    const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
            for (final l in lines) InfoLine(Icons.info_outline, l),
            if (by != null) InfoLine(Icons.person_outline, 'أضافه: $by'),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(42),
                      backgroundColor: const Color(0xFF16A34A),
                    ),
                    onPressed: onApprove,
                    icon: const Icon(Icons.check, size: 18),
                    label: const Text('اعتماد'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(42),
                      foregroundColor: const Color(0xFFDC2626),
                    ),
                    onPressed: onReject,
                    icon: const Icon(Icons.close, size: 18),
                    label: const Text('رفض'),
                  ),
                ),
                if (onEdit != null) ...[
                  const SizedBox(width: 8),
                  IconButton.outlined(
                    tooltip: 'تعديل',
                    onPressed: onEdit,
                    icon: const Icon(Icons.edit_outlined, size: 18),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}
