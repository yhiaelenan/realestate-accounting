import 'package:supabase_flutter/supabase_flutter.dart';

import '../../sales/data/sales_models.dart' show dbDate;
import '../../treasury/data/treasury_models.dart';
import 'reports_models.dart';

class ReportsRepository {
  final SupabaseClient _db;
  ReportsRepository(this._db);

  Future<DashboardSummary> fetchDashboard() async {
    final res = await _db.rpc('dashboard_summary');
    return DashboardSummary.fromMap(Map<String, dynamic>.from(res as Map));
  }

  Future<List<DueItem>> fetchLate() async {
    final rows = await _db.from('late_installments_view').select().order('days_late', ascending: false);
    return rows.map(DueItem.fromMap).toList();
  }

  Future<List<DueItem>> fetchUpcoming({int days = 30}) async {
    final to = DateTime.now().add(Duration(days: days));
    final rows = await _db.from('upcoming_installments_view').select().lte('due_date', dbDate(to)).order('due_date', ascending: true);
    return rows.map(DueItem.fromMap).toList();
  }

  Future<List<ProjectSummary>> fetchProjectSummaries() async {
    final rows = await _db.from('project_summary_view').select().order('name', ascending: true);
    return rows.map(ProjectSummary.fromMap).toList();
  }

  Future<List<ExpenseRow>> fetchExpenseBreakdown() async {
    final rows = await _db.from('expense_breakdown_view').select().order('month', ascending: false);
    return rows.map(ExpenseRow.fromMap).toList();
  }

  /// حركات الخزنة المعتمدة في فترة (للكشف) + كل اللي قبلها علشان رصيد أول المدة
  Future<List<LedgerEntry>> fetchApprovedLedger({String? accountId, DateTime? to}) async {
    var q = _db.from('ledger_view').select().eq('status', 'approved');
    if (accountId != null) q = q.eq('account_id', accountId);
    if (to != null) q = q.lte('entry_date', dbDate(to));
    final rows = await q.order('entry_date', ascending: true).order('created_at', ascending: true).limit(20000);
    return rows.map(LedgerEntry.fromMap).toList();
  }

  /// كل الجداول للتصدير على Excel (اسم الجدول → صفوفه)
  Future<Map<String, List<Map<String, dynamic>>>> fetchExportTables() async {
    Future<List<Map<String, dynamic>>> all(String table, String order) async {
      final out = <Map<String, dynamic>>[];
      const page = 1000;
      for (var from = 0;; from += page) {
        final rows = await _db.from(table).select().order(order, ascending: true).range(from, from + page - 1);
        out.addAll(rows);
        if (rows.length < page) break;
      }
      return out;
    }

    final names = {
      'projects': 'created_at',
      'units': 'created_at',
      'customers_view': 'full_name',
      'contracts_view': 'contract_date',
      'installments_view': 'due_date',
      'payments': 'receipt_no',
      'account_balances': 'created_at',
      'ledger_view': 'entry_date',
      'parties_view': 'name',
      'claims': 'claim_date',
      'profiles': 'full_name',
    };
    final result = <String, List<Map<String, dynamic>>>{};
    for (final e in names.entries) {
      result[e.key] = await all(e.key, e.value);
    }
    return result;
  }
}
