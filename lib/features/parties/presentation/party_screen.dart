import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/formatters.dart';
import '../../../core/permissions.dart';
import '../../../core/review_status.dart';
import '../../../core/widgets/cancel_approval.dart';
import '../../../core/widgets/common.dart';
import '../../auth/data/user_profile.dart';
import '../../projects/data/projects_repository.dart';
import '../../sales/data/sales_models.dart' show dbDate, formatDate;
import '../../treasury/data/treasury_models.dart';
import '../../treasury/data/treasury_repository.dart';
import '../data/parties_repository.dart';
import '../data/party_models.dart';
import '../logic/parties_cubits.dart';
import '../../../core/share/file_share.dart';
import '../../reports/presentation/reports_screen.dart' show runExport;
import '../../reports/report_pdfs.dart';
import 'claim_form_screen.dart';
import 'party_form_screen.dart';

const _red = Color(0xFFDC2626);
const _green = Color(0xFF16A34A);

/// ملف المقاول/المورد: المستخلصات والدفعات والرصيد
class PartyScreen extends StatelessWidget {
  const PartyScreen({super.key});

  static Route<void> route(BuildContext context, String partyId) {
    final repo = context.read<PartiesRepository>();
    final treasury = context.read<TreasuryRepository>();
    final projects = context.read<ProjectsRepository>();
    final user = context.read<UserProfile>();
    return MaterialPageRoute(
      builder: (_) => MultiRepositoryProvider(
        providers: [
          RepositoryProvider.value(value: repo),
          RepositoryProvider.value(value: treasury),
          RepositoryProvider.value(value: projects),
          RepositoryProvider.value(value: user),
        ],
        child: BlocProvider(create: (_) => PartyCubit(repo, treasury, partyId)..load(), child: const PartyScreen()),
      ),
    );
  }

  void _msg(BuildContext context, String? error, String ok) {
    if (!context.mounted) return;
    showMessage(context, error ?? ok, error: error != null);
  }

