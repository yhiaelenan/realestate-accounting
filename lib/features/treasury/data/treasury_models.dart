import 'package:equatable/equatable.dart';
import 'package:flutter/material.dart';

import '../../../core/review_status.dart';

num _num(Object? v) => v is num ? v : num.tryParse('$v') ?? 0;

// ---------------------------------------------------------------- الخزن
enum AccountKind {
  cash,
  bank;

  static AccountKind fromDb(Object? v) =>
      AccountKind.values.firstWhere((k) => k.name == v, orElse: () => AccountKind.cash);

  String get label => this == cash ? 'خزنة نقدي' : 'حساب بنك';
  IconData get icon => this == cash ? Icons.account_balance_wallet_outlined : Icons.account_balance_outlined;
}

class Account extends Equatable {
  final String id;
  final String name;
  final AccountKind kind;
  final num openingBalance;
  final bool isActive;
  final num balance;
  final num pendingAmount;

  const Account({
    required this.id,
    required this.name,
    required this.kind,
    this.openingBalance = 0,
    this.isActive = true,
    this.balance = 0,
    this.pendingAmount = 0,
  });

  factory Account.fromMap(Map<String, dynamic> m) => Account(
        id: m['id'] as String,
        name: m['name'] as String,
        kind: AccountKind.fromDb(m['kind']),
        openingBalance: _num(m['opening_balance']),
        isActive: m['is_active'] as bool? ?? true,
        balance: _num(m['balance'] ?? m['opening_balance']),
        pendingAmount: _num(m['pending_amount']),
      );

  @override
  List<Object?> get props => [id, name, kind, openingBalance, isActive, balance, pendingAmount];
}

// ---------------------------------------------------------------- الحركات
enum TxnKind {
  expense,
  income,
  transfer;

  static TxnKind fromDb(Object? v) =>
      TxnKind.values.firstWhere((k) => k.name == v, orElse: () => TxnKind.expense);

  String get label => switch (this) {
        TxnKind.expense => 'مصروف',
        TxnKind.income => 'إيراد',
        TxnKind.transfer => 'تحويل',
      };

  IconData get icon => switch (this) {
        TxnKind.expense => Icons.arrow_upward_rounded,
        TxnKind.income => Icons.arrow_downward_rounded,
        TxnKind.transfer => Icons.swap_horiz_rounded,
      };
}

/// بنود جاهزة علشان التقارير تطلع مرتبة (والمدخل يقدر يكتب غيرها)
const expenseCategories = [
  'مواد بناء', 'عمالة', 'مقاولين', 'عمولات', 'كهرباء ومياه', 'رواتب', 'إيجار', 'مصاريف إدارية', 'نثريات',
];
const incomeCategories = ['إيجارات', 'تشطيبات', 'رسوم صيانة', 'إيرادات أخرى'];

/// صف واحد في دفتر الحركات (حركة أو تحصيل قسط)
class LedgerEntry extends Equatable with Reviewable {
  final String id;
  final String source; // transaction | payment
  final String kind; // expense | income | transfer | transfer_in | collection
  final String accountId;
  final String? otherAccountId;
  final num signedAmount;
  final num amount;
  final DateTime date;
  final String? category;
  final String? description;
  final String? projectId;
  final String? partyName;
  @override
  final ReviewStatus status;
  @override
  final String? createdBy;
  @override
  final String? creatorName;
  @override
  final String? rejectReason;

  const LedgerEntry({
    required this.id,
    required this.source,
    required this.kind,
    required this.accountId,
    this.otherAccountId,
    required this.signedAmount,
    required this.amount,
    required this.date,
    this.category,
    this.description,
    this.projectId,
    this.partyName,
    required this.status,
    this.createdBy,
    this.creatorName,
    this.rejectReason,
  });

  /// دفعة مقاول/مورد بتتعدّل من ملفه مش من الخزنة
  bool get isPartyPayment => partyName != null;

  bool get isTransaction => source == 'transaction';

  /// التحويل الداخل نسخة من نفس الحركة، بيتعدّل من ناحية الخزنة اللي طلع منها
  bool get isEditableRow => isTransaction && kind != 'transfer_in' && !isPartyPayment;

