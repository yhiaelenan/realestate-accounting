import 'package:equatable/equatable.dart';

import '../../../core/review_status.dart';

class Project extends Equatable with Reviewable {
  final String id;
  final String name;
  final String? location;
  final String? notes;
  @override
  final ReviewStatus status;
  @override
  final String? createdBy;
  @override
  final String? creatorName;
  @override
  final String? rejectReason;

  const Project({
    required this.id,
    required this.name,
    this.location,
    this.notes,
    required this.status,
    this.createdBy,
    this.creatorName,
    this.rejectReason,
  });

  factory Project.fromMap(Map<String, dynamic> map) => Project(
        id: map['id'] as String,
        name: map['name'] as String,
        location: map['location'] as String?,
        notes: map['notes'] as String?,
        status: ReviewStatus.fromDb(map['status']),
        createdBy: map['created_by'] as String?,
        creatorName: (map['creator'] as Map?)?['full_name'] as String?,
        rejectReason: map['reject_reason'] as String?,
      );

  @override
  List<Object?> get props =>
      [id, name, location, notes, status, createdBy, rejectReason];
}
