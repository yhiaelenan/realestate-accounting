/// بيانات الاتصال بـ Supabase بتتقري وقت التشغيل من env.json
/// (flutter run --dart-define-from-file=env.json)
/// علشان المفاتيح متتكتبش جوه الكود ومتترفعش على GitHub.
class AppConfig {
  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

  /// وضع تجريبي ببيانات أمثلة من غير Supabase: --dart-define=DEMO=true
  static const demo = bool.fromEnvironment('DEMO');

  /// اسم الشركة اللي بيظهر على الإيصالات: "COMPANY_NAME" في env.json
  static const companyName = String.fromEnvironment('COMPANY_NAME', defaultValue: 'شركة أجياد العقارية');

  /// سطر تحت الاسم (عنوان أو تليفون) اختياري: "COMPANY_INFO" في env.json
  static const companyInfo = String.fromEnvironment('COMPANY_INFO', defaultValue: '01015299593 • 01003070266');

  static bool get isConfigured =>
      supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty;
}
