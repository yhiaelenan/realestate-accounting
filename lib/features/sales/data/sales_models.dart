import 'package:equatable/equatable.dart';
import 'package:flutter/material.dart';

import '../../../core/review_status.dart';

num _num(Object? v) => v is num ? v : num.tryParse('$v') ?? 0;
DateTime? _date(Object? v) => v == null ? null : DateTime.tryParse('$v');
String dbDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

const _months = [
  'يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو',
  'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر',
];
String formatDate(DateTime? d) =>
    d == null ? '—' : '${d.day} ${_months[d.month - 1]} ${d.year}';

// ---------------------------------------------------------------- العملاء
class Customer extends Equatable with Reviewable {
  final String id;
  final String fullName;
  final String? phone;
  final String? nationalId;
  final String? address;
  final String? notes;
  final int contractsCount;
  final num lateAmount;
  @override
  final ReviewStatus status;
  @override
  final String? createdBy;
  @override
  final String? creatorName;
  @override
  final String? rejectReason;

  const Customer({
    required this.id,
    required this.fullName,
    this.phone,
    this.nationalId,
    this.address,
    this.notes,
    this.contractsCount = 0,
    this.lateAmount = 0,
    required this.status,
    this.createdBy,
    this.creatorName,
    this.rejectReason,
  });

  factory Customer.fromMap(Map<String, dynamic> m) => Customer(
        id: m['id'] as String,
        fullName: m['full_name'] as String,
        phone: m['phone'] as String?,
        nationalId: m['national_id'] as String?,
        address: m['address'] as String?,
        notes: m['notes'] as String?,
        contractsCount: _num(m['contracts_count']).toInt(),
        lateAmount: _num(m['late_amount']),
        status: ReviewStatus.fromDb(m['status']),
        createdBy: m['created_by'] as String?,
        creatorName: (m['creator'] as Map?)?['full_name'] as String?,
        rejectReason: m['reject_reason'] as String?,
      );

  @override
  List<Object?> get props =>
      [id, fullName, phone, nationalId, address, notes, contractsCount, lateAmount, status, rejectReason];
}

// ---------------------------------------------------------------- العقود
enum PayFrequency {
  monthly,
  quarterly,
  semiannual,
  annual;

  static PayFrequency fromDb(Object? v) =>
      PayFrequency.values.firstWhere((f) => f.name == v, orElse: () => PayFrequency.monthly);

  String get label => switch (this) {
        PayFrequency.monthly => 'شهري',
        PayFrequency.quarterly => 'ربع سنوي',
        PayFrequency.semiannual => 'نص سنوي',
        PayFrequency.annual => 'سنوي',
      };

  int get months => switch (this) {
        PayFrequency.monthly => 1,
        PayFrequency.quarterly => 3,
        PayFrequency.semiannual => 6,
        PayFrequency.annual => 12,
      };
}

class Contract extends Equatable with Reviewable {
  final String id;
  final String customerId;
  final String unitId;
  final DateTime contractDate;
  final num totalPrice;
  final num downPayment;
  final int installmentsCount;
  final PayFrequency frequency;
  final DateTime firstDueDate;
  final String? notes;
  final String? customerName;
  final String? unitTitle;
  final String? projectName;
  final num paid;
  final num lateAmount;
  final DateTime? nextDueDate;
  @override
  final ReviewStatus status;
  @override
  final String? createdBy;
  @override
  final String? creatorName;
  @override
  final String? rejectReason;

  const Contract({
    required this.id,
    required this.customerId,
    required this.unitId,
    required this.contractDate,
    required this.totalPrice,
    required this.downPayment,
    required this.installmentsCount,
    required this.frequency,
    required this.firstDueDate,
    this.notes,
    this.customerName,
    this.unitTitle,
    this.projectName,
    this.paid = 0,
    this.lateAmount = 0,
    this.nextDueDate,
    required this.status,
    this.createdBy,
    this.creatorName,
    this.rejectReason,
  });

  num get remaining => totalPrice - paid;
  double get progress => totalPrice == 0 ? 0 : (paid / totalPrice).clamp(0, 1).toDouble();

  factory Contract.fromMap(Map<String, dynamic> m) => Contract(
        id: m['id'] as String,
        customerId: m['customer_id'] as String,
        unitId: m['unit_id'] as String,
        contractDate: _date(m['contract_date'])!,
        totalPrice: _num(m['total_price']),
        downPayment: _num(m['down_payment']),
        installmentsCount: _num(m['installments_count']).toInt(),
        frequency: PayFrequency.fromDb(m['frequency']),
        firstDueDate: _date(m['first_due_date'])!,
        notes: m['notes'] as String?,
        customerName: m['customer_name'] as String?,
        unitTitle: m['unit_title'] as String?,
        projectName: m['project_name'] as String?,
        paid: _num(m['paid']),
        lateAmount: _num(m['late_amount']),
        nextDueDate: _date(m['next_due_date']),
        status: ReviewStatus.fromDb(m['status']),
        createdBy: m['created_by'] as String?,
        creatorName: (m['creator'] as Map?)?['full_name'] as String?,
        rejectReason: m['reject_reason'] as String?,
      );

  @override
  List<Object?> get props => [
        id, customerId, unitId, contractDate, totalPrice, downPayment, installmentsCount,
        frequency, firstDueDate, notes, paid, lateAmount, status, rejectReason,
      ];
}

