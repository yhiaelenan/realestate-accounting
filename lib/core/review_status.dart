import 'package:flutter/material.dart';

/// حالة المراجعة لأي سجل بيحتاج موافقة
enum ReviewStatus {
  pending,
  approved,
  rejected;

  static ReviewStatus fromDb(Object? value) => ReviewStatus.values.firstWhere(
        (s) => s.name == value,
        orElse: () => ReviewStatus.pending,
      );

  String get label => switch (this) {
        ReviewStatus.pending => 'قيد المراجعة',
        ReviewStatus.approved => 'معتمد',
        ReviewStatus.rejected => 'مرفوض',
      };

  Color get color => switch (this) {
        ReviewStatus.pending => const Color(0xFFD97706),
        ReviewStatus.approved => const Color(0xFF16A34A),
        ReviewStatus.rejected => const Color(0xFFDC2626),
      };
}

/// بيانات المراجعة المشتركة بين كل الجداول
mixin Reviewable {
  ReviewStatus get status;
  String? get createdBy;
  String? get creatorName;
  String? get rejectReason;
}

class StatusChip extends StatelessWidget {
  final ReviewStatus status;
  const StatusChip(this.status, {super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: status.color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        status.label,
        style: TextStyle(
          color: status.color,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

/// سطر سبب الرفض تحت أي كارت مرفوض
class RejectReasonLine extends StatelessWidget {
  final String? reason;
  const RejectReasonLine(this.reason, {super.key});

  @override
  Widget build(BuildContext context) {
    if (reason == null || reason!.trim().isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Text(
        'سبب الرفض: $reason',
        style: TextStyle(color: ReviewStatus.rejected.color, fontSize: 13),
      ),
    );
  }
}