  Future<void> _claim(BuildContext context, Party p, {Claim? claim}) async {
    final cubit = context.read<PartyCubit>();
    final user = context.read<UserProfile>();
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => RepositoryProvider.value(
          value: context.read<ProjectsRepository>(),
          child: ClaimFormScreen(
            kind: p.kind,
            partyName: p.name,
            claim: claim,
            onSave: claim == null ? cubit.createClaim : (d) => cubit.updateClaim(claim.id, d),
          ),
        ),
      ),
    );
    if (saved == true && context.mounted) {
      _msg(context, null, user.isReviewer ? 'اتحفظ ✓' : 'اتحفظ واتبعت للمراجعة');
    }
  }

  Future<void> _pay(BuildContext context, Party p) async {
    final cubit = context.read<PartyCubit>();
    final user = context.read<UserProfile>();
    List<Account> accounts = const [];
    try {
      accounts = (await context.read<TreasuryRepository>().fetchAccounts()).where((a) => a.isActive).toList();
    } catch (_) {}
    if (!context.mounted) return;
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _PaySheet(party: p, accounts: accounts, onSave: cubit.pay),
    );
    if (saved == true && context.mounted) {
      _msg(context, null, user.isReviewer ? 'اتسجلت الدفعة وخرجت من الخزنة ✓' : 'اتسجلت الدفعة واتبعتت للمراجعة');
    }
  }

  Future<void> _deleteParty(BuildContext context, Party p) async {
    final ok = await confirm(context, title: 'مسح ${p.kind.label}', body: 'مسح ${p.name}؟', confirmLabel: 'مسح', danger: true);
    if (!ok || !context.mounted) return;
    final error = await context.read<PartyCubit>().delete();
    if (!context.mounted) return;
    if (error != null) {
      showMessage(context, error, error: true);
    } else {
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = context.read<UserProfile>();
    return BlocBuilder<PartyCubit, PartyState>(
      builder: (context, state) {
        final cubit = context.read<PartyCubit>();
        final p = state.party;
        return Scaffold(
          appBar: AppBar(
            title: Text(p?.name ?? ''),
            actions: [
              if (p != null)
                IconButton(
                  tooltip: 'كشف حساب PDF',
                  icon: const Icon(Icons.picture_as_pdf_outlined),
                  onPressed: () => runExport(
                    context,
                    () async => (await partyStatementPdf(p, state.claims, state.payments), 'statement-${p.name}.pdf', pdfMime),
                  ),
                ),
              if (p != null && (canEdit(user, p) || canDelete(user, p)))
                PopupMenuButton<String>(
                  onSelected: (v) {
                    if (v == 'edit') {
                      Navigator.push(context, MaterialPageRoute(builder: (_) => PartyFormScreen(party: p, onSave: cubit.update)));
                    } else {
                      _deleteParty(context, p);
                    }
                  },
                  itemBuilder: (_) => [
                    if (canEdit(user, p)) const PopupMenuItem(value: 'edit', child: Text('تعديل البيانات')),
                    if (canDelete(user, p)) const PopupMenuItem(value: 'delete', child: Text('مسح')),
                  ],
                ),
            ],
          ),
          body: Builder(builder: (context) {
            if (p == null && state.loading) return const Center(child: CircularProgressIndicator());
            if (p == null) return ErrorView(message: state.error ?? 'حصل خطأ', onRetry: cubit.load);
            return RefreshIndicator(
              onRefresh: cubit.load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                children: [
                  _Header(party: p),
                  const SizedBox(height: 10),
                  Row(children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _claim(context, p),
                        icon: const Icon(Icons.post_add_outlined),
                        label: Text(p.kind == PartyKind.contractor ? 'مستخلص جديد' : 'فاتورة جديدة'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () => _pay(context, p),
                        icon: const Icon(Icons.payments_outlined),
                        label: const Text('دفعة'),
                      ),
                    ),
                  ]),
                  const SizedBox(height: 16),
                  Text('${p.kind.claimsLabel} (${state.claims.length})', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 6),
                  if (state.claims.isEmpty)
                    Text('مفيش ${p.kind.claimsLabel} لسه', style: const TextStyle(color: Colors.black54))
                  else
                    Card(
                      child: Column(children: [
                        for (final c in state.claims)
                          _ClaimRow(
                            claim: c,
                            label: p.kind.claimLabel,
                            onEdit: c.status != ReviewStatus.approved && canEdit(user, c) ? () => _claim(context, p, claim: c) : null,
                            onCancel: user.isReviewer && c.status == ReviewStatus.approved
                                ? () async {
                                    final ok = await cancelApproval(context, table: 'claims', id: c.id, what: p.kind.claimLabel);
                                    if (ok) cubit.load();
                                  }
                                : null,
                            onDelete: canDelete(user, c)
                                ? () async {
                                    final ok = await confirm(context, title: 'مسح', body: 'مسح ال${p.kind.claimLabel} ده؟', confirmLabel: 'مسح', danger: true);
                                    if (!ok) return;
                                    final e = await cubit.deleteClaim(c.id);
                                    if (context.mounted) _msg(context, e, 'اتمسح');
                                  }
                                : null,
                          ),
                      ]),
                    ),
                  const SizedBox(height: 16),
                  Text('الدفعات (${state.payments.length})', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 6),
                  if (state.payments.isEmpty)
                    const Text('مفيش دفعات لسه', style: TextStyle(color: Colors.black54))
                  else
                    Card(
                      child: Column(children: [
                        for (final pay in state.payments)
                          _PaymentRow(
                            payment: pay,
                            onCancel: user.isReviewer && pay.status == ReviewStatus.approved
                                ? () async {
                                    final ok = await cancelApproval(context, table: 'transactions', id: pay.id, what: 'دفعة ${formatMoney(pay.amount)}');
                                    if (ok) cubit.load();
                                  }
                                : null,
                            onDelete: canDelete(user, pay)
                                ? () async {
                                    final ok = await confirm(context, title: 'مسح الدفعة', body: 'مسح دفعة ${formatMoney(pay.amount)}؟', confirmLabel: 'مسح', danger: true);
                                    if (!ok) return;
                                    final e = await cubit.deletePayment(pay.id);
                                    if (context.mounted) _msg(context, e, 'اتمسحت');
                                  }
                                : null,
                          ),
                      ]),
                    ),
                ],
              ),
            );
          }),
        );
      },
    );
  }
}

