import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/formatters.dart';
import '../../../core/permissions.dart';
import '../../../core/review_status.dart';
import '../../../core/whatsapp.dart';
import '../../../core/widgets/cancel_approval.dart';
import '../../../core/widgets/common.dart';
import '../../auth/data/user_profile.dart';
import '../data/sales_models.dart';
import '../data/sales_repository.dart';
import '../logic/sales_cubits.dart';
import '../../treasury/data/treasury_models.dart';
import '../../treasury/data/treasury_repository.dart';
import 'contract_form_screen.dart';
import 'receipt_pdf.dart';

class ContractScreen extends StatefulWidget {
  const ContractScreen({super.key});

  /// بتفتح العقد من أي مكان (الشاشة الرئيسية، التقارير...)
  static Route<void> route(BuildContext context, String contractId) {
    final repo = context.read<SalesRepository>();
    final user = context.read<UserProfile>();
    return MaterialPageRoute(
      builder: (_) => MultiRepositoryProvider(
        providers: [RepositoryProvider.value(value: repo), RepositoryProvider.value(value: user)],
        child: BlocProvider(create: (_) => ContractCubit(repo, contractId)..load(), child: const ContractScreen()),
      ),
    );
  }

  @override
  State<ContractScreen> createState() => _ContractScreenState();
}

class _ContractScreenState extends State<ContractScreen> {
  bool _showPaid = false;

