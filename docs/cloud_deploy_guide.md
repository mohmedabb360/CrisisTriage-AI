# دليل رفع السيرفر على السحابة مجاناً (Hugging Face Spaces)

بعد رفع السيرفر على Hugging Face Spaces، ستتمكن من فتح تطبيق **CrisisTriage-AI** من جوالك من أي مكان عبر الإنترنت (Wi-Fi أو بيانات الهاتف) **بدون تشغيل اللابتوب وبدون كابل USB وبدون أي أوامر `adb`**.

---

## الخطوات السريعة (3 دقائق فقط)

1. أنشئ حساباً مجانياً (أو سجّل دخولك) على [huggingface.co](https://huggingface.co).
2. اضغط **New Space** (من القائمة العلوية `+ New` ← `Space`):
   - **Space name:** مثلاً `crisistriage-ai-api`
   - **License:** `mit`
   - **Select the Space SDK:** اختر **`Docker`** ← **`Blank`**
   - **Space hardware:** `CPU basic (2 vCPU, 16 GB RAM)` (**مجاني تماماً**)
   - اضغط **Create Space**.
3. ارفع الملفات التالية من مجلد المشروع إلى الـ Space (من تبويب **Files** ← **Add file** ← **Upload files**، أو عبر `git push`):
   - `Dockerfile` (الموجود في المجلد الرئيسي للمشروع)
   - `backend/main.py`
   - `backend/database.py`
   - `backend/requirements.txt`
   - `ai-model/best.pt` *(ضعه داخل مجلد `ai-model/` داخل الـ Space)*
4. انتظر 3–5 دقائق حتى يتحوّل حالة الـ Space في الأعلى إلى **`Running`** (خضراء).
5. من القائمة الجانبية في صفحة الـ Space، اضغط النقاط الثلاث `⋮` ← **`Embed this Space`** وانسخ الرابط المباشر (سيكون بهذا الشكل):
   ```
   https://<اسم-حسابك>-crisistriage-ai-api.hf.space
   ```
   *(ملاحظة أمنية اختيارية: من **Settings** ← **Variables and secrets** يمكنك إضافة Secret باسم `CRISIS_JWT_SECRET` بأي كلمة سرية قوية).*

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
