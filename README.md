# HOTZONE — مشروع اللعبة الكامل + بناء APK تلقائيًا

لعبة HOTZONE (Godot 4.8، أندرويد). يحتوي هذا المستودع على:

- مشروع اللعبة الكامل (يُضاف تلقائيًا في أول تشغيل للبناء): الخريطتان الجديدتان **District v4** و **Depot v5** مع الخريطتين الأخريين.
- `ci/export_presets.cfg` — إعداد التصدير لأندرويد.
- `.github/workflows/build-apk.yml` — بناء ملف APK على GitHub تلقائيًا.

## كيف أبني APK؟

1. افتح تبويب **Actions** في المستودع.
2. اختر **Build Android APK** ثم اضغط **Run workflow** ثم **Run workflow** (لا تحتاج أي خيارات بعد أول تشغيل ناجح).
3. انتظر نحو 10–15 دقيقة.
4. نزّل ملف **HOTZONE.apk** من أحد مكانين:
   - قسم **Releases** ← الإصدار **apk-latest** ← الملف `HOTZONE.apk`.
   - أو من صفحة التشغيل نفسها: قسم **Artifacts** ← `HOTZONE-android-apk`.

ملاحظة: أول تشغيل يستورد ملفات اللعبة الكبيرة إلى المستودع (مرة واحدة فقط). إن فشل استيرادها (صلاحية كتابة المستودع) فسيظل الـ APK يُبنى ويُنشر عاديًا.

## معلومات تقنية

- المحرك: Godot 4.8-stable، الإصدار التجريبي (debug APK) موقّع بمفتاح debug.
- حزم Android SDK المطلوبة (يثبتها سير العمل تلقائيًا): `platform-tools`، `platforms;android-36`، `build-tools;36.1.0`.
- المعمارية: `arm64-v8a`.
- للتصدير اليدوي على جهازك: انسخ `ci/export_presets.cfg` إلى جذر المشروع باسم `export_presets.cfg` ثم: `godot --headless --path . --export-debug "Android" build/HOTZONE.apk`.
