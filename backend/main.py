from fastapi import FastAPI, File, UploadFile, Form
from ultralytics import YOLO
from PIL import Image, ImageOps
import io

app = FastAPI(title="CrisisTriage-AI API", version="1.0")

# 1. تحميل نموذج YOLOv8 المدرّب من مجلد ai-model
model = YOLO("../ai-model/best.pt")

@app.get("/")
def home():
    return {"status": "online", "message": "CrisisTriage-AI Backend is running!"}

@app.post("/analyze")
async def analyze_building(
    image: UploadFile = File(...),
    door_jammed: bool = Form(False),      # هل الأبواب/النوافذ محشورة؟
    rebar_visible: bool = Form(False),    # هل حديد التسليح ظاهر أو مثني؟
    x_cracks: bool = Form(False),         # هل توجد شروخ متقاطعة (X)؟
    building_tilted: bool = Form(False)   # هل يوجد ميلان واضح بالمبنى؟
):
    # 2. قراءة الصورة المرفوعة وتصحيح اتجاه EXIF وتحويلها لصيغة يفهمها النموذج
    image_bytes = await image.read()
    img = ImageOps.exif_transpose(Image.open(io.BytesIO(image_bytes))).convert("RGB")
    img_width, img_height = img.size

    # 3. تشغيل نموذج الذكاء الاصطناعي على الصورة
    results = model.predict(img, conf=0.25)
    
    detections = []
    has_major_damage = False
    has_moderate_damage = False

    # 4. استخراج الأضرار المكتشفة من الصورة
    for r in results:
        for box in r.boxes:
            cls_id = int(box.cls[0])
            class_name = model.names[cls_id]
            confidence = round(float(box.conf[0]), 2)
            xyxyn = [round(float(v), 4) for v in box.xyxyn[0].tolist()]

            detections.append({
                "damage_type": class_name,
                "confidence": confidence,
                "bbox": xyxyn
            })

            # فحص شدة الضرر المكتشف بالصورة
            name_lower = class_name.lower()
            if "major" in name_lower or "severe" in name_lower:
                has_major_damage = True
            elif "moderate" in name_lower or "crack" in name_lower:
                has_moderate_damage = True

    # 5. محرك القرار الهجين (دمج الذكاء الاصطناعي + إجابات الاستبيان)
    if has_major_damage or rebar_visible or building_tilted or (has_moderate_damage and (door_jammed or x_cracks)):
        triage_code = "RED"
        recommendation = "KIRMIZI KOD: Acil tahliye edilmeli, binaya kesinlikle girilmemeli!"
    elif has_moderate_damage or door_jammed or x_cracks:
        triage_code = "YELLOW"
        recommendation = "SARI KOD: Orta düzey hasar şüphesi. Yetkili mühendis onayı beklenmeli."
    else:
        triage_code = "GREEN"
        recommendation = "YEŞİL KOD: Kritik yapısal hasar tespit edilmedi. Ön değerlendirme güvenli."

    # 6. إرجاع النتيجة بصيغة JSON لتطبيق الأندرويد
    return {
        "triage_code": triage_code,
        "recommendation": recommendation,
        "image_width": img_width,
        "image_height": img_height,
        "ai_detections": detections,
        "survey_summary": {
            "door_jammed": door_jammed,
            "rebar_visible": rebar_visible,
            "x_cracks": x_cracks,
            "building_tilted": building_tilted
        }
    }