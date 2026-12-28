import base64
import hashlib
import hmac
import json
import os
import secrets
import sqlite3
from datetime import datetime, timedelta, timezone
from pathlib import Path
from typing import Any

# Canonical v3.0 Roles
ROLE_CITIZEN = "Vatandaş"
ROLE_ENGINEER = "İnşaat Mühendisi"
ROLE_AFAD = "AFAD / Saha Ekibi"
VALID_ROLES = {ROLE_CITIZEN, ROLE_ENGINEER, ROLE_AFAD}

# Workflow State Machine Constants
STATUS_PENDING_REVIEW = "PENDING_REVIEW"
STATUS_ENGINEER_CONFIRMED = "ENGINEER_CONFIRMED"
STATUS_FIELD_IN_PROGRESS = "FIELD_IN_PROGRESS"
STATUS_FIELD_COMPLETED = "FIELD_COMPLETED"
VALID_WORKFLOW_STATUSES = {
    STATUS_PENDING_REVIEW,
    STATUS_ENGINEER_CONFIRMED,
    STATUS_FIELD_IN_PROGRESS,
    STATUS_FIELD_COMPLETED,
}
AFAD_VISIBLE_STATUSES = (
    STATUS_ENGINEER_CONFIRMED,
    STATUS_FIELD_IN_PROGRESS,
    STATUS_FIELD_COMPLETED,
)

VALID_TRIAGE_CODES = {"RED", "YELLOW", "GREEN"}

DEMO_ACCOUNTS: list[dict[str, Any]] = [
    {
        "full_name": "Ahmet Yılmaz",
        "email": "vatandas@crisistriage.tr",
        "phone": "0532 100 10 01",
        "role": ROLE_CITIZEN,
        "imo_sicil_no": None,
        "password": "Demo1234!",
    },
    {
        "full_name": "Kemal Kaya",
        "email": "muhendis@crisistriage.tr",
        "phone": "0532 200 20 02",
        "role": ROLE_ENGINEER,
        "imo_sicil_no": "İMO-48219",
        "password": "Demo1234!",
    },
    {
        "full_name": "Hatay AFAD Ekibi",
        "email": "afad@crisistriage.tr",
        "phone": "0532 300 30 03",
        "role": ROLE_AFAD,
        "imo_sicil_no": None,
        "password": "Demo1234!",
    },
]


def normalize_role(role: str | None) -> str:
    raw = (role or "").strip()
    lowered = raw.lower()
    if raw == "Arama Kurtarma" or "afad" in lowered or "arama" in lowered or "saha" in lowered:
        return ROLE_AFAD
    if "mühendis" in lowered or "muhendis" in lowered:
        return ROLE_ENGINEER
    if "vatandaş" in lowered or "vatandas" in lowered:
        return ROLE_CITIZEN
    if raw in VALID_ROLES:
        return raw
    return ROLE_CITIZEN


def get_db_path() -> Path:
    custom = os.environ.get("CRISIS_DB_PATH")
    if custom:
        return Path(custom)
    return Path(__file__).resolve().parent / "crisistriage.db"


def get_jwt_secret() -> str:
    return os.environ.get(
        "CRISIS_JWT_SECRET",
        "crisistriage-ai-dev-secret-change-in-prod",
    )


def _connect() -> sqlite3.Connection:
    db_path = get_db_path()
    db_path.parent.mkdir(parents=True, exist_ok=True)
    conn = sqlite3.connect(str(db_path))
    conn.row_factory = sqlite3.Row
    conn.execute("PRAGMA foreign_keys = ON")
    return conn


def _ensure_column(
    conn: sqlite3.Connection,
    table: str,
    column: str,
    definition: str,
) -> None:
    existing_cols = {
        row["name"]
        for row in conn.execute(f"PRAGMA table_info({table})").fetchall()
    }
    if column not in existing_cols:
        conn.execute(f"ALTER TABLE {table} ADD COLUMN {column} {definition}")