  String get title => switch (kind) {
        'expense' => partyName != null ? 'دفعة • $partyName' : (category ?? 'مصروف'),
        'income' => category ?? 'إيراد',
        'transfer' => 'تحويل لخزنة تانية',
        'transfer_in' => 'تحويل من خزنة تانية',
        _ => 'تحصيل قسط',
      };

  IconData get icon => switch (kind) {
        'expense' => Icons.arrow_upward_rounded,
        'income' => Icons.arrow_downward_rounded,
        'collection' => Icons.receipt_long_outlined,
        _ => Icons.swap_horiz_rounded,
      };

  factory LedgerEntry.fromMap(Map<String, dynamic> m) => LedgerEntry(
        id: m['id'] as String,
        source: m['source'] as String,
        kind: m['kind'] as String,
        accountId: m['account_id'] as String,
        otherAccountId: m['other_account_id'] as String?,
        signedAmount: _num(m['signed_amount']),
        amount: _num(m['amount']),
        date: DateTime.parse('${m['entry_date']}'),
        category: m['category'] as String?,
        description: m['description'] as String?,
        projectId: m['project_id'] as String?,
        partyName: m['party_name'] as String?,
        status: ReviewStatus.fromDb(m['status']),
        createdBy: m['created_by'] as String?,
        creatorName: (m['creator'] as Map?)?['full_name'] as String?,
        rejectReason: m['reject_reason'] as String?,
      );

  @override
  List<Object?> get props => [id, kind, accountId, signedAmount, status, rejectReason, description, category, date];
}

/// حركة مستنية مراجعة (من جدول transactions مباشرة)
class Txn extends Equatable with Reviewable {
  final String id;
  final TxnKind kind;
  final String accountId;
  final String? toAccountId;
  final num amount;
  final String? category;
  final String? projectId;
  final DateTime date;
  final String? description;
  final String? accountName;
  final String? toAccountName;
  final String? projectName;
  final String? partyId;
  final String? partyName;
  @override
  final ReviewStatus status;
  @override
  final String? createdBy;
  @override
  final String? creatorName;
  @override
  final String? rejectReason;

  const Txn({
    required this.id,
    required this.kind,
    required this.accountId,
    this.toAccountId,
    required this.amount,
    this.category,
    this.projectId,
    required this.date,
    this.description,
    this.accountName,
    this.toAccountName,
    this.projectName,
    this.partyId,
    this.partyName,
    required this.status,
    this.createdBy,
    this.creatorName,
    this.rejectReason,
  });

  factory Txn.fromMap(Map<String, dynamic> m) => Txn(
        id: m['id'] as String,
        kind: TxnKind.fromDb(m['kind']),
        accountId: m['account_id'] as String,
        toAccountId: m['to_account_id'] as String?,
        amount: _num(m['amount']),
        category: m['category'] as String?,
        projectId: m['project_id'] as String?,
        date: DateTime.parse('${m['txn_date']}'),
        description: m['description'] as String?,
        accountName: (m['account'] as Map?)?['name'] as String?,
        toAccountName: (m['to_account'] as Map?)?['name'] as String?,
        projectName: (m['project'] as Map?)?['name'] as String?,
        partyId: m['party_id'] as String?,
        partyName: (m['party'] as Map?)?['name'] as String?,
        status: ReviewStatus.fromDb(m['status']),
        createdBy: m['created_by'] as String?,
        creatorName: (m['creator'] as Map?)?['full_name'] as String?,
        rejectReason: m['reject_reason'] as String?,
      );

  /// من صف الدفتر (علشان شاشة التعديل)
  factory Txn.fromLedger(LedgerEntry e) => Txn(
        id: e.id,
        kind: TxnKind.fromDb(e.kind),
        accountId: e.accountId,
        toAccountId: e.otherAccountId,
        amount: e.amount,
        category: e.category,
        projectId: e.projectId,
        date: e.date,
        description: e.description,
        status: e.status,
        createdBy: e.createdBy,
        rejectReason: e.rejectReason,
      );

  @override
  List<Object?> get props => [id, kind, accountId, toAccountId, amount, category, projectId, date, description, status, rejectReason];
}
