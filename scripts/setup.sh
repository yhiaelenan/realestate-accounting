#!/usr/bin/env bash
# تجهيز وتشغيل التطبيق أول مرة على الماك/اللينكس:
#   ./scripts/setup.sh          → يشغّله على Chrome
#   ./scripts/setup.sh android  → يشغّله على موبايل أندرويد متوصّل
set -euo pipefail
cd "$(dirname "$0")/.."

# 1) فولدرات المنصات (مش بيلمس lib ولا pubspec)
if [ ! -d android ] || [ ! -d web ]; then
  flutter create . --platforms=android,web --org com.realestate --project-name real_estate_accounting
  rm -f test/widget_test.dart
fi

# 2) صلاحية النت لنسخة الـ release على أندرويد
MANIFEST=android/app/src/main/AndroidManifest.xml
if ! grep -q 'android.permission.INTERNET' "$MANIFEST"; then
  perl -0pi -e 's#<application#<uses-permission android:name="android.permission.INTERNET"/>\n    <application#' "$MANIFEST"
  echo "✓ اتضافت صلاحية INTERNET"
fi

# 3) مفاتيح Supabase
if [ ! -f env.json ]; then
  cp env.example.json env.json
  echo "⚠️  افتح env.json وحط فيه SUPABASE_URL و SUPABASE_ANON_KEY، وبعدين شغّل السكريبت تاني."
  exit 1
fi
if grep -q 'YOUR-PROJECT-ID' env.json; then
  echo "⚠️  env.json لسه فيه القيم المثال. حط بيانات مشروعك من Supabase > Project Settings > API."
  exit 1
fi

# 4) الحزم والفحص
flutter pub get
flutter analyze || echo "⚠️  فيه ملاحظات فوق. لو فيه error ابعته لـ Claude."

# 5) التشغيل
if [ "${1:-}" = "android" ]; then
  flutter run --dart-define-from-file=env.json
else
  flutter run -d chrome --dart-define-from-file=env.json
fi