def init_db() -> None:
    with _connect() as conn:
        conn.execute(
            """
            CREATE TABLE IF NOT EXISTS users (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                full_name TEXT NOT NULL,
                email TEXT UNIQUE NOT NULL,
                phone TEXT NOT NULL DEFAULT '',
                role TEXT NOT NULL,
                imo_sicil_no TEXT,
                password_hash TEXT NOT NULL,
                created_at TEXT NOT NULL
            )
            """
        )
        conn.execute(
            """
            CREATE TABLE IF NOT EXISTS reports (
                id TEXT PRIMARY KEY,
                user_id INTEGER,
                citizen_name TEXT,
                citizen_phone TEXT,
                triage_code TEXT NOT NULL,
                ai_triage_code TEXT,
                final_triage_code TEXT,
                workflow_status TEXT NOT NULL DEFAULT 'PENDING_REVIEW',
                recommendation TEXT NOT NULL,
                building_label TEXT,
                floor_count INTEGER,
                uavt_code TEXT,
                latitude REAL,
                longitude REAL,
                image_width INTEGER,
                image_height INTEGER,
                ai_detections_json TEXT NOT NULL,
                photos_json TEXT NOT NULL DEFAULT '[]',
                survey_summary_json TEXT NOT NULL,
                engineer_id INTEGER,
                engineer_name TEXT,
                engineer_imo_no TEXT,
                engineer_note TEXT,
                engineer_signature_mock TEXT,
                engineer_reviewed_at TEXT,
                field_team_id INTEGER,
                field_team_name TEXT,
                field_note TEXT,
                field_updated_at TEXT,
                created_at TEXT NOT NULL,
                FOREIGN KEY(user_id) REFERENCES users(id) ON DELETE CASCADE
            )
            """
        )

        # Safe ALTER TABLE migrations for existing v2.0 SQLite databases
        _ensure_column(conn, "users", "imo_sicil_no", "TEXT")

        report_migrations = [
            ("citizen_name", "TEXT"),
            ("citizen_phone", "TEXT"),
            ("ai_triage_code", "TEXT"),
            ("final_triage_code", "TEXT"),
            ("workflow_status", "TEXT NOT NULL DEFAULT 'PENDING_REVIEW'"),
            ("floor_count", "INTEGER"),
            ("uavt_code", "TEXT"),
            ("photos_json", "TEXT NOT NULL DEFAULT '[]'"),
            ("engineer_id", "INTEGER"),
            ("engineer_name", "TEXT"),
            ("engineer_imo_no", "TEXT"),
            ("engineer_note", "TEXT"),
            ("engineer_signature_mock", "TEXT"),
            ("engineer_reviewed_at", "TEXT"),
            ("field_team_id", "INTEGER"),
            ("field_team_name", "TEXT"),
            ("field_note", "TEXT"),
            ("field_updated_at", "TEXT"),
        ]
        for col_name, col_def in report_migrations:
            _ensure_column(conn, "reports", col_name, col_def)

        # Backfill legacy records cleanly
        conn.execute(
            "UPDATE users SET role = ? WHERE role = 'Arama Kurtarma'",
            (ROLE_AFAD,),
        )
        conn.execute(
            """
            UPDATE reports
            SET ai_triage_code = triage_code
            WHERE ai_triage_code IS NULL OR ai_triage_code = ''
            """
        )
        conn.execute(
            """
            UPDATE reports
            SET workflow_status = ?
            WHERE workflow_status IS NULL OR workflow_status = ''
            """,
            (STATUS_PENDING_REVIEW,),
        )
        conn.execute(
            """
            UPDATE reports
            SET photos_json = '[]'
            WHERE photos_json IS NULL OR photos_json = ''
            """
        )
        conn.commit()

    seed_demo_users()


def hash_password(password: str) -> str:
    salt = secrets.token_hex(16)
    digest = hashlib.pbkdf2_hmac(
        "sha256",
        password.encode("utf-8"),
        salt.encode("utf-8"),
        120_000,
    ).hex()
    return f"{salt}${digest}"