  void _edit(Contract k) {
    final cubit = context.read<ContractCubit>();
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ContractFormScreen(repo: cubit.repo, customerName: k.customerName ?? '', contract: k, onSave: cubit.update),
      ),
    );
  }

  Future<void> _delete() async {
    final ok = await confirm(context, title: 'مسح العقد', body: 'الوحدة هترجع متاحة. متأكد؟', confirmLabel: 'مسح', danger: true);
    if (!ok || !mounted) return;
    final error = await context.read<ContractCubit>().delete();
    if (!mounted) return;
    if (error != null) {
      showMessage(context, error, error: true);
    } else {
      Navigator.pop(context);
    }
  }

  Future<void> _collect(Installment i) async {
    final cubit = context.read<ContractCubit>();
    List<Account> accounts = const [];
    try {
      accounts = (await context.read<TreasuryRepository>().fetchAccounts()).where((a) => a.isActive).toList();
    } catch (_) {}
    if (!mounted) return;
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => CollectSheet(installment: i, accounts: accounts, onSave: cubit.collect),
    );
    if (saved == true && mounted) {
      final user = context.read<UserProfile>();
      final state = context.read<ContractCubit>().state;
      // آخر إيصال سجّله المستخدم ده على القسط ده
      final mine = state.payments.where((p) => p.installmentId == i.id && p.createdBy == user.id).toList()
        ..sort((a, b) => b.receiptNo.compareTo(a.receiptNo));
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
          content: Text(user.isReviewer ? 'اتسجل التحصيل ✓' : 'اتسجل التحصيل واتبعت للمراجعة'),
          duration: const Duration(seconds: 6),
          action: mine.isEmpty || state.contract == null
              ? null
              : SnackBarAction(label: 'ابعت الإيصال', onPressed: () => _share(mine.first, state.contract!)),
        ));
    }
  }

  /// تذكير واتساب بكل الأقساط المتأخرة في العقد ده
  Future<void> _remind(Contract k, List<Installment> all) async {
    final late = all.where((i) => i.payState == PayState.late).toList();
    if (late.isEmpty) return;
    String? phone;
    try {
      phone = (await context.read<SalesRepository>().fetchCustomer(k.customerId)).phone;
    } catch (_) {}
    if (!mounted) return;
    await openWhatsApp(
      context,
      phone,
      reminderText(
        customerName: k.customerName ?? '',
        unitTitle: k.unitTitle,
        projectName: k.projectName,
        items: [for (final i in late) ReminderItem(i.seq, i.dueDate, i.amount - i.paid)],
      ),
    );
  }

  Future<void> _share(Payment p, Contract k) async {
    try {
      await shareReceipt(p, k, all: context.read<ContractCubit>().state.payments);
    } catch (_) {
      if (mounted) showMessage(context, 'معرفناش نعمل الإيصال، جرّب تاني', error: true);
    }
  }

  Future<void> _deletePayment(Payment p) async {
    final ok = await confirm(context, title: 'مسح التحصيل', body: 'مسح إيصال رقم ${p.receiptNo}؟', confirmLabel: 'مسح', danger: true);
    if (!ok || !mounted) return;
    final error = await context.read<ContractCubit>().deletePayment(p.id);
    if (error != null && mounted) showMessage(context, error, error: true);
  }

  @override
  Widget build(BuildContext context) {
    final user = context.read<UserProfile>();
    return BlocConsumer<ContractCubit, ContractState>(
      listener: (context, s) {
        if (s.error != null && s.contract != null) showMessage(context, s.error!, error: true);
      },
      builder: (context, state) {
        final k = state.contract;
        final cubit = context.read<ContractCubit>();
        return Scaffold(
          appBar: AppBar(
            title: Text(k == null ? 'العقد' : 'عقد ${k.customerName ?? ''}'),
            actions: [
              if (k != null && k.status != ReviewStatus.approved && (canEdit(user, k) || canDelete(user, k)))
                PopupMenuButton<String>(
                  onSelected: (v) => v == 'edit' ? _edit(k) : _delete(),
                  itemBuilder: (_) => [
                    if (canEdit(user, k)) const PopupMenuItem(value: 'edit', child: Text('تعديل')),
                    if (canDelete(user, k)) const PopupMenuItem(value: 'delete', child: Text('مسح', style: TextStyle(color: Colors.red))),
                  ],
                ),
            ],
          ),
          body: Builder(builder: (context) {
            if (state.loading && k == null) return const Center(child: CircularProgressIndicator());
            if (state.error != null && k == null) return ErrorView(message: state.error!, onRetry: cubit.load);
            final approved = k!.status == ReviewStatus.approved;
            final unpaid = state.installments.where((i) => i.payState != PayState.paid).toList();
            final paidOnes = state.installments.where((i) => i.payState == PayState.paid).toList();
            return RefreshIndicator(
              onRefresh: cubit.load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 40),
                children: [
                  _Header(contract: k),
                  const SizedBox(height: 8),
                  if (!approved)
                    Card(
                      color: const Color(0xFFFFFBEB),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Text(
                          k.status == ReviewStatus.rejected
                              ? 'العقد اترفض. صلّحه من القايمة فوق وهيرجع للمراجعة.'
                              : 'العقد مستني المراجع. جدول الأقساط هيظهر هنا أول ما يتعتمد.',
                          style: const TextStyle(height: 1.6),
                        ),
                      ),
                    )
                  else ...[
                    Row(children: [
                      const Expanded(child: Text('جدول الأقساط', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold))),
                      Text('${paidOnes.length} من ${state.installments.length} مدفوع', style: const TextStyle(color: Colors.black54, fontSize: 13)),
                    ]),
                    const SizedBox(height: 8),
                    Card(
                      child: Column(children: [
                        for (final i in unpaid)
                          _InstallmentRow(
                            installment: i,
                            onCollect: i.collectable > 0 ? () => _collect(i) : null,
                            onRemind: i.payState == PayState.late ? () => _remind(k, state.installments) : null,
                          ),
                        if (paidOnes.isNotEmpty)
                          TextButton.icon(
                            onPressed: () => setState(() => _showPaid = !_showPaid),
                            icon: Icon(_showPaid ? Icons.expand_less : Icons.expand_more),
                            label: Text(_showPaid ? 'خبّي المدفوع' : 'ورّيني المدفوع (${paidOnes.length})'),
                          ),
                        if (_showPaid) for (final i in paidOnes) _InstallmentRow(installment: i),
                      ]),
                    ),
                    const SizedBox(height: 12),
                    Text('التحصيلات (${state.payments.length})', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 8),
                    if (state.payments.isEmpty)
                      const Text('مفيش تحصيلات لسه', style: TextStyle(color: Colors.black54))
                    else
                      Card(
                        child: Column(children: [
                          for (final p in state.payments)
                            _PaymentRow(
                              payment: p,
                              onShare: p.status == ReviewStatus.rejected ? null : () => _share(p, k),
                              onDelete: canDelete(user, p) ? () => _deletePayment(p) : null,
                              onCancel: user.isReviewer && p.status == ReviewStatus.approved
                                  ? () async {
                                      final ok = await cancelApproval(context, table: 'payments', id: p.id, what: 'إيصال ${p.receiptNo}');
                                      if (ok) cubit.load();
                                    }
                                  : null,
                            ),
                        ]),
                      ),
                  ],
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
  final Contract contract;
  const _Header({required this.contract});

  @override
  Widget build(BuildContext context) {
    final k = contract;
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Expanded(child: Text('${k.projectName} • ${k.unitTitle}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16))),
              StatusChip(k.status),
            ]),
            InfoLine(Icons.person_outline, k.customerName ?? ''),
            InfoLine(Icons.event_outlined, 'تاريخ العقد: ${formatDate(k.contractDate)}'),
            InfoLine(Icons.payments_outlined,
                'السعر ${formatMoney(k.totalPrice)} • مقدم ${formatMoney(k.downPayment)} • ${k.installmentsCount} قسط ${k.frequency.label}'),
            RejectReasonLine(k.rejectReason),
            if (k.status == ReviewStatus.approved) ...[
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(value: k.progress, minHeight: 10, backgroundColor: const Color(0xFFE5E7EB), color: scheme.primary),
              ),
              const SizedBox(height: 8),
              Row(children: [
                _Stat('اتدفع', formatMoney(k.paid), const Color(0xFF16A34A)),
                _Stat('الباقي', formatMoney(k.remaining), Colors.black87),
                _Stat('متأخر', formatMoney(k.lateAmount), k.lateAmount > 0 ? const Color(0xFFDC2626) : Colors.black45),
              ]),
            ],
          ],
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  const _Stat(this.label, this.value, this.color);

  @override
  Widget build(BuildContext context) => Expanded(
        child: Column(children: [
          FittedBox(fit: BoxFit.scaleDown, child: Text(value, style: TextStyle(fontWeight: FontWeight.bold, color: color))),
          Text(label, style: const TextStyle(fontSize: 12, color: Colors.black54)),
        ]),
      );
}

class _InstallmentRow extends StatelessWidget {
  final Installment installment;
  final VoidCallback? onCollect;
  final VoidCallback? onRemind;
  const _InstallmentRow({required this.installment, this.onCollect, this.onRemind});

  @override
  Widget build(BuildContext context) {
    final i = installment;
    final s = i.payState;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 12),
      leading: CircleAvatar(
        radius: 17,
        backgroundColor: s.color.withValues(alpha: 0.12),
        child: Text(i.seq == 0 ? 'م' : '${i.seq}', style: TextStyle(color: s.color, fontWeight: FontWeight.bold, fontSize: 13)),
      ),
      title: Text('${i.label} • ${formatMoney(i.amount)}', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
      subtitle: Text(
        [
          formatDate(i.dueDate),
          s.label,
          if (i.paid > 0 && s != PayState.paid) 'اتدفع ${formatMoney(i.paid)}',
          if (i.pendingAmount > 0) 'مستني مراجعة ${formatMoney(i.pendingAmount)}',
        ].join(' • '),
        style: TextStyle(fontSize: 12, color: s == PayState.late ? s.color : Colors.black54),
      ),
      trailing: onCollect == null && onRemind == null
          ? (s == PayState.paid ? Icon(Icons.check_circle, color: s.color) : null)
          : Row(mainAxisSize: MainAxisSize.min, children: [
              if (onRemind != null) WhatsAppButton(onPressed: onRemind!),
              if (onCollect != null)
                FilledButton.tonal(
                  style: FilledButton.styleFrom(minimumSize: const Size(64, 36), padding: const EdgeInsets.symmetric(horizontal: 12)),
                  onPressed: onCollect,
                  child: const Text('تحصيل'),
                ),
            ]),
    );
  }
}

class _PaymentRow extends StatelessWidget {
  final Payment payment;
  final VoidCallback? onShare;
  final VoidCallback? onDelete;
  final VoidCallback? onCancel;
  const _PaymentRow({required this.payment, this.onShare, this.onDelete, this.onCancel});

  @override
  Widget build(BuildContext context) {
    final p = payment;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 12),
      leading: const Icon(Icons.receipt_long_outlined),
      title: Text('إيصال ${p.receiptNo} • ${formatMoney(p.amount)}', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('${p.installmentLabel} • ${p.method.label} • ${formatDate(p.paidOn)}${p.creatorName == null ? '' : ' • ${p.creatorName}'}',
              style: const TextStyle(fontSize: 12)),
          if (p.status == ReviewStatus.rejected) RejectReasonLine(p.rejectReason),
        ],
      ),
      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
        StatusChip(p.status),
        if (onShare != null) IconButton(tooltip: 'ابعت الإيصال', onPressed: onShare, icon: const Icon(Icons.share_outlined, size: 20)),
        if (onCancel != null) CancelApprovalButton(onPressed: onCancel!),
        if (onDelete != null) IconButton(tooltip: 'مسح', onPressed: onDelete, icon: const Icon(Icons.delete_outline, size: 20)),
      ]),
    );
  }
}

