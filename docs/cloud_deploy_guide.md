# دليل رفع السيرفر مجاناً على Hugging Face Spaces (خيار Gradio SDK)

بعد رفع السيرفر على **Hugging Face Spaces**، سيعمل تطبيق **CrisisTriage-AI** على جوالك من أي مكان عبر الإنترنت (Wi-Fi أو بيانات الهاتف) **بدون تشغيل اللابتوب وبدون كابل USB وبدون أي أوامر `adb`**.

---

## الخطوات السريعة (3 دقائق فقط)

1. سجّل دخولك على [huggingface.co](https://huggingface.co) واضغط **New Space** (`+ New` ← `Space`):
   - **Space name:** مثلاً `crisistriage-ai-api`
   - **License:** `mit`
   - **Select the Space SDK:** اختر **`Gradio`** ← **`Blank`** *(مجاني تماماً)*
   - **Space hardware:** اترك الخيار المجاني المتاح (`CPU Basic` أو `ZeroGPU Free`)
   - اضغط **Create Space**.

2. في صفحة الـ Space، افتح تبويب **`Files`** ← **`+ Contribute`** / **`Add file`** ← **`Upload files`**.

3. ارفع هذه **الملفات الستة** مباشرة في جذر الـ Space (بدون إنشاء أي مجلدات):
   - `hf-space/app.py`
   - `hf-space/requirements.txt`
   - `hf-space/packages.txt`
   - `backend/main.py`
   - `backend/database.py`
   - `ai-model/best.pt`

4. اضغط **`Commit changes to main`** في الأسفل، وانتظر 3–5 دقائق حتى تتحوّل حالة الـ Space إلى **`Running`** (خضراء).

5. انسخ الرابط المباشر للـ Space:
   - اضغط أيقونة النقاط الثلاث `⋮` أعلى يمين صفحة الـ Space ← **`Embed this Space`** ← انسخ **Direct URL** (سيكون بهذا الشكل):
     ```
     https://<اسم-حسابك>-crisistriage-ai-api.hf.space
     ```
   - *(ملاحظة أمنية اختيارية: من **Settings** ← **Variables and secrets** يمكنك إضافة Secret باسم `CRISIS_JWT_SECRET` بأي كلمة سرية قوية).*

---

## ربط التطبيق على جوالك بالسيرفر السحابي (بدون إعادة بناء التطبيق!)

1. افتح تطبيق **CrisisTriage-AI** على جوالك.
2. من أسفل شاشة **تسجيل الدخول (`Giriş Yap`)** اضغط **`Sunucu Ayarı`** — أو بعد الدخول من تبويب **`Geçmiş & Profil`** اضغط أيقونة السيرفر أعلى الشاشة.
3. الصق رابط الـ Space (مثل `https://yourname-crisistriage-ai-api.hf.space`).
4. اضغط **`Bağlantıyı Test Et`** للتأكد من ظهور الرسالة الخضراء (`Sunucu çevrimiçi ve hazır!`)، ثم اضغط **`Kaydet`**.

من هذه اللحظة: التسجيل، الدخول، تحليل الصور بـ YOLOv8، ومزامنة التقارير كلها تعمل عبر الإنترنت مباشرة من أي مكان!

---

## للتشغيل المحلي السريع وقت التطوير (بدون سحابة)
إذا أردت التجربة محلياً على اللابتوب، فقط انقر نقراً مزدوجاً على الملف **[start_dev.bat](../start_dev.bat)** في المجلد الرئيسي للمشروع — سيفعّل جسر USB (`adb reverse`) ويشغّل FastAPI تلقائياً بضغطة واحدة!

---

## تحديث السحابة إلى الإصدار **v3.0.0** (الأدوار الثلاثة + صور متعددة + سير العمل)

لترقية الـ Space الحي (`https://alsulibi-crisistriage-ai-api.hf.space`) من `v2.0` إلى `v3.0`، افتح تبويب **`Files`** داخل `Alsulibi/crisistriage-ai-api` وأعد رفع هذه **الملفات الثلاثة فقط** (واستبدال النسخ القديمة):
1. **`hf-space/app.py`**
2. **`backend/main.py`**
3. **`backend/database.py`**

*(ملفات `requirements.txt` و`packages.txt` و`best.pt` لا تحتاج أي إعادة رفع).*

بعد انتهاء إعادة البناء وظهور حالة **`Running`**، ستعمل نقاط النهاية الجديدة تلقائياً وسيتم إنشاء **الحسابات التجريبية الثلاثة** بشكل تلقائي في SQLite:
| الدور | البريد الإلكتروني | كلمة المرور | ملاحظة |
| :--- | :--- | :--- | :--- |
| `Vatandaş` | `vatandas@crisistriage.tr` | `Demo1234!` | مواطن |
| `İnşaat Mühendisi` | `muhendis@crisistriage.tr` | `Demo1234!` | `İMO-48219` |
| `AFAD / Saha Ekibi` | `afad@crisistriage.tr` | `Demo1234!` | فريق الفحص الميداني |

---

## ترقية السحابة إلى **v3.1.0** (تخزين دائم Supabase + إشعارات Firebase FCM)

لضمان **عدم مسح أي بيانات أو صور** عند إعادة تشغيل Hugging Face Space، أضف هذه المتغيرات داخل **Settings → Variables and secrets → New secret** في Space (`Alsulibi/crisistriage-ai-api`):

1. **قاعدة بيانات PostgreSQL دائمة (Supabase مجاني):**
   - `DATABASE_URL`: رابط اتصال Postgres (Session/Transaction Pooler من Supabase → Connect).
   - *(عند غياب هذا المتغير يعود السيرفر تلقائياً إلى `SQLite` للتطوير المحلي).*
2. **تخزين صور دائم (Supabase Storage):**
   - أنشئ Bucket عام باسم `report-photos` في Supabase Storage.
   - `SUPABASE_URL`: رابط مشروعك (`https://xxxx.supabase.co`).
   - `SUPABASE_SERVICE_KEY`: مفتاح `service_role` السري.
3. **أمان JWT:**
   - `CRISIS_JWT_SECRET`: أي نص سري طويل وعشوائي.
4. **إشعارات Firebase Push (اختياري — للتطبيق المغلق بالكامل):**
   - `FIREBASE_SERVICE_ACCOUNT_JSON`: محتوى ملف JSON الخاص بـ Firebase Service Account.
   - وفي تطبيق Flutter ضع ملف `google-services.json` داخل `mobile-app/android/app/` وأعد بناء APK (Gradle يفعّل `google-services` تلقائياً عند وجوده!).

ثم أعد رفع الملفات الأربعة المحدّثة في تبويب **`Files`**:
- `hf-space/app.py`
- `hf-space/requirements.txt`
- `backend/main.py`
- `backend/database.py`

للتحقق بعد التشغيل: افتح `https://alsulibi-crisistriage-ai-api.hf.space/health` وتأكد من ظهور `"version": "3.1"` و`"db_engine": "postgresql"` و`"storage_mode": "supabase"`.
