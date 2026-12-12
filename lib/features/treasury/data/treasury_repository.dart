import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/errors.dart';
import 'treasury_models.dart';

class TreasuryRepository {
  final SupabaseClient _db;
  TreasuryRepository(this._db);

  static const _txnSelect = '*, creator:profiles!transactions_created_by_fkey(full_name), '
      'account:accounts!transactions_account_id_fkey(name), '
      'to_account:accounts!transactions_to_account_id_fkey(name), project:projects(name), party:parties(name)';

  // ---------------- الخزن ----------------
  Future<List<Account>> fetchAccounts() async {
    final rows = await _db.from('account_balances').select().order('created_at', ascending: true);
    return rows.map(Account.fromMap).toList();
  }

  Future<void> createAccount(Map<String, dynamic> data) async {
    final rows = await _db.from('accounts').insert(data).select('id');
    if (rows.isEmpty) throw const NotAllowedException('إضافة الخزن للمراجع بس');
  }

  Future<void> updateAccount(String id, Map<String, dynamic> data) async {
    final rows = await _db.from('accounts').update(data).eq('id', id).select('id');
    if (rows.isEmpty) throw const NotAllowedException('تعديل الخزن للمراجع بس');
  }

  // ---------------- الدفتر ----------------
  Future<List<LedgerEntry>> fetchLedger({String? accountId, int limit = 200}) async {
    var q = _db.from('ledger_view').select();
    if (accountId != null) q = q.eq('account_id', accountId);
    final rows = await q
        .order('entry_date', ascending: false)
        .order('created_at', ascending: false)
        .limit(limit);
    return rows.map(LedgerEntry.fromMap).toList();
  }

  // ---------------- الحركات ----------------
  Future<void> createTxn(Map<String, dynamic> data) async {
    await _db.from('transactions').insert(data);
  }

  Future<void> updateTxn(String id, Map<String, dynamic> data) async {
    final rows = await _db.from('transactions').update(data).eq('id', id).select('id');
    if (rows.isEmpty) throw const NotAllowedException('مش مسموح لك تعدّل الحركة دي');
  }

  Future<void> deleteTxn(String id) async {
    final rows = await _db.from('transactions').delete().eq('id', id).select('id');
    if (rows.isEmpty) throw const NotAllowedException('مينفعش تمسح حركة معتمدة أو حركة حد تاني');
  }

  /// المراجع بس: يلغي اعتماد تحصيل/حركة/مستخلص (table = payments | transactions | claims)
  Future<void> cancelApproval(String table, String id, String reason) async {
    await _db.rpc('cancel_approval', params: {'p_table': table, 'p_id': id, 'p_reason': reason});
  }

  // ---------------- المراجعة ----------------
  Future<List<Txn>> fetchPendingTxns() async {
    final rows = await _db.from('transactions').select(_txnSelect).eq('status', 'pending').order('updated_at', ascending: true);
    return rows.map(Txn.fromMap).toList();
  }

  Future<void> setReview(String id, {required bool approve, String? reason}) =>
      updateTxn(id, {'status': approve ? 'approved' : 'rejected', 'reject_reason': approve ? null : reason});
}
