import 'package:equatable/equatable.dart';
import 'package:flutter/material.dart';

import '../../../core/review_status.dart';

num _num(Object? v) => v is num ? v : num.tryParse('$v') ?? 0;

enum PartyKind {
  contractor,
  supplier;

  static PartyKind fromDb(Object? v) =>
      PartyKind.values.firstWhere((k) => k.name == v, orElse: () => PartyKind.contractor);

  String get label => this == contractor ? 'مقاول' : 'مورد';
  String get plural => this == contractor ? 'مقاولين' : 'موردين';

  /// اسم المطالبة: المقاول بيقدّم مستخلص، والمورد فاتورة
  String get claimLabel => this == contractor ? 'مستخلص' : 'فاتورة';
  String get claimsLabel => this == contractor ? 'المستخلصات' : 'الفواتير';
  IconData get icon => this == contractor ? Icons.engineering_outlined : Icons.local_shipping_outlined;
}

const contractorSpecialties = ['خرسانة', 'مباني', 'كهرباء', 'سباكة', 'محارة', 'نجارة', 'دهانات', 'تشطيبات'];
const supplierSpecialties = ['حديد', 'أسمنت', 'رمل وزلط', 'طوب', 'سيراميك', 'أدوات صحية', 'ألوميتال'];

class Party extends Equatable with Reviewable {
  final String id;
  final PartyKind kind;
  final String name;
  final String? phone;
  final String? specialty;
  final String? notes;
  final num claimsTotal;
  final num claimsPending;
  final num paidTotal;
  final num paidPending;
  final num balance;
  @override
  final ReviewStatus status;
  @override
  final String? createdBy;
  @override
  final String? creatorName;
  @override
  final String? rejectReason;

  const Party({
    required this.id,
    required this.kind,
    required this.name,
    this.phone,
    this.specialty,
    this.notes,
    this.claimsTotal = 0,
    this.claimsPending = 0,
    this.paidTotal = 0,
    this.paidPending = 0,
    this.balance = 0,
    required this.status,
    this.createdBy,
    this.creatorName,
    this.rejectReason,
  });

  factory Party.fromMap(Map<String, dynamic> m) => Party(
        id: m['id'] as String,
        kind: PartyKind.fromDb(m['kind']),
        name: m['name'] as String,
        phone: m['phone'] as String?,
        specialty: m['specialty'] as String?,
        notes: m['notes'] as String?,
        claimsTotal: _num(m['claims_total']),
        claimsPending: _num(m['claims_pending']),
        paidTotal: _num(m['paid_total']),
        paidPending: _num(m['paid_pending']),
        balance: _num(m['balance']),
        status: ReviewStatus.fromDb(m['status']),
        createdBy: m['created_by'] as String?,
        creatorName: (m['creator'] as Map?)?['full_name'] as String?,
        rejectReason: m['reject_reason'] as String?,
      );

  @override
  List<Object?> get props =>
      [id, kind, name, phone, specialty, notes, claimsTotal, claimsPending, paidTotal, paidPending, balance, status, rejectReason];
}

class Claim extends Equatable with Reviewable {
  final String id;
  final String partyId;
  final String? projectId;
  final String? projectName;
  final String? partyName;
  final PartyKind? partyKind;
  final String? claimNo;
  final DateTime date;
  final String? description;
  final num grossAmount;
  final num deductions;
  final num netAmount;
  @override
  final ReviewStatus status;
  @override
  final String? createdBy;
  @override
  final String? creatorName;
  @override
  final String? rejectReason;

  const Claim({
    required this.id,
    required this.partyId,
    this.projectId,
    this.projectName,
    this.partyName,
    this.partyKind,
    this.claimNo,
    required this.date,
    this.description,
    required this.grossAmount,
    this.deductions = 0,
    required this.netAmount,
    required this.status,
    this.createdBy,
    this.creatorName,
    this.rejectReason,
  });

  factory Claim.fromMap(Map<String, dynamic> m) {
    final party = m['party'] as Map?;
    return Claim(
      id: m['id'] as String,
      partyId: m['party_id'] as String,
      projectId: m['project_id'] as String?,
      projectName: (m['project'] as Map?)?['name'] as String?,
      partyName: party?['name'] as String?,
      partyKind: party == null ? null : PartyKind.fromDb(party['kind']),
      claimNo: m['claim_no'] as String?,
      date: DateTime.parse('${m['claim_date']}'),
      description: m['description'] as String?,
      grossAmount: _num(m['gross_amount']),
      deductions: _num(m['deductions']),
      netAmount: _num(m['net_amount'] ?? (_num(m['gross_amount']) - _num(m['deductions']))),
      status: ReviewStatus.fromDb(m['status']),
      createdBy: m['created_by'] as String?,
      creatorName: (m['creator'] as Map?)?['full_name'] as String?,
      rejectReason: m['reject_reason'] as String?,
    );
  }

  @override
  List<Object?> get props =>
      [id, partyId, projectId, claimNo, date, description, grossAmount, deductions, netAmount, status, rejectReason];
}

/// دفعة لمقاول/مورد = حركة مصروف في الخزنة
class PartyPayment extends Equatable with Reviewable {
  final String id;
  final num amount;
  final DateTime date;
  final String? accountName;
  final String? projectName;
  final String? description;
  @override
  final ReviewStatus status;
  @override
  final String? createdBy;
  @override
  final String? creatorName;
  @override
  final String? rejectReason;

  const PartyPayment({
    required this.id,
    required this.amount,
    required this.date,
    this.accountName,
    this.projectName,
    this.description,
    required this.status,
    this.createdBy,
    this.creatorName,
    this.rejectReason,
  });

  factory PartyPayment.fromMap(Map<String, dynamic> m) => PartyPayment(
        id: m['id'] as String,
        amount: _num(m['amount']),
        date: DateTime.parse('${m['txn_date']}'),
        accountName: (m['account'] as Map?)?['name'] as String?,
        projectName: (m['project'] as Map?)?['name'] as String?,
        description: m['description'] as String?,
        status: ReviewStatus.fromDb(m['status']),
        createdBy: m['created_by'] as String?,
        creatorName: (m['creator'] as Map?)?['full_name'] as String?,
        rejectReason: m['reject_reason'] as String?,
      );

  @override
  List<Object?> get props => [id, amount, date, accountName, description, status, rejectReason];
}
