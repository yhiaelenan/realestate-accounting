# تحميل التطبيق

**أندرويد:** https://github.com/yhiaelenan/realestate-accounting/raw/main/releases/agyad-accounting.apk

نزّل الملف، افتحه، ولو الموبايل سأل "السماح بالتثبيت من مصادر غير معروفة" وافق، وبعدين "تثبيت".

## نسخة جديدة (للمطوّر)
1. زوّد `version` في pubspec.yaml و`appVersion`/`appBuild` في lib/core/version.dart
2. `flutter build apk --release --target-platform android-arm,android-arm64 --dart-define-from-file=env.json` (لازم android/key.properties ومفتاح التوقيع)
3. انسخ الملف هنا باسم agyad-accounting.apk وحدّث latest.json بنفس الـ build
4. ارفع على GitHub — كل الموبايلات هيظهرلها رسالة "فيه نسخة جديدة"