def verify_password(password: str, stored_hash: str) -> bool:
    try:
        salt, expected_digest = stored_hash.split("$", 1)
    except ValueError:
        return False
    computed_digest = hashlib.pbkdf2_hmac(
        "sha256",
        password.encode("utf-8"),
        salt.encode("utf-8"),
        120_000,
    ).hex()
    return hmac.compare_digest(computed_digest, expected_digest)


def seed_demo_users() -> None:
    now_iso = datetime.now(timezone.utc).isoformat()
    with _connect() as conn:
        for account in DEMO_ACCOUNTS:
            normalized_email = account["email"].strip().lower()
            existing = conn.execute(
                "SELECT id FROM users WHERE email = ?",
                (normalized_email,),
            ).fetchone()
            if existing is None:
                conn.execute(
                    """
                    INSERT INTO users (
                        full_name, email, phone, role, imo_sicil_no,
                        password_hash, created_at
                    )
                    VALUES (?, ?, ?, ?, ?, ?, ?)
                    """,
                    (
                        account["full_name"],
                        normalized_email,
                        account["phone"],
                        account["role"],
                        account["imo_sicil_no"],
                        hash_password(account["password"]),
                        now_iso,
                    ),
                )
        conn.commit()


def get_demo_accounts() -> list[dict[str, Any]]:
    return [dict(account) for account in DEMO_ACCOUNTS]


def _b64url_encode(data: bytes) -> str:
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode("ascii")


def _b64url_decode(segment: str) -> bytes:
    padding = "=" * (-len(segment) % 4)
    return base64.urlsafe_b64decode(segment + padding)


def create_access_token(
    user_id: int,
    email: str,
    role: str,
    expires_days: int = 30,
) -> str:
    header = {"alg": "HS256", "typ": "JWT"}
    now = datetime.now(timezone.utc)
    payload = {
        "sub": str(user_id),
        "email": email,
        "role": normalize_role(role),
        "iat": int(now.timestamp()),
        "exp": int((now + timedelta(days=expires_days)).timestamp()),
    }
    header_b64 = _b64url_encode(
        json.dumps(header, separators=(",", ":")).encode("utf-8")
    )
    payload_b64 = _b64url_encode(
        json.dumps(payload, separators=(",", ":")).encode("utf-8")
    )
    signing_input = f"{header_b64}.{payload_b64}".encode("ascii")
    signature = hmac.new(
        get_jwt_secret().encode("utf-8"),
        signing_input,
        hashlib.sha256,
    ).digest()
    return f"{header_b64}.{payload_b64}.{_b64url_encode(signature)}"


def decode_access_token(token: str) -> dict[str, Any] | None:
    try:
        parts = token.split(".")
        if len(parts) != 3:
            return None
        header_b64, payload_b64, signature_b64 = parts
        signing_input = f"{header_b64}.{payload_b64}".encode("ascii")
        expected_sig = hmac.new(
            get_jwt_secret().encode("utf-8"),
            signing_input,
            hashlib.sha256,
        ).digest()
        actual_sig = _b64url_decode(signature_b64)
        if not hmac.compare_digest(expected_sig, actual_sig):
            return None
        payload = json.loads(_b64url_decode(payload_b64).decode("utf-8"))
        exp = payload.get("exp")
        if not isinstance(exp, int) or exp < int(datetime.now(timezone.utc).timestamp()):
            return None
        return payload
    except Exception:
        return None


def _row_to_user_dict(row: sqlite3.Row) -> dict[str, Any]:
    keys = row.keys()
    return {
        "id": row["id"],
        "full_name": row["full_name"],
        "email": row["email"],
        "phone": row["phone"],
        "role": normalize_role(row["role"]),
        "imo_sicil_no": row["imo_sicil_no"] if "imo_sicil_no" in keys else None,
        "created_at": row["created_at"],
    }


def _safe_json_loads(raw: str | None, fallback: Any) -> Any:
    if not raw:
        return fallback
    try:
        return json.loads(raw)
    except Exception:
        return fallback


