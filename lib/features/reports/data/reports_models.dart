import 'package:equatable/equatable.dart';

num _num(Object? v) => v is num ? v : num.tryParse('$v') ?? 0;

class DueItem extends Equatable {
  final String contractId;
  final String customerName;
  final String unitTitle;
  final String? projectName;
  final String? phone;
  final int seq;
  final DateTime dueDate;
  final num remaining;
  final int daysLate;

  const DueItem({
    required this.contractId,
    required this.customerName,
    required this.unitTitle,
    this.projectName,
    this.phone,
    required this.seq,
    required this.dueDate,
    required this.remaining,
    this.daysLate = 0,
  });

  String get label => seq == 0 ? 'المقدم' : 'القسط $seq';

  factory DueItem.fromMap(Map<String, dynamic> m) => DueItem(
        contractId: m['contract_id'] as String,
        customerName: (m['customer_name'] ?? '') as String,
        unitTitle: (m['unit_title'] ?? '') as String,
        projectName: m['project_name'] as String?,
        phone: m['phone'] as String?,
        seq: _num(m['seq']).toInt(),
        dueDate: DateTime.parse('${m['due_date']}'),
        remaining: _num(m['remaining']),
        daysLate: _num(m['days_late']).toInt(),
      );

  @override
  List<Object?> get props => [contractId, seq, remaining, dueDate];
}

class DashboardSummary extends Equatable {
  final num collectedMonth;
  final num expensesMonth;
  final num incomeMonth;
  final num lateTotal;
  final int lateCustomers;
  final num cashTotal;
  final num dueToParties;
  final int unitsAvailable;
  final int unitsReserved;
  final int unitsSold;
  final int pendingReviews;
  final List<DueItem> upcoming;
  final List<DueItem> late;

  const DashboardSummary({
    this.collectedMonth = 0,
    this.expensesMonth = 0,
    this.incomeMonth = 0,
    this.lateTotal = 0,
    this.lateCustomers = 0,
    this.cashTotal = 0,
    this.dueToParties = 0,
    this.unitsAvailable = 0,
    this.unitsReserved = 0,
    this.unitsSold = 0,
    this.pendingReviews = 0,
    this.upcoming = const [],
    this.late = const [],
  });

  factory DashboardSummary.fromMap(Map<String, dynamic> m) => DashboardSummary(
        collectedMonth: _num(m['collected_month']),
        expensesMonth: _num(m['expenses_month']),
        incomeMonth: _num(m['income_month']),
        lateTotal: _num(m['late_total']),
        lateCustomers: _num(m['late_customers']).toInt(),
        cashTotal: _num(m['cash_total']),
        dueToParties: _num(m['due_to_parties']),
        unitsAvailable: _num(m['units_available']).toInt(),
        unitsReserved: _num(m['units_reserved']).toInt(),
        unitsSold: _num(m['units_sold']).toInt(),
        pendingReviews: _num(m['pending_reviews']).toInt(),
        upcoming: [for (final x in (m['upcoming'] as List? ?? const [])) DueItem.fromMap(Map<String, dynamic>.from(x as Map))],
        late: [for (final x in (m['late'] as List? ?? const [])) DueItem.fromMap(Map<String, dynamic>.from(x as Map))],
      );

  @override
  List<Object?> get props => [collectedMonth, expensesMonth, incomeMonth, lateTotal, cashTotal, dueToParties, pendingReviews, upcoming, late];
}

class ProjectSummary extends Equatable {
  final String id;
  final String name;
  final int unitsTotal;
  final int unitsAvailable;
  final int unitsReserved;
  final int unitsSold;
  final num salesTotal;
  final num collected;
  final num lateAmount;
  final num expenses;
  final num otherIncome;
  final num claimsTotal;

  const ProjectSummary({
    required this.id,
    required this.name,
    this.unitsTotal = 0,
    this.unitsAvailable = 0,
    this.unitsReserved = 0,
    this.unitsSold = 0,
    this.salesTotal = 0,
    this.collected = 0,
    this.lateAmount = 0,
    this.expenses = 0,
    this.otherIncome = 0,
    this.claimsTotal = 0,
  });

  num get remainingSales => salesTotal - collected;
  num get net => collected + otherIncome - expenses;

  factory ProjectSummary.fromMap(Map<String, dynamic> m) => ProjectSummary(
        id: m['id'] as String,
        name: m['name'] as String,
        unitsTotal: _num(m['units_total']).toInt(),
        unitsAvailable: _num(m['units_available']).toInt(),
        unitsReserved: _num(m['units_reserved']).toInt(),
        unitsSold: _num(m['units_sold']).toInt(),
        salesTotal: _num(m['sales_total']),
        collected: _num(m['collected']),
        lateAmount: _num(m['late_amount']),
        expenses: _num(m['expenses']),
        otherIncome: _num(m['other_income']),
        claimsTotal: _num(m['claims_total']),
      );

  @override
  List<Object?> get props => [id, name, unitsTotal, salesTotal, collected, expenses];
}

class ExpenseRow extends Equatable {
  final String? projectId;
  final String category;
  final DateTime month;
  final num total;
  final int entries;

  const ExpenseRow({this.projectId, required this.category, required this.month, required this.total, this.entries = 0});

  factory ExpenseRow.fromMap(Map<String, dynamic> m) => ExpenseRow(
        projectId: m['project_id'] as String?,
        category: (m['category'] ?? 'بدون بند') as String,
        month: DateTime.parse('${m['month']}'),
        total: _num(m['total']),
        entries: _num(m['entries']).toInt(),
      );

  @override
  List<Object?> get props => [projectId, category, month, total];
}