// ---------------------------------------------------------------- الأقساط
enum PayState {
  paid,
  partial,
  late,
  upcoming;

  static PayState fromDb(Object? v) =>
      PayState.values.firstWhere((s) => s.name == v, orElse: () => PayState.upcoming);

  String get label => switch (this) {
        PayState.paid => 'مدفوع',
        PayState.partial => 'مدفوع جزء',
        PayState.late => 'متأخر',
        PayState.upcoming => 'قادم',
      };

  Color get color => switch (this) {
        PayState.paid => const Color(0xFF16A34A),
        PayState.partial => const Color(0xFF2563EB),
        PayState.late => const Color(0xFFDC2626),
        PayState.upcoming => const Color(0xFF64748B),
      };
}

class Installment extends Equatable {
  final String id;
  final String contractId;
  final int seq; // 0 = المقدم
  final DateTime dueDate;
  final num amount;
  final num paid;
  final num pendingAmount;
  final PayState payState;

  const Installment({
    required this.id,
    required this.contractId,
    required this.seq,
    required this.dueDate,
    required this.amount,
    required this.paid,
    required this.pendingAmount,
    required this.payState,
  });

  String get label => seq == 0 ? 'المقدم' : 'القسط $seq';

  /// اللي لسه ينفع يتحصّل (من غير اللي مستني مراجعة)
  num get collectable => amount - paid - pendingAmount;

  factory Installment.fromMap(Map<String, dynamic> m) => Installment(
        id: m['id'] as String,
        contractId: m['contract_id'] as String,
        seq: _num(m['seq']).toInt(),
        dueDate: _date(m['due_date'])!,
        amount: _num(m['amount']),
        paid: _num(m['paid']),
        pendingAmount: _num(m['pending_amount']),
        payState: PayState.fromDb(m['pay_state']),
      );

  @override
  List<Object?> get props => [id, seq, dueDate, amount, paid, pendingAmount, payState];
}

// ---------------------------------------------------------------- التحصيلات
enum PayMethod {
  cash,
  bankTransfer,
  cheque;

  String get db => switch (this) {
        PayMethod.cash => 'cash',
        PayMethod.bankTransfer => 'bank_transfer',
        PayMethod.cheque => 'cheque',
      };

  static PayMethod fromDb(Object? v) =>
      PayMethod.values.firstWhere((m) => m.db == v, orElse: () => PayMethod.cash);

  String get label => switch (this) {
        PayMethod.cash => 'نقدي',
        PayMethod.bankTransfer => 'تحويل بنكي',
        PayMethod.cheque => 'شيك',
      };
}

class Payment extends Equatable with Reviewable {
  final String id;
  final int receiptNo;
  final String installmentId;
  final num amount;
  final DateTime paidOn;
  final PayMethod method;
  final String? notes;
  final int? installmentSeq;
  final String? contractId;
  final String? customerName;
  @override
  final ReviewStatus status;
  @override
  final String? createdBy;
  @override
  final String? creatorName;
  @override
  final String? rejectReason;

  const Payment({
    required this.id,
    required this.receiptNo,
    required this.installmentId,
    required this.amount,
    required this.paidOn,
    required this.method,
    this.notes,
    this.installmentSeq,
    this.contractId,
    this.customerName,
    required this.status,
    this.createdBy,
    this.creatorName,
    this.rejectReason,
  });

  String get installmentLabel =>
      installmentSeq == null ? '' : (installmentSeq == 0 ? 'المقدم' : 'القسط $installmentSeq');

  factory Payment.fromMap(Map<String, dynamic> m) {
    final inst = m['installment'] as Map?;
    final contract = inst?['contract'] as Map?;
    return Payment(
      id: m['id'] as String,
      receiptNo: _num(m['receipt_no']).toInt(),
      installmentId: m['installment_id'] as String,
      amount: _num(m['amount']),
      paidOn: _date(m['paid_on'])!,
      method: PayMethod.fromDb(m['method']),
      notes: m['notes'] as String?,
      installmentSeq: inst == null ? null : _num(inst['seq']).toInt(),
      contractId: (inst?['contract_id'] ?? contract?['id']) as String?,
      customerName: (contract?['customer'] as Map?)?['full_name'] as String?,
      status: ReviewStatus.fromDb(m['status']),
      createdBy: m['created_by'] as String?,
      creatorName: (m['creator'] as Map?)?['full_name'] as String?,
      rejectReason: m['reject_reason'] as String?,
    );
  }

  @override
  List<Object?> get props => [id, receiptNo, amount, paidOn, method, status, rejectReason];
}

/// وحدة متاحة للبيع (للاختيار في فورم العقد)
class AvailableUnit {
  final String id;
  final String title;
  final String projectName;
  final num price;
  const AvailableUnit({required this.id, required this.title, required this.projectName, required this.price});

  factory AvailableUnit.fromMap(Map<String, dynamic> m) {
    final b = m['building'] as String?;
    return AvailableUnit(
      id: m['id'] as String,
      title: '${m['unit_type']} ${m['unit_number']}${(b ?? '').isEmpty ? '' : ' • عمارة $b'}',
      projectName: ((m['project'] as Map?)?['name'] as String?) ?? '',
      price: _num(m['price']),
    );
  }
}
