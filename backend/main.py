import io
import json
import os
import urllib.request
import uuid
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

from fastapi import FastAPI, File, Form, Header, HTTPException, UploadFile
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import FileResponse
from PIL import Image, ImageOps
from pydantic import BaseModel
from ultralytics import YOLO

from database import (
    ROLE_AFAD,
    ROLE_ENGINEER,
    STATUS_FIELD_IN_PROGRESS,
    STATUS_PENDING_REVIEW,
    apply_engineer_review,
    apply_field_status,
    authenticate_user,
    create_access_token,
    create_notification,
    create_user,
    decode_access_token,
    delete_report,
    get_db_engine_name,
    get_demo_accounts,
    get_device_tokens,
    get_user_by_id,
    init_db,
    list_notifications_for_user,
    list_reports_for_user,
    mark_all_notifications_read,
    mark_notification_read,
    normalize_role,
    save_device_token,
    upsert_report,
)

APP_VERSION = "3.1"
MAX_PHOTOS_PER_REPORT = int(os.environ.get("MAX_PHOTOS_PER_REPORT", "15"))
MAX_IMAGE_SIDE = 1280
JPEG_QUALITY = 80

SUPABASE_URL = (os.environ.get("SUPABASE_URL") or "").strip().rstrip("/")
SUPABASE_SERVICE_KEY = (os.environ.get("SUPABASE_SERVICE_KEY") or "").strip()
SUPABASE_BUCKET = (os.environ.get("SUPABASE_BUCKET") or "report-photos").strip()

app = FastAPI(title="CrisisTriage-AI API", version=APP_VERSION)

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)


def _get_storage_mode() -> str:
    return "supabase" if (SUPABASE_URL and SUPABASE_SERVICE_KEY) else "local"


def _resolve_upload_dir() -> Path:
    custom = os.environ.get("CRISIS_UPLOAD_DIR")
    target = Path(custom) if custom else Path(__file__).resolve().parent / "uploads"
    target.mkdir(parents=True, exist_ok=True)
    return target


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


def _upload_photo_bytes(filename: str, jpeg_bytes: bytes) -> str:
    if _get_storage_mode() == "supabase":
        try:
            upload_url = (
                f"{SUPABASE_URL}/storage/v1/object/{SUPABASE_BUCKET}/{filename}"
            )
            req = urllib.request.Request(
                upload_url,
                data=jpeg_bytes,
                method="POST",
                headers={
                    "Authorization": f"Bearer {SUPABASE_SERVICE_KEY}",
                    "apikey": SUPABASE_SERVICE_KEY,
                    "Content-Type": "image/jpeg",
                    "x-upsert": "true",
                },
            )
            with urllib.request.urlopen(req, timeout=15) as resp:
                if 200 <= resp.status < 300:
                    return (
                        f"{SUPABASE_URL}/storage/v1/object/public/"
                        f"{SUPABASE_BUCKET}/{filename}"
                    )
        except Exception:
            pass

    UPLOAD_DIR.mkdir(parents=True, exist_ok=True)
    save_path = UPLOAD_DIR / filename
    save_path.write_bytes(jpeg_bytes)
    return f"/uploads/{filename}"


_firebase_initialized = False


def _send_fcm_push(
    title: str,
    body: str,
    severity: str,
    user_id: int | None = None,
    target_role: str | None = None,
    report_id: str | None = None,
) -> None:
    global _firebase_initialized
    cred_json = (os.environ.get("FIREBASE_SERVICE_ACCOUNT_JSON") or "").strip()
    if not cred_json:
        return

    try:
        import firebase_admin
        from firebase_admin import credentials, messaging

        if not _firebase_initialized:
            if not firebase_admin._apps:
                cred_data = json.loads(cred_json)
                cred = credentials.Certificate(cred_data)
                firebase_admin.initialize_app(cred)
            _firebase_initialized = True

        tokens = get_device_tokens(user_id=user_id, role=target_role)
        if not tokens:
            return

        message = messaging.MulticastMessage(
            notification=messaging.Notification(title=title, body=body),
            data={
                "severity": severity,
                "report_id": report_id or "",
            },
            tokens=tokens,
        )
        messaging.send_each_for_multicast(message)
    except Exception:
        # Non-blocking push notification failure should never break workflow APIs
        pass


