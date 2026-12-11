import 'package:supabase_flutter/supabase_flutter.dart';

/// لما قاعدة البيانات ترفض تعديل بسبب الصلاحيات
class NotAllowedException implements Exception {
  final String message;
  const NotAllowedException(this.message);
  @override
  String toString() => message;
}

/// رسالة مفهومة لأي خطأ جاي من Supabase
String friendlyError(Object error) {
  if (error is AuthException) {
    if (error.message.toLowerCase().contains('invalid login')) {
      return 'البريد أو كلمة المرور غلط';
    }
    return error.message;
  }
  if (error is PostgrestException) {
    if (error.code == '23505') return 'البيانات دي متسجلة قبل كده';
    if (error.code == '23503') return 'مينفعش، فيه بيانات تانية مرتبطة بيها';
    if (error.code == '23514') return 'فيه قيمة غير مسموح بيها';
    return error.message;
  }
  if (error is NotAllowedException) return error.message;
  return 'حصل خطأ، اتأكد من النت وجرّب تاني';
}
