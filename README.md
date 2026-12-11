# حسابات العقارات

تطبيق موبايل (Flutter + Supabase) لحسابات شركة عقارات: مشاريع ووحدات، مبيعات وأقساط، مقاولين، وخزنة.
فيه **مدخلين بيانات** و**مراجع**: أي حاجة المدخل يسجلها بتفضل "قيد المراجعة" لحد ما المراجع يعتمدها أو يرفضها أو يعدّلها، وكل تعديل بيتسجل.

## المراحل
- [x] **المرحلة 1:** الدخول والصلاحيات، نظام الموافقة، سجل التعديلات، المشاريع والوحدات
- [ ] **المرحلة 2:** العملاء، عقود البيع، جدول الأقساط، التحصيل وإيصال PDF
- [ ] **المرحلة 3:** الخزنة والبنك، المصروفات والإيرادات
- [ ] **المرحلة 4:** المقاولين والموردين والمستخلصات
- [ ] **المرحلة 5:** التقارير، تصدير Excel، التحديث من جوه التطبيق

## الأمان
القواعد متطبقة **جوه قاعدة البيانات** (Row Level Security + Triggers)، مش في التطبيق بس:
- المدخل مينفعش يعتمد حاجة، ولا يعدّل أو يمسح حاجة معتمدة، ولا يلمس بيانات مدخل تاني.
- أي تعديل من المدخل بيرجّع السجل "قيد المراجعة".
- اللي المراجع يضيفه بيتعتمد على طول.
- كل إضافة وتعديل ومسح بيتسجل في `audit_log`، ومحدش يقدر يعدّله.
- المبالغ متخزنة `numeric` في قاعدة البيانات علشان الحسابات تبقى بالظبط.

---

## خطوات التشغيل (أول مرة)

### 1) قاعدة البيانات على Supabase
1. ادخل supabase.com واعمل **New project**. اختار Region **Frankfurt (eu-central-1)** لأنها الأقرب لمصر، واحفظ كلمة سر قاعدة البيانات عندك.
2. من **SQL Editor** افتح ملف `supabase/migrations/001_phase1_core.sql` والصق محتواه كله، ودوس **Run**.
3. من **Authentication > Sign In / Providers** اقفل **Allow new users to sign up**، علشان محدش يعمل حساب لنفسه.
4. من **Authentication > Users > Add user** اعمل التلات حسابات بإيميل وكلمة سر، وعلّم على **Auto Confirm User**.
5. من **SQL Editor** حط الأسماء، وخلّي واحد بس مراجع:
   ```sql
   update profiles set full_name = 'أحمد'  where id = (select id from auth.users where email = 'ahmed@example.com');
   update profiles set full_name = 'محمد'  where id = (select id from auth.users where email = 'mohamed@example.com');
   update profiles set full_name = 'المراجع', role = 'reviewer'
     where id = (select id from auth.users where email = 'reviewer@example.com');
   ```

### 2) التطبيق
```bash
git clone https://github.com/<USERNAME>/real-estate-accounting.git
cd real-estate-accounting

# بيعمل فولدرات android و web (مش بيلمس الكود الموجود)
flutter create . --platforms=android,web --org com.realestate --project-name real_estate_accounting

cp env.example.json env.json   # وحط فيه الـ URL والـ anon key
flutter pub get
flutter run --dart-define-from-file=env.json
```
الـ URL والـ anon key هتلاقيهم في Supabase في **Project Settings > API**. ملف `env.json` مستبعد من Git.

> **مهم قبل أول APK:** افتح `android/app/src/main/AndroidManifest.xml` وحط السطر ده فوق `<application`:
> ```xml
> <uses-permission android:name="android.permission.INTERNET"/>
> ```
> من غيره نسخة الـ release مش هتعرف تتصل بالنت.

### 3) عمل APK وتوزيعه
```bash
flutter build apk --release --dart-define-from-file=env.json
```
الملف هيبقى في `build/app/outputs/flutter-apk/app-release.apk`، ابعته على واتساب أو Drive.

> ⚠️ ابني الـ APK دايمًا من **نفس الجهاز**. أندرويد مبيقبلش تحديث متوقّع بمفتاح مختلف، وهنعمل مفتاح توقيع ثابت في مرحلة لاحقة.

### 4) نسخة الآيفون (ويب)
```bash
flutter build web --release --dart-define-from-file=env.json
```
هنرفعها على GitHub Pages في مرحلة لاحقة.

### 5) النسخ الاحتياطي ومنع توقف المشروع (مجانًا)
في الـ repo على GitHub ادخل **Settings > Secrets and variables > Actions > New repository secret** وضيف:

| الاسم | منين |
|---|---|
| `SUPABASE_URL` | Project Settings > API > Project URL |
| `SUPABASE_ANON_KEY` | Project Settings > API > anon public key |
| `SUPABASE_DB_URL` | زرار **Connect** فوق > **Session pooler** > انسخ الـ URI وحط فيه كلمة سر قاعدة البيانات |

ولو عايز ملف Excel يوصلك على الإيميل كل يوم، ضيف كمان:

| الاسم | منين |
|---|---|
| `GMAIL_USER` | إيميل Gmail اللي هيبعت الملف |
| `GMAIL_APP_PASSWORD` | حساب Google ده > Security > 2-Step Verification (لازم تكون شغالة) > **App passwords** > اعمل واحد |
| `REPORT_TO` | الإيميلات اللي هتستلم، مفصولة بفاصلة |

بعد كده:
- **Keep Supabase awake** بيشتغل كل يومين.
- **Daily database backup** بياخد نسخة كاملة كل يوم وبيحفظها 30 يوم، ودي اللي بنرجّع منها قاعدة البيانات لو حصل أي حاجة.
- **Daily Excel export** بيعمل كل يوم الساعة 11 بالليل ملف Excel فيه شيت لكل جدول، وبيبعته على الإيميل، وبيحفظه 90 يوم في تبويب **Actions**. الملف بيتفتح في Excel و Numbers.

جرّب الاتنين أول مرة بإيدك: من **Actions** اختار الـ workflow ودوس **Run workflow**.
