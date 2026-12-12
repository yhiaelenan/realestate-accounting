import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/errors.dart';
import 'party_models.dart';

class PartiesRepository {
  final SupabaseClient _db;
  PartiesRepository(this._db);

  static const _claimSelect = '*, creator:profiles!claims_created_by_fkey(full_name), project:projects(name), party:parties(name, kind)';
  static const _paymentSelect = '*, creator:profiles!transactions_created_by_fkey(full_name), '
      'account:accounts!transactions_account_id_fkey(name), project:projects(name)';

  // ---------------- المقاولين والموردين ----------------
  Future<List<Party>> fetchParties() async {
    final rows = await _db.from('parties_view').select().order('name', ascending: true);
    return rows.map(Party.fromMap).toList();
  }

  Future<Party> fetchParty(String id) async =>
      Party.fromMap(await _db.from('parties_view').select().eq('id', id).single());

  Future<void> createParty(Map<String, dynamic> data) async {
    await _db.from('parties').insert(data);
  }

  Future<void> updateParty(String id, Map<String, dynamic> data) => _updateChecked('parties', id, data);
  Future<void> deleteParty(String id) => _deleteChecked('parties', id);

  // ---------------- المستخلصات / الفواتير ----------------
  Future<List<Claim>> fetchClaims(String partyId) async {
    final rows = await _db.from('claims').select(_claimSelect).eq('party_id', partyId).order('claim_date', ascending: false);
    return rows.map(Claim.fromMap).toList();
  }

  Future<void> createClaim(Map<String, dynamic> data) async {
    await _db.from('claims').insert(data);
  }

  Future<void> updateClaim(String id, Map<String, dynamic> data) => _updateChecked('claims', id, data);
  Future<void> deleteClaim(String id) => _deleteChecked('claims', id);

  // ---------------- الدفعات ----------------
  Future<List<PartyPayment>> fetchPayments(String partyId) async {
    final rows = await _db
        .from('transactions')
        .select(_paymentSelect)
        .eq('party_id', partyId)
        .order('txn_date', ascending: false);
    return rows.map(PartyPayment.fromMap).toList();
  }

  // ---------------- المراجعة ----------------
  Future<List<Party>> fetchPendingParties() async {
    final rows = await _db
        .from('parties')
        .select('*, creator:profiles!parties_created_by_fkey(full_name)')
        .eq('status', 'pending')
        .order('updated_at', ascending: true);
    return rows.map(Party.fromMap).toList();
  }

  Future<List<Claim>> fetchPendingClaims() async {
    final rows = await _db.from('claims').select(_claimSelect).eq('status', 'pending').order('updated_at', ascending: true);
    return rows.map(Claim.fromMap).toList();
  }

  /// table = parties | claims
  Future<void> setReview(String table, String id, {required bool approve, String? reason}) =>
      _updateChecked(table, id, {'status': approve ? 'approved' : 'rejected', 'reject_reason': approve ? null : reason});

  Future<void> _updateChecked(String table, String id, Map<String, dynamic> data) async {
    final rows = await _db.from(table).update(data).eq('id', id).select('id');
    if (rows.isEmpty) throw const NotAllowedException('مش مسموح لك تعدّل البيانات دي');
  }

  Future<void> _deleteChecked(String table, String id) async {
    final rows = await _db.from(table).delete().eq('id', id).select('id');
    if (rows.isEmpty) throw const NotAllowedException('مينفعش تمسح بيانات معتمدة أو بيانات حد تاني');
  }
}
