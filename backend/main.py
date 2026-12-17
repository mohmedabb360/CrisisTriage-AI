import io
import os
from pathlib import Path
from typing import Any

from fastapi import FastAPI, File, Form, Header, HTTPException, UploadFile
from fastapi.middleware.cors import CORSMiddleware
from PIL import Image, ImageOps
from pydantic import BaseModel
from ultralytics import YOLO

from database import (
    authenticate_user,
    create_access_token,
    create_user,
    decode_access_token,
    delete_report,
    get_user_by_id,
    init_db,
    list_reports,
    upsert_report,
)

app = FastAPI(title="CrisisTriage-AI API", version="2.0")

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)


def _resolve_model_path() -> str:
    env_path = os.environ.get("MODEL_PATH")
    if env_path and Path(env_path).exists():
        return env_path

    base_dir = Path(__file__).resolve().parent
    candidates = [
        base_dir / "best.pt",
        base_dir.parent / "ai-model" / "best.pt",
        base_dir / "ai-model" / "best.pt",
    ]
    for candidate in candidates:
        if candidate.exists():
            return str(candidate)
    return "../ai-model/best.pt"


# 1. تهيئة قاعدة البيانات وتحميل نموذج YOLOv8 المدرّب
init_db()
model = YOLO(_resolve_model_path())


class RegisterRequest(BaseModel):
    full_name: str
    email: str
    phone: str = ""
    role: str = "İnşaat Mühendisi"
    password: str


class LoginRequest(BaseModel):
    email: str
    password: str


class SaveReportRequest(BaseModel):
    id: str
    triage_code: str
    recommendation: str
    ai_detections: list[dict[str, Any]]
    survey_summary: dict[str, Any]
    created_at: str
    building_label: str | None = None
    latitude: float | None = None
    longitude: float | None = None
    image_width: int | None = None
    image_height: int | None = None


def _get_optional_user(authorization: str | None) -> dict[str, Any] | None:
    if not authorization:
        return None
    parts = authorization.split(" ", 1)
    if len(parts) != 2 or parts[0].lower() != "bearer":
        return None
    payload = decode_access_token(parts[1].strip())
    if not payload or "sub" not in payload:
        return None
    try:
        user_id = int(payload["sub"])
    except (TypeError, ValueError):
        return None
    return get_user_by_id(user_id)


def _require_user(authorization: str | None) -> dict[str, Any]:
    user = _get_optional_user(authorization)
    if not user:
        raise HTTPException(
            status_code=401,
            detail="Oturum geçersiz veya süresi dolmuş. Lütfen tekrar giriş yapın.",
        )
    return user


@app.get("/")
def home():
    return {
        "status": "online",
        "message": "CrisisTriage-AI Backend is running!",
        "version": "2.0",
    }


@app.post("/auth/register")
def register(payload: RegisterRequest):
    if not payload.full_name.strip():
        raise HTTPException(status_code=422, detail="Ad soyad gereklidir.")
    if "@" not in payload.email:
        raise HTTPException(
            status_code=422,
            detail="Geçerli bir e-posta adresi girin.",
        )
    if len(payload.password) < 8:
        raise HTTPException(
            status_code=422,
            detail="Şifre en az 8 karakter olmalıdır.",
        )

    user = create_user(
        full_name=payload.full_name,
        email=payload.email,
        phone=payload.phone,
        role=payload.role,
        password=payload.password,
    )
    if user is None:
        raise HTTPException(
            status_code=409,
            detail="Bu e-posta adresi ile zaten bir hesap kayıtlı.",
        )

    token = create_access_token(
        user_id=user["id"],
        email=user["email"],
        role=user["role"],
    )
    return {
        "access_token": token,
        "token_type": "bearer",
        "user": user,
    }


@app.post("/auth/login")
def login(payload: LoginRequest):
    user = authenticate_user(payload.email, payload.password)
    if user is None:
        raise HTTPException(
            status_code=401,
            detail="E-posta veya şifre hatalı.",
        )

    token = create_access_token(
        user_id=user["id"],
        email=user["email"],
        role=user["role"],
    )
    return {
        "access_token": token,
        "token_type": "bearer",
        "user": user,
    }


@app.get("/auth/me")
def me(authorization: str | None = Header(default=None)):
    return {"user": _require_user(authorization)}


@app.get("/reports")
def get_reports(authorization: str | None = Header(default=None)):
    user = _require_user(authorization)
    return {"reports": list_reports(user["id"])}


@app.post("/reports")
def save_report(
    payload: SaveReportRequest,
    authorization: str | None = Header(default=None),
):
    user = _require_user(authorization)
    return upsert_report(payload.model_dump(), user["id"])


@app.delete("/reports/{report_id}")
def remove_report(
    report_id: str,
    authorization: str | None = Header(default=None),
):
    user = _require_user(authorization)
    deleted = delete_report(report_id, user["id"])
    if not deleted:
        raise HTTPException(status_code=404, detail="Rapor bulunamadı.")
    return {"status": "deleted", "id": report_id}


@app.post("/analyze")
async def analyze_building(
    image: UploadFile = File(...),
    door_jammed: bool = Form(False),      # هل الأبواب/النوافذ محشورة؟
    rebar_visible: bool = Form(False),    # هل حديد التسليح ظاهر أو مثني؟
    x_cracks: bool = Form(False),         # هل توجد شروخ متقاطعة (X)؟
    building_tilted: bool = Form(False),  # هل يوجد ميلان واضح بالمبنى؟
    building_label: str | None = Form(None),
    latitude: float | None = Form(None),
    longitude: float | None = Form(None),
):
    try:
        # 2. قراءة الصورة المرفوعة وتصحيح اتجاه EXIF وتحويلها لصيغة يفهمها النموذج
        image_bytes = await image.read()
        img = ImageOps.exif_transpose(Image.open(io.BytesIO(image_bytes))).convert("RGB")
        img_width, img_height = img.size

        # 3. تشغيل نموذج الذكاء الاصطناعي على الصورة (CPU ليتوافق مع ZeroGPU)
        results = model.predict(img, conf=0.25, device="cpu")
    except Exception as exc:
        raise HTTPException(
            status_code=500,
            detail=f"Analiz hatası: {type(exc).__name__}: {exc}",
        ) from exc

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
                "bbox": xyxyn,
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
        "building_label": building_label,
        "latitude": latitude,
        "longitude": longitude,
        "ai_detections": detections,
        "survey_summary": {
            "door_jammed": door_jammed,
            "rebar_visible": rebar_visible,
            "x_cracks": x_cracks,
            "building_tilted": building_tilted,
        },
    }