/// تحصيل قسط (bottom sheet)
class CollectSheet extends StatefulWidget {
  final Installment installment;
  final List<Account> accounts;
  final Future<String?> Function(Map<String, dynamic>) onSave;
  const CollectSheet({super.key, required this.installment, this.accounts = const [], required this.onSave});

  @override
  State<CollectSheet> createState() => _CollectSheetState();
}

class _CollectSheetState extends State<CollectSheet> {
  final _formKey = GlobalKey<FormState>();
  late final _amount = TextEditingController(text: _fmt(widget.installment.collectable));
  final _notes = TextEditingController();
  PayMethod _method = PayMethod.cash;
  late String? _account = _defaultAccount(PayMethod.cash);

  /// الكاش للخزنة، والتحويل والشيك للبنك (ويقدر يغيّر)
  String? _defaultAccount(PayMethod m) {
    final want = m == PayMethod.cash ? AccountKind.cash : AccountKind.bank;
    return (widget.accounts.where((a) => a.kind == want).firstOrNull ?? widget.accounts.firstOrNull)?.id;
  }
  DateTime _date = DateTime.now();
  bool _saving = false;

  static String _fmt(num v) => v % 1 == 0 ? v.toInt().toString() : v.toStringAsFixed(2);

  @override
  void dispose() {
    _amount.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    final error = await widget.onSave({
      'installment_id': widget.installment.id,
      'amount': cleanAmount(_amount.text),
      'method': _method.db,
      if (_account != null) 'account_id': _account,
      'paid_on': dbDate(_date),
      'notes': _notes.text.trim().isEmpty ? null : _notes.text.trim(),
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
    final i = widget.installment;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: Form(
        key: _formKey,
        autovalidateMode: AutovalidateMode.onUserInteraction,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('تحصيل ${i.label}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            Text('قيمة القسط ${formatMoney(i.amount)} • الباقي ${formatMoney(i.collectable)}', style: const TextStyle(color: Colors.black54)),
            const SizedBox(height: 16),
            TextFormField(
              controller: _amount,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              textDirection: TextDirection.ltr,
              decoration: const InputDecoration(labelText: 'المبلغ المحصّل', prefixIcon: Icon(Icons.payments_outlined)),
              validator: (v) {
                final e = validateAmount(v, allowZero: false);
                if (e != null) return e;
                return num.parse(cleanAmount(v!)) > i.collectable ? 'أكبر من الباقي (${formatMoney(i.collectable)})' : null;
              },
            ),
            const SizedBox(height: 12),
            SegmentedButton<PayMethod>(
              showSelectedIcon: false,
              segments: [for (final m in PayMethod.values) ButtonSegment(value: m, label: Text(m.label))],
              selected: {_method},
              onSelectionChanged: (s) => setState(() {
                _method = s.first;
                _account = _defaultAccount(_method);
              }),
            ),
            if (widget.accounts.length > 1) ...[
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                key: ValueKey(_account),
                initialValue: _account,
                decoration: const InputDecoration(labelText: 'الفلوس دخلت في', prefixIcon: Icon(Icons.account_balance_wallet_outlined)),
                items: [for (final a in widget.accounts) DropdownMenuItem(value: a.id, child: Text(a.name))],
                onChanged: (v) => setState(() => _account = v),
              ),
            ],
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () async {
                final d = await showDatePicker(context: context, initialDate: _date, firstDate: DateTime(2015), lastDate: DateTime.now());
                if (d != null) setState(() => _date = d);
              },
              icon: const Icon(Icons.event_outlined, size: 18),
              label: Text('تاريخ التحصيل: ${formatDate(_date)}'),
            ),
            const SizedBox(height: 12),
            TextFormField(controller: _notes, decoration: const InputDecoration(labelText: 'ملاحظات (رقم الشيك مثلًا)')),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _saving ? null : _save,
              child: _saving
                  ? const SizedBox(height: 22, width: 22, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Text('تسجيل التحصيل'),
            ),
          ],
        ),
      ),
    );
  }
}