def _notify(
    title: str,
    body: str,
    severity: str = "INFO",
    user_id: int | None = None,
    target_role: str | None = None,
    report_id: str | None = None,
) -> dict[str, Any]:
    notif = create_notification(
        title=title,
        body=body,
        severity=severity,
        user_id=user_id,
        target_role=target_role,
        report_id=report_id,
    )
    _send_fcm_push(
        title=title,
        body=body,
        severity=severity,
        user_id=user_id,
        target_role=target_role,
        report_id=report_id,
    )
    return notif


UPLOAD_DIR = _resolve_upload_dir()
init_db()
model = YOLO(_resolve_model_path())


class RegisterRequest(BaseModel):
    full_name: str
    email: str
    phone: str = ""
    role: str = "Vatandaş"
    password: str
    imo_sicil_no: str | None = None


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
    ai_triage_code: str | None = None
    final_triage_code: str | None = None
    workflow_status: str = STATUS_PENDING_REVIEW
    building_label: str | None = None
    floor_count: int | None = None
    uavt_code: str | None = None
    latitude: float | None = None
    longitude: float | None = None
    image_width: int | None = None
    image_height: int | None = None
    photos: list[dict[str, Any]] = []
    citizen_name: str | None = None
    citizen_phone: str | None = None


class EngineerReviewRequest(BaseModel):
    final_triage_code: str
    engineer_note: str = ""
    engineer_signature_mock: str | None = None


class FieldStatusRequest(BaseModel):
    workflow_status: str
    field_note: str | None = None


class FcmTokenRequest(BaseModel):
    token: str
    platform: str = "android"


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


def _parse_survey_answer(raw: str | bool | None) -> str:
    if isinstance(raw, bool):
        return "yes" if raw else "no"
    text = (raw or "").strip().lower()
    if text in {"yes", "evet", "true", "1"}:
        return "yes"
    if text in {"unsure", "emin değilim", "emin_degilim", "emin degilim", "unknown", "maybe"}:
        return "unsure"
    return "no"


def _parse_optional_int(raw: str | None) -> int | None:
    if raw is None:
        return None
    text = raw.strip()
    if not text:
        return None
    try:
        value = int(text)
        return value if value > 0 else None
    except ValueError:
        return None


def _parse_optional_float(raw: str | None) -> float | None:
    if raw is None:
        return None
    text = raw.strip()
    if not text:
        return None
    try:
        return float(text)
    except ValueError:
        return None


def _parse_photo_metadata(raw: str | None) -> list[dict[str, Any]]:
    if not raw or not raw.strip():
        return []
    try:
        decoded = json.loads(raw)
        if isinstance(decoded, list):
            return [item for item in decoded if isinstance(item, dict)]
    except Exception:
        pass
    return []


def _resize_image_for_storage(img: Image.Image) -> Image.Image:
    width, height = img.size
    longest = max(width, height)
    if longest <= MAX_IMAGE_SIDE:
        return img
    scale = MAX_IMAGE_SIDE / float(longest)
    new_size = (max(1, int(round(width * scale))), max(1, int(round(height * scale))))
    return img.resize(new_size, Image.Resampling.LANCZOS)


def _severity_rank(code: str) -> int:
    if code == "RED":
        return 2
    if code == "YELLOW":
        return 1
    return 0


def _build_recommendation(triage_code: str, unsure_count: int) -> str:
    if triage_code == "RED":
        return (
            "KIRMIZI KOD (Ön Değerlendirme): Kritik hasar riski! "
            "Binayı derhal terk edin, içeri girmeyin ve acil durumda 112'yi arayın."
        )
    if triage_code == "YELLOW":
        if unsure_count >= 2:
            return (
                "SARI KOD (Ön Değerlendirme): Belirsiz yanıtlar nedeniyle tedbirli değerlendirme. "
                "Yetkili inşaat mühendisi onayı beklenmelidir."
            )
        return (
            "SARI KOD (Ön Değerlendirme): Orta düzey hasar şüphesi. "
            "Yetkili inşaat mühendisi onayı beklenmelidir."
        )
    return (
        "YEŞİL KOD (Ön Değerlendirme): Kritik yapısal hasar tespit edilmedi. "
        "Kesin güvenlik kararı için mühendis incelemesi önerilir."
    )


@app.get("/")
def home():
    return {
        "status": "online",
        "message": "CrisisTriage-AI Backend is running!",
        "version": APP_VERSION,
        "max_photos_per_report": MAX_PHOTOS_PER_REPORT,
        "db_engine": get_db_engine_name(),
        "storage_mode": _get_storage_mode(),
    }


