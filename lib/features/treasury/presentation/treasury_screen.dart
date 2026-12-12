import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/formatters.dart';
import '../../../core/permissions.dart';
import '../../../core/review_status.dart';
import '../../../core/widgets/cancel_approval.dart';
import '../../../core/widgets/common.dart';
import '../../auth/data/user_profile.dart';
import '../../sales/data/sales_models.dart' show formatDate;
import '../data/treasury_models.dart';
import '../logic/treasury_cubit.dart';
import 'account_dialog.dart';
import 'txn_form_screen.dart';

const _green = Color(0xFF16A34A);
const _red = Color(0xFFDC2626);

/// الخزنة: أرصدة كل خزنة/بنك + دفتر الحركات
class TreasuryScreen extends StatelessWidget {
  const TreasuryScreen({super.key});

  Future<void> _newTxn(BuildContext context, {Txn? txn}) async {
    final cubit = context.read<TreasuryCubit>();
    final user = context.read<UserProfile>();
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => TxnFormScreen(
          accounts: cubit.state.activeAccounts,
          txn: txn,
          onSave: txn == null ? cubit.createTxn : (d) => cubit.updateTxn(txn.id, d),
        ),
      ),
    );
    if (saved == true && context.mounted) {
      showMessage(context, user.isReviewer ? 'اتسجلت الحركة ✓' : 'اتسجلت الحركة واتبعتت للمراجعة');
    }
  }

  Future<void> _delete(BuildContext context, LedgerEntry e) async {
    final ok = await confirm(context,
        title: 'مسح الحركة', body: 'مسح "${e.title}" بمبلغ ${formatMoney(e.amount)}؟', confirmLabel: 'مسح', danger: true);
    if (!ok || !context.mounted) return;
    final error = await context.read<TreasuryCubit>().deleteTxn(e.id);
    if (error != null && context.mounted) showMessage(context, error, error: true);
  }

  Future<void> _account(BuildContext context, {Account? account}) async {
    final cubit = context.read<TreasuryCubit>();
    final data = await showAccountDialog(context, account: account);
    if (data == null || !context.mounted) return;
    final error = account == null ? await cubit.createAccount(data) : await cubit.updateAccount(account.id, data);
    if (context.mounted) showMessage(context, error ?? 'اتحفظ ✓', error: error != null);
  }

  @override
  Widget build(BuildContext context) {
    final user = context.read<UserProfile>();
    return Scaffold(
      appBar: AppBar(
        title: const Text('الخزنة'),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _newTxn(context),
        icon: const Icon(Icons.add),
        label: const Text('حركة جديدة'),
      ),
      body: BlocBuilder<TreasuryCubit, TreasuryState>(
        builder: (context, state) {
          final cubit = context.read<TreasuryCubit>();
          if (state.loading && state.accounts.isEmpty) {
            return const Center(child: CircularProgressIndicator());
          }
          if (state.error != null && state.accounts.isEmpty) {
            return ErrorView(message: state.error!, onRetry: cubit.load);
          }
          final entries = state.visibleLedger;
          return RefreshIndicator(
            onRefresh: cubit.load,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
              children: [
                _TotalCard(total: state.totalBalance),
                const SizedBox(height: 10),
                SizedBox(
                  height: 112,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      for (final a in state.accounts)
                        _AccountCard(
                          account: a,
                          selected: state.accountId == a.id,
                          onTap: () => cubit.selectAccount(state.accountId == a.id ? null : a.id),
                          onLongPress: user.isReviewer ? () => _account(context, account: a) : null,
                        ),
                      if (user.isReviewer)
                        SizedBox(
                          width: 120,
                          child: Card(
                            child: InkWell(
                              borderRadius: BorderRadius.circular(12),
                              onTap: () => _account(context),
                              child: const Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                                Icon(Icons.add_card_outlined),
                                SizedBox(height: 6),
                                Text('خزنة جديدة', style: TextStyle(fontSize: 13)),
                              ]),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                if (user.isReviewer)
                  const Padding(
                    padding: EdgeInsets.only(top: 4),
                    child: Text('دوس على الخزنة تشوف حركاتها • دوس مطوّل تعدّلها',
                        style: TextStyle(fontSize: 12, color: Colors.black45)),
                  ),
                const SizedBox(height: 14),
                Row(children: [
                  Expanded(
                    child: Text(
                      state.accountId == null ? 'كل الحركات' : 'حركات ${state.accountName(state.accountId)}',
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                  ),
                  if (state.accountId != null)
                    TextButton(onPressed: () => cubit.selectAccount(null), child: const Text('ورّيني الكل')),
                  if (state.loading) const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                ]),
                const SizedBox(height: 6),
                if (entries.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 40),
                    child: Text('مفيش حركات لسه', textAlign: TextAlign.center, style: TextStyle(color: Colors.black54)),
                  )
                else
                  Card(
                    child: Column(children: [
                      for (final e in entries)
                        _LedgerRow(
                          entry: e,
                          accountLabel: state.accountId == null ? state.accountName(e.accountId) : null,
                          otherLabel: e.otherAccountId == null ? null : state.accountName(e.otherAccountId),
                          onEdit: e.isEditableRow && canEdit(user, e) && e.status != ReviewStatus.approved
                              ? () => _newTxn(context, txn: Txn.fromLedger(e))
                              : null,
                          onDelete: e.isEditableRow && canDelete(user, e) ? () => _delete(context, e) : null,
                          onCancel: user.isReviewer && e.status == ReviewStatus.approved
                              ? () async {
                                  final ok = await cancelApproval(context,
                                      table: e.source == 'payment' ? 'payments' : 'transactions', id: e.id, what: e.title);
                                  if (ok) cubit.load();
                                }
                              : null,
                        ),
                    ]),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _TotalCard extends StatelessWidget {
  final num total;
  const _TotalCard({required this.total});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      color: scheme.primary,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(children: [
          const Icon(Icons.savings_outlined, color: Colors.white, size: 32),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('إجمالي الفلوس المعتمدة', style: TextStyle(color: Colors.white70, fontSize: 13)),
              const SizedBox(height: 2),
              Text(formatMoney(total),
                  style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold)),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _AccountCard extends StatelessWidget {
  final Account account;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  const _AccountCard({required this.account, required this.selected, required this.onTap, this.onLongPress});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final a = account;
    return SizedBox(
      width: 190,
      child: Card(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: selected ? scheme.primary : Colors.black12, width: selected ? 2 : 1),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          onLongPress: onLongPress,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Icon(a.kind.icon, size: 18, color: a.isActive ? scheme.primary : Colors.black38),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(a.name,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontWeight: FontWeight.w600, color: a.isActive ? null : Colors.black38)),
                ),
              ]),
              const Spacer(),
              Text(formatMoney(a.balance),
                  style: TextStyle(
                      fontSize: 17, fontWeight: FontWeight.bold, color: a.balance < 0 ? _red : null)),
              Text(
                !a.isActive
                    ? 'مقفولة'
                    : a.pendingAmount == 0
                        ? a.kind.label
                        : 'مستني مراجعة ${a.pendingAmount > 0 ? '+' : ''}${formatNumber(a.pendingAmount)}',
                style: TextStyle(fontSize: 12, color: a.pendingAmount == 0 ? Colors.black45 : ReviewStatus.pending.color),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

class _LedgerRow extends StatelessWidget {
  final LedgerEntry entry;
  final String? accountLabel;
  final String? otherLabel;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;
  final VoidCallback? onCancel;
  const _LedgerRow({required this.entry, this.accountLabel, this.otherLabel, this.onEdit, this.onDelete, this.onCancel});

  @override
  Widget build(BuildContext context) {
    final e = entry;
    final dimmed = e.status != ReviewStatus.approved;
    final positive = e.signedAmount > 0;
    final color = dimmed ? Colors.black45 : (positive ? _green : _red);
    final sub = [
      formatDate(e.date),
      if (accountLabel != null && accountLabel!.isNotEmpty) accountLabel!,
      if (e.kind == 'transfer' && otherLabel != null) 'إلى $otherLabel',
      if (e.kind == 'transfer_in' && otherLabel != null) 'من $otherLabel',
      if ((e.description ?? '').isNotEmpty) e.description!,
    ].join(' • ');

    return ListTile(
      onTap: onEdit,
      trailing: onCancel == null ? null : CancelApprovalButton(onPressed: onCancel!),
      contentPadding: onCancel == null ? null : const EdgeInsetsDirectional.only(start: 16, end: 4),
      leading: CircleAvatar(
        backgroundColor: color.withValues(alpha: 0.12),
        child: Icon(e.icon, color: color, size: 20),
      ),
      title: Row(children: [
        Expanded(child: Text(e.title, overflow: TextOverflow.ellipsis)),
        Text('${positive ? '+' : '−'}${formatNumber(e.amount)}',
            textDirection: TextDirection.ltr,
            style: TextStyle(color: color, fontWeight: FontWeight.bold)),
      ]),
      subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(sub, style: const TextStyle(fontSize: 12.5)),
        if (e.status != ReviewStatus.approved)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Row(children: [
              StatusChip(e.status),
              const Spacer(),
              if (onDelete != null)
                InkWell(
                  onTap: onDelete,
                  child: const Padding(
                    padding: EdgeInsets.all(4),
                    child: Icon(Icons.delete_outline, size: 20, color: _red),
                  ),
                ),
            ]),
          ),
        RejectReasonLine(e.rejectReason),
      ]),
    );
  }
}