def _row_to_report_dict(row: sqlite3.Row) -> dict[str, Any]:
    keys = row.keys()
    ai_code = (
        row["ai_triage_code"]
        if "ai_triage_code" in keys and row["ai_triage_code"]
        else row["triage_code"]
    )
    final_code = row["final_triage_code"] if "final_triage_code" in keys else None
    effective_code = final_code or ai_code or row["triage_code"]
    workflow_status = (
        row["workflow_status"]
        if "workflow_status" in keys and row["workflow_status"]
        else STATUS_PENDING_REVIEW
    )
    return {
        "id": row["id"],
        "user_id": row["user_id"],
        "citizen_name": row["citizen_name"] if "citizen_name" in keys else None,
        "citizen_phone": row["citizen_phone"] if "citizen_phone" in keys else None,
        "triage_code": effective_code,
        "ai_triage_code": ai_code,
        "final_triage_code": final_code,
        "workflow_status": workflow_status,
        "recommendation": row["recommendation"],
        "building_label": row["building_label"],
        "floor_count": row["floor_count"] if "floor_count" in keys else None,
        "uavt_code": row["uavt_code"] if "uavt_code" in keys else None,
        "latitude": row["latitude"],
        "longitude": row["longitude"],
        "image_width": row["image_width"],
        "image_height": row["image_height"],
        "ai_detections": _safe_json_loads(row["ai_detections_json"], []),
        "photos": _safe_json_loads(row["photos_json"], []) if "photos_json" in keys else [],
        "survey_summary": _safe_json_loads(row["survey_summary_json"], {}),
        "engineer_id": row["engineer_id"] if "engineer_id" in keys else None,
        "engineer_name": row["engineer_name"] if "engineer_name" in keys else None,
        "engineer_imo_no": row["engineer_imo_no"] if "engineer_imo_no" in keys else None,
        "engineer_note": row["engineer_note"] if "engineer_note" in keys else None,
        "engineer_signature_mock": (
            row["engineer_signature_mock"] if "engineer_signature_mock" in keys else None
        ),
        "engineer_reviewed_at": (
            row["engineer_reviewed_at"] if "engineer_reviewed_at" in keys else None
        ),
        "field_team_id": row["field_team_id"] if "field_team_id" in keys else None,
        "field_team_name": row["field_team_name"] if "field_team_name" in keys else None,
        "field_note": row["field_note"] if "field_note" in keys else None,
        "field_updated_at": row["field_updated_at"] if "field_updated_at" in keys else None,
        "created_at": row["created_at"],
    }


def create_user(
    full_name: str,
    email: str,
    phone: str,
    role: str,
    password: str,
    imo_sicil_no: str | None = None,
) -> dict[str, Any] | None:
    normalized_email = email.strip().lower()
    normalized_role = normalize_role(role)
    cleaned_imo = (imo_sicil_no or "").strip() or None
    now_iso = datetime.now(timezone.utc).isoformat()
    pwd_hash = hash_password(password)

    with _connect() as conn:
        try:
            cursor = conn.execute(
                """
                INSERT INTO users (
                    full_name, email, phone, role, imo_sicil_no,
                    password_hash, created_at
                )
                VALUES (?, ?, ?, ?, ?, ?, ?)
                """,
                (
                    full_name.strip(),
                    normalized_email,
                    phone.strip(),
                    normalized_role,
                    cleaned_imo,
                    pwd_hash,
                    now_iso,
                ),
            )
            conn.commit()
            user_id = cursor.lastrowid
        except sqlite3.IntegrityError:
            return None

        row = conn.execute(
            "SELECT * FROM users WHERE id = ?",
            (user_id,),
        ).fetchone()
        return _row_to_user_dict(row) if row else None


def authenticate_user(email: str, password: str) -> dict[str, Any] | None:
    normalized_email = email.strip().lower()
    with _connect() as conn:
        row = conn.execute(
            "SELECT * FROM users WHERE email = ?",
            (normalized_email,),
        ).fetchone()
        if not row:
            return None
        if not verify_password(password, row["password_hash"]):
            return None
        return _row_to_user_dict(row)


