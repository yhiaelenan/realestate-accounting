import '../features/auth/data/user_profile.dart';
import 'review_status.dart';

/// نفس قواعد قاعدة البيانات، بس علشان نخفي الأزرار اللي مش مسموح بيها.
/// (قاعدة البيانات هي اللي بتمنع فعليًا، دي للواجهة بس)
bool canEdit(UserProfile user, Reviewable item) =>
    user.isReviewer ||
    (item.createdBy == user.id && item.status != ReviewStatus.approved);

bool canDelete(UserProfile user, Reviewable item) =>
    item.status != ReviewStatus.approved &&
    (user.isReviewer || item.createdBy == user.id);
