/// بيانات الاتصال بـ Supabase بتتقري وقت التشغيل من env.json
/// (flutter run --dart-define-from-file=env.json)
/// علشان المفاتيح متتكتبش جوه الكود ومتترفعش على GitHub.
class AppConfig {
  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

  /// وضع تجريبي ببيانات أمثلة من غير Supabase: --dart-define=DEMO=true
  static const demo = bool.fromEnvironment('DEMO');
  static const demoRole = String.fromEnvironment('DEMO_ROLE', defaultValue: 'reviewer');

  static bool get isConfigured =>
      supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty;
}
