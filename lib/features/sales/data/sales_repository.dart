import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/errors.dart';
import 'sales_models.dart';

class SalesRepository {
  final SupabaseClient _db;
  SalesRepository(this._db);

  static const _customerSelect = '*, creator:profiles!customers_created_by_fkey(full_name)';
  static const _paymentSelect =
      '*, creator:profiles!payments_created_by_fkey(full_name), installment:installments(seq, contract_id, contract:contracts(id, customer:customers(full_name)))';

  // ---------------- العملاء ----------------
  Future<List<Customer>> fetchCustomers() async {
    final rows = await _db.from('customers_view').select().order('full_name', ascending: true);
    return rows.map(Customer.fromMap).toList();
  }

  Future<Customer> fetchCustomer(String id) async =>
      Customer.fromMap(await _db.from('customers_view').select().eq('id', id).single());

  Future<void> createCustomer(Map<String, dynamic> data) async {
    await _db.from('customers').insert(data);
  }

  Future<void> updateCustomer(String id, Map<String, dynamic> data) =>
      _updateChecked('customers', id, data);

  Future<void> deleteCustomer(String id) => _deleteChecked('customers', id);

  // ---------------- العقود ----------------
  Future<List<Contract>> fetchContracts(String customerId) async {
    final rows = await _db
        .from('contracts_view')
        .select()
        .eq('customer_id', customerId)
        .order('contract_date', ascending: false);
    return rows.map(Contract.fromMap).toList();
  }

  Future<Contract> fetchContract(String id) async =>
      Contract.fromMap(await _db.from('contracts_view').select().eq('id', id).single());

  Future<List<AvailableUnit>> fetchAvailableUnits() async {
    final rows = await _db
        .from('units')
        .select('id, unit_type, unit_number, building, price, project:projects(name)')
        .eq('status', 'approved')
        .eq('sale_state', 'available')
        .order('unit_number', ascending: true);
    return rows.map(AvailableUnit.fromMap).toList();
  }

  Future<void> createContract(Map<String, dynamic> data) async {
    await _db.from('contracts').insert(data);
  }

  Future<void> updateContract(String id, Map<String, dynamic> data) =>
      _updateChecked('contracts', id, data);

  Future<void> deleteContract(String id) => _deleteChecked('contracts', id);

  Future<List<Installment>> fetchInstallments(String contractId) async {
    final rows = await _db
        .from('installments_view')
        .select()
        .eq('contract_id', contractId)
        .order('seq', ascending: true);
    return rows.map(Installment.fromMap).toList();
  }

  // ---------------- التحصيلات ----------------
  Future<List<Payment>> fetchPayments(String contractId) async {
    final rows = await _db
        .from('payments')
        .select('*, creator:profiles!payments_created_by_fkey(full_name), installment:installments!inner(seq, contract_id)')
        .eq('installment.contract_id', contractId)
        .order('receipt_no', ascending: false);
    return rows.map(Payment.fromMap).toList();
  }

  Future<void> createPayment(Map<String, dynamic> data) async {
    await _db.from('payments').insert(data);
  }

  Future<void> deletePayment(String id) => _deleteChecked('payments', id);

  // ---------------- المراجعة ----------------
  Future<List<Customer>> fetchPendingCustomers() async {
    final rows = await _db.from('customers').select(_customerSelect).eq('status', 'pending').order('updated_at', ascending: true);
    return rows.map(Customer.fromMap).toList();
  }

  Future<List<Contract>> fetchPendingContracts() async {
    final rows = await _db.from('contracts_view').select().eq('status', 'pending').order('updated_at', ascending: true);
    return rows.map(Contract.fromMap).toList();
  }

  Future<List<Payment>> fetchPendingPayments() async {
    final rows = await _db.from('payments').select(_paymentSelect).eq('status', 'pending').order('receipt_no', ascending: true);
    return rows.map(Payment.fromMap).toList();
  }

  /// table = 'customers' | 'contracts' | 'payments'
  Future<void> setReview(String table, String id, {required bool approve, String? reason}) =>
      _updateChecked(table, id, {
        'status': approve ? 'approved' : 'rejected',
        'reject_reason': approve ? null : reason,
      });

  Future<void> _updateChecked(String table, String id, Map<String, dynamic> data) async {
    final rows = await _db.from(table).update(data).eq('id', id).select('id');
    if (rows.isEmpty) throw const NotAllowedException('مش مسموح لك تعدّل البيانات دي');
  }

  Future<void> _deleteChecked(String table, String id) async {
    final rows = await _db.from(table).delete().eq('id', id).select('id');
    if (rows.isEmpty) {
      throw const NotAllowedException('مينفعش تمسح بيانات معتمدة أو بيانات حد تاني');
    }
  }
}
