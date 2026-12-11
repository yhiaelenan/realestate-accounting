import 'package:equatable/equatable.dart';

class UserProfile extends Equatable {
  final String id;
  final String fullName;
  final String role; // entry | reviewer

  const UserProfile({
    required this.id,
    required this.fullName,
    required this.role,
  });

  bool get isReviewer => role == 'reviewer';
  String get roleLabel => isReviewer ? 'مراجع' : 'مدخل بيانات';

  factory UserProfile.fromMap(Map<String, dynamic> map) => UserProfile(
        id: map['id'] as String,
        fullName: (map['full_name'] as String?) ?? '',
        role: (map['role'] as String?) ?? 'entry',
      );

  @override
  List<Object?> get props => [id, fullName, role];
}
