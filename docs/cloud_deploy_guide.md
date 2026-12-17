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