class _Header extends StatelessWidget {
  final Party party;
  const _Header({required this.party});

  @override
  Widget build(BuildContext context) {
    final p = party;
    Widget stat(String label, num v, Color? c) => Expanded(
          child: Column(children: [
            Text(formatMoney(v), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: c)),
            Text(label, style: const TextStyle(fontSize: 12, color: Colors.black54)),
          ]),
        );
    final pending = p.claimsPending + p.paidPending;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(p.kind.icon, color: Theme.of(context).colorScheme.primary),
            const SizedBox(width: 8),
            Expanded(
              child: Text([p.kind.label, if ((p.specialty ?? '').isNotEmpty) p.specialty!].join(' • '),
                  style: const TextStyle(fontWeight: FontWeight.w600)),
            ),
            StatusChip(p.status),
          ]),
          if ((p.phone ?? '').isNotEmpty) InfoLine(Icons.phone_outlined, '\u2066${p.phone!}\u2069'),
          if ((p.notes ?? '').isNotEmpty) InfoLine(Icons.notes_outlined, p.notes!),
          RejectReasonLine(p.rejectReason),
          const Divider(height: 24),
          Row(children: [
            stat(p.kind.claimsLabel, p.claimsTotal, null),
            stat('اتدفعله', p.paidTotal, _green),
            stat(p.balance >= 0 ? 'الباقي ليه' : 'واخد مقدم', p.balance.abs(), p.balance > 0 ? _red : _green),
          ]),
          if (pending != 0)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                'مستني مراجعة: ${p.claimsPending > 0 ? '${p.kind.claimsLabel} ${formatMoney(p.claimsPending)}' : ''}'
                '${p.claimsPending > 0 && p.paidPending > 0 ? ' • ' : ''}'
                '${p.paidPending > 0 ? 'دفعات ${formatMoney(p.paidPending)}' : ''}',
                style: TextStyle(fontSize: 12, color: ReviewStatus.pending.color),
              ),
            ),
        ]),
      ),
    );
  }
}

class _ClaimRow extends StatelessWidget {
  final Claim claim;
  final String label;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;
  final VoidCallback? onCancel;
  const _ClaimRow({required this.claim, required this.label, this.onEdit, this.onDelete, this.onCancel});

  @override
  Widget build(BuildContext context) {
    final c = claim;
    return ListTile(
      onTap: onEdit,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12),
      title: Row(children: [
        Expanded(
          child: Text('$label${c.claimNo == null ? '' : ' رقم ${c.claimNo}'}',
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
        ),
        Text(formatMoney(c.netAmount), style: const TextStyle(fontWeight: FontWeight.bold)),
        if (onCancel != null) CancelApprovalButton(onPressed: onCancel!),
      ]),
      subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(
          [
            formatDate(c.date),
            if (c.projectName != null) c.projectName!,
            if ((c.description ?? '').isNotEmpty) c.description!,
          ].join(' • '),
          style: const TextStyle(fontSize: 12.5),
        ),
        if (c.deductions > 0)
          Text('الإجمالي ${formatMoney(c.grossAmount)} − خصم ${formatMoney(c.deductions)}', style: const TextStyle(fontSize: 12, color: Colors.black45)),
        if (c.status != ReviewStatus.approved)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Row(children: [
              StatusChip(c.status),
              const Spacer(),
              if (onDelete != null)
                InkWell(onTap: onDelete, child: const Padding(padding: EdgeInsets.all(4), child: Icon(Icons.delete_outline, size: 20, color: _red))),
            ]),
          ),
        RejectReasonLine(c.rejectReason),
      ]),
    );
  }
}

