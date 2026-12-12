import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/formatters.dart';
import '../../../core/review_status.dart';
import '../../../core/widgets/common.dart';
import '../../projects/data/project.dart';
import '../../projects/data/projects_repository.dart';
import '../../sales/data/sales_models.dart' show dbDate, formatDate;
import '../data/treasury_models.dart';

/// تسجيل مصروف / إيراد / تحويل بين خزنتين، أو تعديل حركة لسه متعتمدتش
class TxnFormScreen extends StatefulWidget {
  final List<Account> accounts;
  final Txn? txn;
  final Future<String?> Function(Map<String, dynamic>) onSave;

  const TxnFormScreen({super.key, required this.accounts, this.txn, required this.onSave});

  @override
  State<TxnFormScreen> createState() => _TxnFormScreenState();
}

class _TxnFormScreenState extends State<TxnFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late TxnKind _kind = widget.txn?.kind ?? TxnKind.expense;
  late String? _account = widget.txn?.accountId ?? widget.accounts.firstOrNull?.id;
  late String? _toAccount = widget.txn?.toAccountId;
  late String? _project = widget.txn?.projectId;
  late DateTime _date = widget.txn?.date ?? DateTime.now();
  late final _amount = TextEditingController(text: widget.txn == null ? '' : _fmt(widget.txn!.amount));
  late final _category = TextEditingController(text: widget.txn?.category);
  late final _description = TextEditingController(text: widget.txn?.description);
  List<Project> _projects = const [];
  bool _saving = false;

  static String _fmt(num v) => v % 1 == 0 ? v.toInt().toString() : v.toStringAsFixed(2);

  @override
  void initState() {
    super.initState();
    context.read<ProjectsRepository>().fetchProjects().then((list) {
      if (mounted) setState(() => _projects = list.where((p) => p.status == ReviewStatus.approved).toList());
    }).catchError((_) {});
  }

  @override
  void dispose() {
    _amount.dispose();
    _category.dispose();
    _description.dispose();
    super.dispose();
  }

  List<String> get _suggestions => switch (_kind) {
        TxnKind.expense => expenseCategories,
        TxnKind.income => incomeCategories,
        TxnKind.transfer => const [],
      };

  Future<void> _pickDate() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2015),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (d != null) setState(() => _date = d);
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    final transfer = _kind == TxnKind.transfer;
    final error = await widget.onSave({
      'kind': _kind.name,
      'account_id': _account,
      'to_account_id': transfer ? _toAccount : null,
      'amount': cleanAmount(_amount.text),
      'category': transfer || _category.text.trim().isEmpty ? null : _category.text.trim(),
      'project_id': transfer ? null : _project,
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
    final transfer = _kind == TxnKind.transfer;
    final editing = widget.txn != null;
    return Scaffold(
      appBar: AppBar(title: Text(editing ? 'تعديل الحركة' : 'حركة جديدة')),
      body: Form(
        key: _formKey,
        autovalidateMode: AutovalidateMode.onUserInteraction,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            SegmentedButton<TxnKind>(
              showSelectedIcon: false,
              segments: [
                for (final k in TxnKind.values) ButtonSegment(value: k, label: Text(k.label), icon: Icon(k.icon, size: 18)),
              ],
              selected: {_kind},
              onSelectionChanged: editing ? null : (s) => setState(() => _kind = s.first),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _amount,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              textDirection: TextDirection.ltr,
              decoration: const InputDecoration(labelText: 'المبلغ', prefixIcon: Icon(Icons.payments_outlined), suffixText: 'ج.م'),
              validator: (v) => validateAmount(v, allowZero: false),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _account,
              decoration: InputDecoration(
                labelText: switch (_kind) {
                  TxnKind.expense => 'اتصرف من',
                  TxnKind.income => 'دخل في',
                  TxnKind.transfer => 'من خزنة',
                },
                prefixIcon: const Icon(Icons.account_balance_wallet_outlined),
              ),
              items: [
                for (final a in widget.accounts)
                  DropdownMenuItem(value: a.id, child: Text('${a.name} • ${formatMoney(a.balance)}')),
              ],
              onChanged: (v) => setState(() => _account = v),
              validator: (v) => v == null ? 'اختار الخزنة' : null,
            ),
            if (transfer) ...[
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _toAccount,
                decoration: const InputDecoration(labelText: 'إلى خزنة', prefixIcon: Icon(Icons.call_received_rounded)),
                items: [
                  for (final a in widget.accounts.where((a) => a.id != _account))
                    DropdownMenuItem(value: a.id, child: Text(a.name)),
                ],
                onChanged: (v) => setState(() => _toAccount = v),
                validator: (v) => v == null ? 'اختار الخزنة اللي هتستلم' : (v == _account ? 'لازم خزنة مختلفة' : null),
              ),
            ] else ...[
              const SizedBox(height: 12),
              TextFormField(
                controller: _category,
                decoration: const InputDecoration(labelText: 'البند', prefixIcon: Icon(Icons.sell_outlined)),
                validator: (v) => (v ?? '').trim().isEmpty ? 'اختار أو اكتب البند' : null,
              ),
              const SizedBox(height: 6),
              Wrap(spacing: 6, runSpacing: 2, children: [
                for (final c in _suggestions)
                  ActionChip(
                    label: Text(c, style: const TextStyle(fontSize: 12.5)),
                    visualDensity: VisualDensity.compact,
                    onPressed: () => setState(() => _category.text = c),
                  ),
              ]),
              const SizedBox(height: 12),
              DropdownButtonFormField<String?>(
                initialValue: _projects.any((p) => p.id == _project) ? _project : null,
                key: ValueKey(_projects.length),
                decoration: const InputDecoration(labelText: 'على مشروع (اختياري)', prefixIcon: Icon(Icons.apartment_outlined)),
                items: [
                  const DropdownMenuItem<String?>(value: null, child: Text('مصروفات عامة')),
                  for (final p in _projects) DropdownMenuItem<String?>(value: p.id, child: Text(p.name)),
                ],
                onChanged: (v) => setState(() => _project = v),
              ),
            ],
            const SizedBox(height: 12),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.event_outlined),
              title: const Text('التاريخ'),
              trailing: Text(formatDate(_date), style: const TextStyle(fontWeight: FontWeight.w600)),
              onTap: _pickDate,
            ),
            TextFormField(
              controller: _description,
              maxLines: 2,
              decoration: const InputDecoration(labelText: 'تفاصيل (اختياري)', hintText: 'مثلًا: فاتورة رقم 45 من مورد الحديد'),
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: _saving ? null : _save,
              child: _saving
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : Text(editing ? 'حفظ التعديل' : 'حفظ الحركة'),
            ),
          ],
        ),
      ),
    );
  }
}