def get_user_by_id(user_id: int) -> dict[str, Any] | None:
    with _connect() as conn:
        row = conn.execute(
            "SELECT * FROM users WHERE id = ?",
            (user_id,),
        ).fetchone()
        return _row_to_user_dict(row) if row else None


def upsert_report(
    report_data: dict[str, Any],
    user_id: int | None,
    user: dict[str, Any] | None = None,
) -> dict[str, Any]:
    report_id = str(report_data["id"]).strip()
    detections_json = json.dumps(report_data.get("ai_detections", []))
    photos_json = json.dumps(report_data.get("photos", []))
    survey_json = json.dumps(report_data.get("survey_summary", {}))

    raw_triage = str(report_data.get("triage_code") or "YELLOW").upper()
    if raw_triage not in VALID_TRIAGE_CODES:
        raw_triage = "YELLOW"

    raw_ai_code = str(report_data.get("ai_triage_code") or raw_triage).upper()
    if raw_ai_code not in VALID_TRIAGE_CODES:
        raw_ai_code = raw_triage

    raw_final_code = report_data.get("final_triage_code")
    final_code: str | None = None
    if raw_final_code:
        candidate = str(raw_final_code).upper()
        if candidate in VALID_TRIAGE_CODES:
            final_code = candidate

    raw_status = str(report_data.get("workflow_status") or STATUS_PENDING_REVIEW).upper()
    workflow_status = raw_status if raw_status in VALID_WORKFLOW_STATUSES else STATUS_PENDING_REVIEW

    citizen_name = report_data.get("citizen_name") or (user.get("full_name") if user else None)
    citizen_phone = report_data.get("citizen_phone") or (user.get("phone") if user else None)
    effective_code = final_code or raw_ai_code

    with _connect() as conn:
        existing = conn.execute(
            "SELECT * FROM reports WHERE id = ?",
            (report_id,),
        ).fetchone()

        if existing:
            # Preserve engineer & field workflow data if the report was already reviewed
            existing_status = existing["workflow_status"] or STATUS_PENDING_REVIEW
            if existing_status != STATUS_PENDING_REVIEW:
                workflow_status = existing_status
                final_code = existing["final_triage_code"] or final_code
                effective_code = final_code or existing["ai_triage_code"] or raw_ai_code
            ai_code_to_store = existing["ai_triage_code"] or raw_ai_code
            conn.execute(
                """
                UPDATE reports SET
                    user_id = COALESCE(?, user_id),
                    citizen_name = COALESCE(?, citizen_name),
                    citizen_phone = COALESCE(?, citizen_phone),
                    triage_code = ?,
                    ai_triage_code = ?,
                    final_triage_code = ?,
                    workflow_status = ?,
                    recommendation = ?,
                    building_label = ?,
                    floor_count = COALESCE(?, floor_count),
                    uavt_code = COALESCE(?, uavt_code),
                    latitude = ?,
                    longitude = ?,
                    image_width = ?,
                    image_height = ?,
                    ai_detections_json = ?,
                    photos_json = ?,
                    survey_summary_json = ?,
                    created_at = ?
                WHERE id = ?
                """,
                (
                    user_id,
                    citizen_name,
                    citizen_phone,
                    effective_code,
                    ai_code_to_store,
                    final_code,
                    workflow_status,
                    str(report_data["recommendation"]),
                    report_data.get("building_label"),
                    report_data.get("floor_count"),
                    report_data.get("uavt_code"),
                    report_data.get("latitude"),
                    report_data.get("longitude"),
                    report_data.get("image_width"),
                    report_data.get("image_height"),
                    detections_json,
                    photos_json,
                    survey_json,
                    str(report_data["created_at"]),
                    report_id,
                ),
            )
        else:
            conn.execute(
                """
                INSERT INTO reports (
                    id, user_id, citizen_name, citizen_phone,
                    triage_code, ai_triage_code, final_triage_code, workflow_status,
                    recommendation, building_label, floor_count, uavt_code,
                    latitude, longitude, image_width, image_height,
                    ai_detections_json, photos_json, survey_summary_json,
                    engineer_id, engineer_name, engineer_imo_no,
                    engineer_note, engineer_signature_mock, engineer_reviewed_at,
                    field_team_id, field_team_name, field_note, field_updated_at,
                    created_at
                )
                VALUES (
                    ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?,
                    ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?
                )
                """,
                (
                    report_id,
                    user_id,
                    citizen_name,
                    citizen_phone,
                    effective_code,
                    raw_ai_code,
                    final_code,
                    workflow_status,
                    str(report_data["recommendation"]),
                    report_data.get("building_label"),
                    report_data.get("floor_count"),
                    report_data.get("uavt_code"),
                    report_data.get("latitude"),
                    report_data.get("longitude"),
                    report_data.get("image_width"),
                    report_data.get("image_height"),
                    detections_json,
                    photos_json,
                    survey_json,
                    report_data.get("engineer_id"),
                    report_data.get("engineer_name"),
                    report_data.get("engineer_imo_no"),
                    report_data.get("engineer_note"),
                    report_data.get("engineer_signature_mock"),
                    report_data.get("engineer_reviewed_at"),
                    report_data.get("field_team_id"),
                    report_data.get("field_team_name"),
                    report_data.get("field_note"),
                    report_data.get("field_updated_at"),
                    str(report_data["created_at"]),
                ),
            )
        conn.commit()
    return {
        "status": "saved",
        "id": report_id,
        "workflow_status": workflow_status,
    }


