import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/formatters.dart';
import '../../../core/permissions.dart';
import '../../../core/review_status.dart';
import '../../../core/widgets/common.dart';
import '../../auth/data/user_profile.dart';
import '../data/sales_models.dart';
import '../data/sales_repository.dart';
import '../logic/sales_cubits.dart';
import '../../../core/share/file_share.dart';
import '../../reports/presentation/reports_screen.dart' show runExport;
import '../../reports/report_pdfs.dart';
import 'contract_form_screen.dart';
import 'contract_screen.dart';
import 'customer_form_screen.dart';

class CustomerScreen extends StatelessWidget {
  const CustomerScreen({super.key});

  void _edit(BuildContext context, Customer c) {
    final cubit = context.read<CustomerCubit>();
    Navigator.push(context, MaterialPageRoute(builder: (_) => CustomerFormScreen(customer: c, onSave: cubit.update)));
  }

  Future<void> _delete(BuildContext context, Customer c) async {
    final ok = await confirm(context, title: 'مسح العميل', body: 'متأكد إنك عايز تمسح "${c.fullName}"؟', confirmLabel: 'مسح', danger: true);
    if (!ok || !context.mounted) return;
    final error = await context.read<CustomerCubit>().delete();
    if (!context.mounted) return;
    if (error != null) {
      showMessage(context, error, error: true);
    } else {
      Navigator.pop(context);
    }
  }

  void _newContract(BuildContext context, Customer c) {
    final cubit = context.read<CustomerCubit>();
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ContractFormScreen(repo: cubit.repo, customerName: c.fullName, onSave: cubit.createContract),
      ),
    );
  }

  Future<void> _openContract(BuildContext context, Contract k) async {
    final repo = context.read<SalesRepository>();
    final user = context.read<UserProfile>();
    final cubit = context.read<CustomerCubit>();
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => MultiRepositoryProvider(
          providers: [RepositoryProvider.value(value: repo), RepositoryProvider.value(value: user)],
          child: BlocProvider(create: (_) => ContractCubit(repo, k.id)..load(), child: const ContractScreen()),
        ),
      ),
    );
    cubit.load();
  }

  @override
  Widget build(BuildContext context) {
    final user = context.read<UserProfile>();
    return BlocBuilder<CustomerCubit, CustomerState>(
      builder: (context, state) {
        final c = state.customer;
        return Scaffold(
          appBar: AppBar(
            title: Text(c?.fullName ?? 'العميل'),
            actions: [
              if (c != null)
                IconButton(
                  tooltip: 'كشف حساب PDF',
                  icon: const Icon(Icons.picture_as_pdf_outlined),
                  onPressed: () {
                    final repo = context.read<SalesRepository>();
                    final contracts = state.contracts.where((k) => k.status != ReviewStatus.rejected).toList();
                    runExport(context, () async {
                      final list = <ContractStatement>[];
                      for (final k in contracts) {
                        final r = await Future.wait([repo.fetchInstallments(k.id), repo.fetchPayments(k.id)]);
                        list.add(ContractStatement(k, r[0] as List<Installment>, r[1] as List<Payment>));
                      }
                      return (await customerStatementPdf(c, list), 'statement-${c.fullName}.pdf', pdfMime);
                    });
                  },
                ),
              if (c != null && (canEdit(user, c) || canDelete(user, c)))
                PopupMenuButton<String>(
                  onSelected: (v) => v == 'edit' ? _edit(context, c) : _delete(context, c),
                  itemBuilder: (_) => [
                    if (canEdit(user, c)) const PopupMenuItem(value: 'edit', child: Text('تعديل')),
                    if (canDelete(user, c)) const PopupMenuItem(value: 'delete', child: Text('مسح', style: TextStyle(color: Colors.red))),
                  ],
                ),
            ],
          ),
          floatingActionButton: c == null || c.status == ReviewStatus.rejected
              ? null
              : FloatingActionButton.extended(
                  onPressed: () => _newContract(context, c),
                  icon: const Icon(Icons.post_add),
                  label: const Text('عقد جديد'),
                ),
          body: Builder(builder: (context) {
            final cubit = context.read<CustomerCubit>();
            if (state.loading && c == null) return const Center(child: CircularProgressIndicator());
            if (state.error != null && c == null) return ErrorView(message: state.error!, onRetry: cubit.load);
            return RefreshIndicator(
              onRefresh: cubit.load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 90),
                children: [
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(children: [
                            Expanded(child: Text(c!.fullName, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold))),
                            StatusChip(c.status),
                          ]),
                          if ((c.phone ?? '').isNotEmpty) InfoLine(Icons.phone_outlined, '\u2066${c.phone!}\u2069'),
                          if ((c.address ?? '').isNotEmpty) InfoLine(Icons.home_outlined, c.address!),
                          if ((c.nationalId ?? '').isNotEmpty) InfoLine(Icons.badge_outlined, c.nationalId!),
                          if (c.lateAmount > 0) InfoLine(Icons.warning_amber_rounded, 'عليه متأخرات: ${formatMoney(c.lateAmount)}'),
                          RejectReasonLine(c.rejectReason),
                          if (c.status == ReviewStatus.pending)
                            const Padding(
                              padding: EdgeInsets.only(top: 6),
                              child: Text('العقود بتتعتمد بعد ما العميل يتعتمد', style: TextStyle(fontSize: 12, color: Colors.black54)),
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text('العقود (${state.contracts.length})', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  if (state.contracts.isEmpty)
                    const Padding(
                      padding: EdgeInsets.only(top: 30),
                      child: Text('مفيش عقود لسه. دوس "عقد جديد".', textAlign: TextAlign.center, style: TextStyle(color: Colors.black54)),
                    )
                  else
                    for (final k in state.contracts) ContractCard(contract: k, onTap: () => _openContract(context, k)),
                ],
              ),
            );
          }),
        );
      },
    );
  }
}

class ContractCard extends StatelessWidget {
  final Contract contract;
  final VoidCallback onTap;
  const ContractCard({super.key, required this.contract, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final k = contract;
    final scheme = Theme.of(context).colorScheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Expanded(
                  child: Text('${k.projectName ?? ''} • ${k.unitTitle ?? ''}',
                      overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                ),
                StatusChip(k.status),
              ]),
              InfoLine(Icons.payments_outlined, '${formatMoney(k.totalPrice)} • ${k.installmentsCount} قسط ${k.frequency.label}'),
              if (k.status == ReviewStatus.approved) ...[
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(value: k.progress, minHeight: 8, backgroundColor: const Color(0xFFE5E7EB), color: scheme.primary),
                ),
                const SizedBox(height: 6),
                Row(children: [
                  Expanded(child: Text('اتدفع ${formatMoney(k.paid)}', style: const TextStyle(fontSize: 12.5))),
                  if (k.lateAmount > 0)
                    Text('متأخر ${formatMoney(k.lateAmount)}', style: const TextStyle(fontSize: 12.5, color: Color(0xFFDC2626), fontWeight: FontWeight.w600))
                  else if (k.nextDueDate != null)
                    Text('القادم: ${formatDate(k.nextDueDate)}', style: const TextStyle(fontSize: 12.5, color: Colors.black54)),
                ]),
              ],
              RejectReasonLine(k.rejectReason),
            ],
          ),
        ),
      ),
    );
  }
}