class _PaymentRow extends StatelessWidget {
  final PartyPayment payment;
  final VoidCallback? onDelete;
  final VoidCallback? onCancel;
  const _PaymentRow({required this.payment, this.onDelete, this.onCancel});

  @override
  Widget build(BuildContext context) {
    final p = payment;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 12),
      leading: const Icon(Icons.payments_outlined),
      title: Text(formatMoney(p.amount), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
      subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(
          [
            formatDate(p.date),
            if (p.accountName != null) 'من ${p.accountName}',
            if ((p.description ?? '').isNotEmpty) p.description!,
          ].join(' • '),
          style: const TextStyle(fontSize: 12.5),
        ),
        RejectReasonLine(p.rejectReason),
      ]),
      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
        StatusChip(p.status),
        if (onDelete != null) IconButton(tooltip: 'مسح', onPressed: onDelete, icon: const Icon(Icons.delete_outline, size: 20)),
        if (onCancel != null) CancelApprovalButton(onPressed: onCancel!),
      ]),
    );
  }
}

class _PaySheet extends StatefulWidget {
  final Party party;
  final List<Account> accounts;
  final Future<String?> Function(Map<String, dynamic>) onSave;
  const _PaySheet({required this.party, required this.accounts, required this.onSave});

  @override
  State<_PaySheet> createState() => _PaySheetState();
}

class _PaySheetState extends State<_PaySheet> {
  final _formKey = GlobalKey<FormState>();
  late final _amount = TextEditingController(text: widget.party.balance > 0 ? _fmt(widget.party.balance) : '');
  final _description = TextEditingController();
  late String? _account =
      (widget.accounts.where((a) => a.kind == AccountKind.bank).firstOrNull ?? widget.accounts.firstOrNull)?.id;
  DateTime _date = DateTime.now();
  bool _saving = false;

  static String _fmt(num v) => v % 1 == 0 ? v.toInt().toString() : v.toStringAsFixed(2);

  @override
  void dispose() {
    _amount.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    final error = await widget.onSave({
      'account_id': _account,
      'amount': cleanAmount(_amount.text),
      'txn_date': dbDate(_date),
      'description': _description.text.trim().isEmpty ? null : _description.text.trim(),
    });
    if (!mounted) return;
    setState(() => _saving = false);
    if (error != null) {
      showMessage(context, error, error: true);
    } else {
      Navigator.pop(context, true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.party;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: Form(
        key: _formKey,
        autovalidateMode: AutovalidateMode.onUserInteraction,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('دفعة لـ ${p.name}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          Text(p.balance > 0 ? 'الباقي ليه ${formatMoney(p.balance)}' : 'مفيش مستحق، الدفعة هتتحسب مقدم',
              style: const TextStyle(color: Colors.black54)),
          const SizedBox(height: 16),
          TextFormField(
            controller: _amount,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            textDirection: TextDirection.ltr,
            decoration: const InputDecoration(labelText: 'المبلغ', prefixIcon: Icon(Icons.payments_outlined)),
            validator: (v) => validateAmount(v, allowZero: false),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: _account,
            decoration: const InputDecoration(labelText: 'هتطلع من', prefixIcon: Icon(Icons.account_balance_wallet_outlined)),
            items: [for (final a in widget.accounts) DropdownMenuItem(value: a.id, child: Text('${a.name} • ${formatMoney(a.balance)}'))],
            onChanged: (v) => setState(() => _account = v),
            validator: (v) => v == null ? 'اختار الخزنة' : null,
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () async {
              final d = await showDatePicker(context: context, initialDate: _date, firstDate: DateTime(2015), lastDate: DateTime.now().add(const Duration(days: 365)));
              if (d != null) setState(() => _date = d);
            },
            icon: const Icon(Icons.event_outlined),
            label: Text('التاريخ: ${formatDate(_date)}'),
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _description,
            decoration: const InputDecoration(labelText: 'ملاحظات (اختياري)', hintText: 'مثلًا: شيك رقم 1234 / تحت حساب مستخلص 3'),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: _saving
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                : const Text('تسجيل الدفعة'),
          ),
        ]),
      ),
    );
  }
}