def _priority_order_sql() -> str:
    return """
        CASE UPPER(COALESCE(final_triage_code, ai_triage_code, triage_code))
            WHEN 'RED' THEN 0
            WHEN 'YELLOW' THEN 1
            ELSE 2
        END ASC,
        created_at DESC
    """


def list_reports(user_id: int) -> list[dict[str, Any]]:
    with _connect() as conn:
        rows = conn.execute(
            f"""
            SELECT * FROM reports
            WHERE user_id = ?
            ORDER BY {_priority_order_sql()}
            """,
            (user_id,),
        ).fetchall()
    return [_row_to_report_dict(row) for row in rows]


def list_reports_for_user(user: dict[str, Any]) -> list[dict[str, Any]]:
    role = normalize_role(user.get("role"))
    with _connect() as conn:
        if role == ROLE_ENGINEER:
            rows = conn.execute(
                f"""
                SELECT * FROM reports
                ORDER BY
                    CASE workflow_status
                        WHEN 'PENDING_REVIEW' THEN 0
                        WHEN 'ENGINEER_CONFIRMED' THEN 1
                        WHEN 'FIELD_IN_PROGRESS' THEN 2
                        ELSE 3
                    END ASC,
                    {_priority_order_sql()}
                """
            ).fetchall()
        elif role == ROLE_AFAD:
            placeholders = ",".join("?" for _ in AFAD_VISIBLE_STATUSES)
            rows = conn.execute(
                f"""
                SELECT * FROM reports
                WHERE workflow_status IN ({placeholders})
                ORDER BY {_priority_order_sql()}
                """,
                AFAD_VISIBLE_STATUSES,
            ).fetchall()
        else:
            rows = conn.execute(
                """
                SELECT * FROM reports
                WHERE user_id = ?
                ORDER BY created_at DESC
                """,
                (user["id"],),
            ).fetchall()
    return [_row_to_report_dict(row) for row in rows]


def get_report_by_id(report_id: str) -> dict[str, Any] | None:
    with _connect() as conn:
        row = conn.execute(
            "SELECT * FROM reports WHERE id = ?",
            (report_id,),
        ).fetchone()
    return _row_to_report_dict(row) if row else None