@app.get("/health")
def health():
    return {
        "status": "online",
        "message": "CrisisTriage-AI Backend is running!",
        "version": APP_VERSION,
        "max_photos_per_report": MAX_PHOTOS_PER_REPORT,
        "db_engine": get_db_engine_name(),
        "storage_mode": _get_storage_mode(),
    }


@app.get("/uploads/{filename}")
def get_uploaded_photo(filename: str):
    safe_name = Path(filename).name
    if not safe_name or safe_name != filename:
        raise HTTPException(status_code=400, detail="Geçersiz dosya adı.")
    file_path = (UPLOAD_DIR / safe_name).resolve()
    if UPLOAD_DIR.resolve() not in file_path.parents or not file_path.is_file():
        raise HTTPException(status_code=404, detail="Fotoğraf bulunamadı.")
    return FileResponse(str(file_path))


@app.get("/auth/demo-accounts")
def demo_accounts():
    return {"accounts": get_demo_accounts()}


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

    normalized_role = normalize_role(payload.role)
    cleaned_imo = (payload.imo_sicil_no or "").strip() or None
    if normalized_role == ROLE_ENGINEER and not cleaned_imo:
        raise HTTPException(
            status_code=422,
            detail="İnşaat Mühendisi kaydı için İMO Sicil No zorunludur.",
        )

    user = create_user(
        full_name=payload.full_name,
        email=payload.email,
        phone=payload.phone,
        role=normalized_role,
        password=payload.password,
        imo_sicil_no=cleaned_imo,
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
    return {"reports": list_reports_for_user(user)}


@app.post("/reports")
def save_report(
    payload: SaveReportRequest,
    authorization: str | None = Header(default=None),
):
    user = _require_user(authorization)
    result = upsert_report(payload.model_dump(), user["id"], user=user)
    if result.get("is_new") and result.get("workflow_status") == STATUS_PENDING_REVIEW:
        label = (payload.building_label or "").strip() or f"Bina #{payload.id[-6:]}"
        ai_code = (payload.ai_triage_code or payload.triage_code or "YELLOW").upper()
        _notify(
            title="Yeni Hasar Talebi",
            body=f"{label} için {ai_code} ön kodlu inceleme talebi oluşturuldu.",
            severity=ai_code,
            target_role=ROLE_ENGINEER,
            report_id=payload.id,
        )
    return result


@app.delete("/reports/{report_id}")
def remove_report(
    report_id: str,
    authorization: str | None = Header(default=None),
):
    user = _require_user(authorization)
    deleted = delete_report(report_id, user["id"], user_role=user["role"])
    if not deleted:
        raise HTTPException(status_code=404, detail="Rapor bulunamadı.")
    return {"status": "deleted", "id": report_id}


@app.patch("/reports/{report_id}/engineer-review")
def engineer_review_report(
    report_id: str,
    payload: EngineerReviewRequest,
    authorization: str | None = Header(default=None),
):
    user = _require_user(authorization)
    if normalize_role(user.get("role")) != ROLE_ENGINEER:
        raise HTTPException(
            status_code=403,
            detail="Bu işlem yalnızca İnşaat Mühendisleri için yetkilidir.",
        )
    try:
        updated = apply_engineer_review(
            report_id=report_id,
            engineer=user,
            final_triage_code=payload.final_triage_code,
            engineer_note=payload.engineer_note,
            signature_mock=payload.engineer_signature_mock,
        )
    except ValueError as exc:
        raise HTTPException(status_code=400, detail=str(exc)) from exc

    if updated is None:
        raise HTTPException(status_code=404, detail="Rapor bulunamadı.")

    label = (updated.get("building_label") or "").strip() or f"Bina #{report_id[-6:]}"
    final_code = updated.get("final_triage_code") or updated.get("triage_code") or "YELLOW"
    _notify(
        title="Mühendis Onaylı Yeni Görev",
        body=f"{label} ({final_code}) öncelik haritasına eklendi.",
        severity=final_code,
        target_role=ROLE_AFAD,
        report_id=report_id,
    )
    if updated.get("user_id") is not None:
        _notify(
            title="Raporunuz Onaylandı",
            body=f"{label} için mühendis kararı: {final_code}.",
            severity=final_code,
            user_id=int(updated["user_id"]),
            report_id=report_id,
        )

    return {"status": "confirmed", "report": updated}


@app.patch("/reports/{report_id}/field-status")
def update_field_status(
    report_id: str,
    payload: FieldStatusRequest,
    authorization: str | None = Header(default=None),
):
    user = _require_user(authorization)
    if normalize_role(user.get("role")) != ROLE_AFAD:
        raise HTTPException(
            status_code=403,
            detail="Bu işlem yalnızca AFAD / Saha Ekibi için yetkilidir.",
        )
    try:
        updated = apply_field_status(
            report_id=report_id,
            afad_user=user,
            workflow_status=payload.workflow_status,
            field_note=payload.field_note,
        )
    except ValueError as exc:
        raise HTTPException(status_code=400, detail=str(exc)) from exc

    if updated is None:
        raise HTTPException(status_code=404, detail="Rapor bulunamadı.")

    if updated.get("user_id") is not None:
        label = (updated.get("building_label") or "").strip() or f"Bina #{report_id[-6:]}"
        is_en_route = updated.get("workflow_status") == STATUS_FIELD_IN_PROGRESS
        _notify(
            title="AFAD Ekibi Yola Çıktı" if is_en_route else "Yerinde İnceleme Tamamlandı",
            body=(
                f"{label} için saha ekibi yola çıktı."
                if is_en_route
                else f"{label} için saha incelemesi tamamlandı."
            ),
            severity="YELLOW" if is_en_route else "GREEN",
            user_id=int(updated["user_id"]),
            report_id=report_id,
        )

    return {"status": "updated", "report": updated}


@app.get("/notifications")
def get_notifications(authorization: str | None = Header(default=None)):
    user = _require_user(authorization)
    items = list_notifications_for_user(user)
    unread_count = sum(1 for item in items if not item["is_read"])
    return {"notifications": items, "unread_count": unread_count}


@app.patch("/notifications/{notif_id}/read")
def read_notification(
    notif_id: int,
    authorization: str | None = Header(default=None),
):
    user = _require_user(authorization)
    mark_notification_read(notif_id, user)
    return {"status": "ok", "id": notif_id}


@app.post("/notifications/read-all")
def read_all_notifications(authorization: str | None = Header(default=None)):
    user = _require_user(authorization)
    count = mark_all_notifications_read(user)
    return {"status": "ok", "updated": count}


@app.post("/notifications/fcm-token")
def register_fcm_token(
    payload: FcmTokenRequest,
    authorization: str | None = Header(default=None),
):
    user = _require_user(authorization)
    save_device_token(user["id"], payload.token, payload.platform)
    return {"status": "registered"}


@app.post("/analyze")
async def analyze_building(
    images: list[UploadFile] | None = File(default=None),
    image: UploadFile | None = File(default=None),
    photo_metadata: str | None = Form(None),
    door_jammed: str = Form("no"),
    rebar_visible: str = Form("no"),
    x_cracks: str = Form("no"),
    building_tilted: str = Form("no"),
    building_label: str | None = Form(None),
    floor_count: str | None = Form(None),
    uavt_code: str | None = Form(None),
    latitude: str | None = Form(None),
    longitude: str | None = Form(None),
):
    upload_files: list[UploadFile] = []
    if images:
        upload_files.extend(images)
    if image is not None:
        upload_files.append(image)

    if not upload_files:
        raise HTTPException(
            status_code=422,
            detail="Analiz için en az bir fotoğraf yüklemelisiniz.",
        )
    if len(upload_files) > MAX_PHOTOS_PER_REPORT:
        raise HTTPException(
            status_code=422,
            detail=f"Tek raporda en fazla {MAX_PHOTOS_PER_REPORT} fotoğraf yüklenebilir.",
        )

    parsed_metadata = _parse_photo_metadata(photo_metadata)
    parsed_floor_count = _parse_optional_int(floor_count)
    parsed_lat = _parse_optional_float(latitude)
    parsed_lng = _parse_optional_float(longitude)

    ans_door_jammed = _parse_survey_answer(door_jammed)
    ans_rebar_visible = _parse_survey_answer(rebar_visible)
    ans_x_cracks = _parse_survey_answer(x_cracks)
    ans_building_tilted = _parse_survey_answer(building_tilted)
    answers_list = [ans_door_jammed, ans_rebar_visible, ans_x_cracks, ans_building_tilted]
    unsure_count = sum(1 for ans in answers_list if ans == "unsure")

    report_id = f"rpt-{uuid.uuid4().hex[:12]}"
    created_at_iso = datetime.now(timezone.utc).isoformat()

    photos_payload: list[dict[str, Any]] = []
    all_detections: list[dict[str, Any]] = []
    has_major_damage = False
    has_moderate_damage = False
    primary_width: int | None = None
    primary_height: int | None = None

    try:
        for idx, upload in enumerate(upload_files):
            raw_bytes = await upload.read()
            if not raw_bytes:
                continue

            img = ImageOps.exif_transpose(Image.open(io.BytesIO(raw_bytes))).convert("RGB")
            img = _resize_image_for_storage(img)
            img_width, img_height = img.size
            if primary_width is None:
                primary_width, primary_height = img_width, img_height

            photo_id = f"{report_id}-p{idx + 1}"
            filename = f"{photo_id}_{uuid.uuid4().hex[:6]}.jpg"
            buffer = io.BytesIO()
            img.save(buffer, format="JPEG", quality=JPEG_QUALITY, optimize=True)
            photo_url = _upload_photo_bytes(filename, buffer.getvalue())

            # Run YOLOv8 on CPU to stay compatible with HF Spaces ZeroGPU
            results = model.predict(img, conf=0.25, device="cpu")

            photo_detections: list[dict[str, Any]] = []
            photo_worst = "GREEN"

            for r in results:
                for box in r.boxes:
                    cls_id = int(box.cls[0])
                    class_name = model.names[cls_id]
                    confidence = round(float(box.conf[0]), 2)
                    xyxyn = [round(float(v), 4) for v in box.xyxyn[0].tolist()]

                    det_item = {
                        "damage_type": class_name,
                        "confidence": confidence,
                        "bbox": xyxyn,
                        "photo_id": photo_id,
                        "photo_index": idx,
                    }
                    photo_detections.append(det_item)
                    all_detections.append(det_item)

                    name_lower = class_name.lower()
                    if name_lower == "normal":
                        continue
                    if "major" in name_lower or "severe" in name_lower:
                        has_major_damage = True
                        if _severity_rank("RED") > _severity_rank(photo_worst):
                            photo_worst = "RED"
                    elif "moderate" in name_lower or "crack" in name_lower:
                        has_moderate_damage = True
                        if _severity_rank("YELLOW") > _severity_rank(photo_worst):
                            photo_worst = "YELLOW"

            meta = parsed_metadata[idx] if idx < len(parsed_metadata) else {}
            photo_type = str(meta.get("photo_type") or "Diğer").strip() or "Diğer"
            caption = (str(meta.get("caption")).strip() if meta.get("caption") else None) or None

            photos_payload.append(
                {
                    "id": photo_id,
                    "photo_url": photo_url,
                    "filename": filename,
                    "photo_type": photo_type,
                    "caption": caption,
                    "width": img_width,
                    "height": img_height,
                    "worst_severity": photo_worst,
                    "detections": photo_detections,
                }
            )
    except HTTPException:
        raise
    except Exception as exc:
        raise HTTPException(
            status_code=500,
            detail=f"Analiz hatası: {type(exc).__name__}: {exc}",
        ) from exc

    if not photos_payload:
        raise HTTPException(
            status_code=422,
            detail="Yüklenen fotoğraflar okunamadı. Lütfen geçerli görseller seçin.",
        )

    critical_yes = ans_rebar_visible == "yes" or ans_building_tilted == "yes"
    support_yes = ans_door_jammed == "yes" or ans_x_cracks == "yes"

    if has_major_damage or critical_yes or (has_moderate_damage and support_yes):
        ai_triage_code = "RED"
    elif has_moderate_damage or support_yes or unsure_count >= 2:
        ai_triage_code = "YELLOW"
    else:
        ai_triage_code = "GREEN"

    recommendation = _build_recommendation(ai_triage_code, unsure_count)

    return {
        "id": report_id,
        "triage_code": ai_triage_code,
        "ai_triage_code": ai_triage_code,
        "final_triage_code": None,
        "workflow_status": STATUS_PENDING_REVIEW,
        "recommendation": recommendation,
        "image_width": primary_width,
        "image_height": primary_height,
        "building_label": (building_label or "").strip() or None,
        "floor_count": parsed_floor_count,
        "uavt_code": (uavt_code or "").strip() or None,
        "latitude": parsed_lat,
        "longitude": parsed_lng,
        "created_at": created_at_iso,
        "photos": photos_payload,
        "ai_detections": all_detections,
        "survey_summary": {
            "door_jammed": ans_door_jammed == "yes",
            "rebar_visible": ans_rebar_visible == "yes",
            "x_cracks": ans_x_cracks == "yes",
            "building_tilted": ans_building_tilted == "yes",
            "door_jammed_answer": ans_door_jammed,
            "rebar_visible_answer": ans_rebar_visible,
            "x_cracks_answer": ans_x_cracks,
            "building_tilted_answer": ans_building_tilted,
            "unsure_count": unsure_count,
        },
    }
