import 'package:equatable/equatable.dart';
import 'package:flutter/material.dart';

import '../../../core/review_status.dart';

enum SaleState {
  available,
  reserved,
  sold;

  static SaleState fromDb(Object? value) => SaleState.values.firstWhere(
        (s) => s.name == value,
        orElse: () => SaleState.available,
      );

  String get label => switch (this) {
        SaleState.available => 'متاحة',
        SaleState.reserved => 'محجوزة',
        SaleState.sold => 'مباعة',
      };

  Color get color => switch (this) {
        SaleState.available => const Color(0xFF0F766E),
        SaleState.reserved => const Color(0xFF7C3AED),
        SaleState.sold => const Color(0xFF475569),
      };
}

class Unit extends Equatable with Reviewable {
  final String id;
  final String projectId;
  final String? projectName;
  final String? building;
  final String? floor;
  final String unitNumber;
  final String unitType;
  final num area;
  final num price;
  final SaleState saleState;
  final String? notes;
  @override
  final ReviewStatus status;
  @override
  final String? createdBy;
  @override
  final String? creatorName;
  @override
  final String? rejectReason;

  const Unit({
    required this.id,
    required this.projectId,
    this.projectName,
    this.building,
    this.floor,
    required this.unitNumber,
    required this.unitType,
    required this.area,
    required this.price,
    required this.saleState,
    this.notes,
    required this.status,
    this.createdBy,
    this.creatorName,
    this.rejectReason,
  });

  /// "وحدة 12 • عمارة 3 • دور 4"
  String get title {
    final parts = <String>['$unitType $unitNumber'];
    if ((building ?? '').isNotEmpty) parts.add('عمارة $building');
    if ((floor ?? '').isNotEmpty) parts.add('دور $floor');
    return parts.join(' • ');
  }

  factory Unit.fromMap(Map<String, dynamic> map) => Unit(
        id: map['id'] as String,
        projectId: map['project_id'] as String,
        projectName: (map['project'] as Map?)?['name'] as String?,
        building: map['building'] as String?,
        floor: map['floor'] as String?,
        unitNumber: map['unit_number'] as String,
        unitType: (map['unit_type'] as String?) ?? 'شقة',
        area: _num(map['area']),
        price: _num(map['price']),
        saleState: SaleState.fromDb(map['sale_state']),
        notes: map['notes'] as String?,
        status: ReviewStatus.fromDb(map['status']),
        createdBy: map['created_by'] as String?,
        creatorName: (map['creator'] as Map?)?['full_name'] as String?,
        rejectReason: map['reject_reason'] as String?,
      );

  // numeric بييجي رقم، وأحيانًا نص؛ نتعامل مع الاتنين
  static num _num(Object? v) => v is num ? v : num.tryParse('$v') ?? 0;

  @override
  List<Object?> get props => [
        id, projectId, building, floor, unitNumber, unitType, area, price,
        saleState, notes, status, createdBy, rejectReason,
      ];
}