def apply_engineer_review(
    report_id: str,
    engineer: dict[str, Any],
    final_triage_code: str,
    engineer_note: str,
    signature_mock: str | None = None,
) -> dict[str, Any] | None:
    code = final_triage_code.strip().upper()
    if code not in VALID_TRIAGE_CODES:
        raise ValueError("Geçersiz triyaj kodu. RED, YELLOW veya GREEN olmalıdır.")

    now_iso = datetime.now(timezone.utc).isoformat()
    imo_no = engineer.get("imo_sicil_no") or ""
    sig_value = (signature_mock or "").strip() or (
        f"MOCK-EIMZA|{engineer.get('full_name', '')}|{imo_no}|{now_iso[:10]}"
    )

    with _connect() as conn:
        existing = conn.execute(
            "SELECT * FROM reports WHERE id = ?",
            (report_id,),
        ).fetchone()
        if existing is None:
            return None

        # Preserve ai_triage_code permanently for AI vs Engineer accuracy comparison
        ai_code = existing["ai_triage_code"] or existing["triage_code"]
        conn.execute(
            """
            UPDATE reports SET
                ai_triage_code = ?,
                final_triage_code = ?,
                triage_code = ?,
                workflow_status = ?,
                engineer_id = ?,
                engineer_name = ?,
                engineer_imo_no = ?,
                engineer_note = ?,
                engineer_signature_mock = ?,
                engineer_reviewed_at = ?
            WHERE id = ?
            """,
            (
                ai_code,
                code,
                code,
                STATUS_ENGINEER_CONFIRMED,
                engineer["id"],
                engineer.get("full_name"),
                imo_no or None,
                engineer_note.strip(),
                sig_value,
                now_iso,
                report_id,
            ),
        )
        conn.commit()
        updated = conn.execute(
            "SELECT * FROM reports WHERE id = ?",
            (report_id,),
        ).fetchone()
    return _row_to_report_dict(updated) if updated else None


def apply_field_status(
    report_id: str,
    afad_user: dict[str, Any],
    workflow_status: str,
    field_note: str | None = None,
) -> dict[str, Any] | None:
    target_status = workflow_status.strip().upper()
    if target_status not in {STATUS_FIELD_IN_PROGRESS, STATUS_FIELD_COMPLETED}:
        raise ValueError(
            "Geçersiz saha durumu. FIELD_IN_PROGRESS veya FIELD_COMPLETED olmalıdır."
        )

    now_iso = datetime.now(timezone.utc).isoformat()
    with _connect() as conn:
        existing = conn.execute(
            "SELECT * FROM reports WHERE id = ?",
            (report_id,),
        ).fetchone()
        if existing is None:
            return None

        current_status = existing["workflow_status"] or STATUS_PENDING_REVIEW
        if current_status == STATUS_PENDING_REVIEW:
            raise ValueError(
                "Mühendis onayı olmayan raporlar için saha durumu güncellenemez."
            )

        note_to_save = (
            field_note.strip()
            if field_note is not None
            else (existing["field_note"] or "")
        )
        conn.execute(
            """
            UPDATE reports SET
                workflow_status = ?,
                field_team_id = ?,
                field_team_name = ?,
                field_note = ?,
                field_updated_at = ?
            WHERE id = ?
            """,
            (
                target_status,
                afad_user["id"],
                afad_user.get("full_name"),
                note_to_save or None,
                now_iso,
                report_id,
            ),
        )
        conn.commit()
        updated = conn.execute(
            "SELECT * FROM reports WHERE id = ?",
            (report_id,),
        ).fetchone()
    return _row_to_report_dict(updated) if updated else None


def delete_report(
    report_id: str,
    user_id: int,
    user_role: str | None = None,
) -> bool:
    role = normalize_role(user_role) if user_role else ROLE_CITIZEN
    with _connect() as conn:
        if role == ROLE_ENGINEER:
            cursor = conn.execute(
                "DELETE FROM reports WHERE id = ?",
                (report_id,),
            )
        else:
            cursor = conn.execute(
                "DELETE FROM reports WHERE id = ? AND user_id = ?",
                (report_id, user_id),
            )
        conn.commit()
        return cursor.rowcount > 0
