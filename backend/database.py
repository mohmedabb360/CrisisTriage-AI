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

# Canonical v3.x Roles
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
        "full_name": "AFAD Saha Ekibi",
        "email": "afad@crisistriage.tr",
        "phone": "0532 300 30 03",
        "role": ROLE_AFAD,
        "imo_sicil_no": None,
        "password": "Demo1234!",
    },
]


def _get_database_url() -> str | None:
    url = (os.environ.get("DATABASE_URL") or "").strip()
    if url.startswith("postgres://") or url.startswith("postgresql://"):
        if url.startswith("postgres://"):
            return "postgresql://" + url[len("postgres://") :]
        return url
    return None


def _is_postgres() -> bool:
    return _get_database_url() is not None


def get_db_engine_name() -> str:
    return "postgresql" if _is_postgres() else "sqlite"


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


def _connect():
    db_url = _get_database_url()
    if db_url:
        import psycopg
        from psycopg.rows import dict_row

        return psycopg.connect(db_url, row_factory=dict_row)

    db_path = get_db_path()
    db_path.parent.mkdir(parents=True, exist_ok=True)
    conn = sqlite3.connect(str(db_path))
    conn.row_factory = sqlite3.Row
    conn.execute("PRAGMA foreign_keys = ON")
    return conn


def _sql(query: str) -> str:
    return query.replace("?", "%s") if _is_postgres() else query


def _exec(conn, query: str, params: tuple[Any, ...] | list[Any] = ()):
    if _is_postgres():
        cur = conn.cursor()
        cur.execute(_sql(query), params)
        return cur
    return conn.execute(query, params)


def _row_dict(row: Any) -> dict[str, Any]:
    if row is None:
        return {}
    return dict(row)


def _ensure_sqlite_column(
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
        if _is_postgres():
            _exec(
                conn,
                """
                CREATE TABLE IF NOT EXISTS users (
                    id SERIAL PRIMARY KEY,
                    full_name TEXT NOT NULL,
                    email TEXT UNIQUE NOT NULL,
                    phone TEXT NOT NULL DEFAULT '',
                    role TEXT NOT NULL,
                    imo_sicil_no TEXT,
                    password_hash TEXT NOT NULL,
                    created_at TEXT NOT NULL
                )
                """,
            )
            _exec(
                conn,
                """
                CREATE TABLE IF NOT EXISTS reports (
                    id TEXT PRIMARY KEY,
                    user_id INTEGER REFERENCES users(id) ON DELETE CASCADE,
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
                    latitude DOUBLE PRECISION,
                    longitude DOUBLE PRECISION,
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
                    created_at TEXT NOT NULL
                )
                """,
            )
            _exec(
                conn,
                """
                CREATE TABLE IF NOT EXISTS notifications (
                    id SERIAL PRIMARY KEY,
                    user_id INTEGER REFERENCES users(id) ON DELETE CASCADE,
                    target_role TEXT,
                    report_id TEXT,
                    title TEXT NOT NULL,
                    body TEXT NOT NULL,
                    severity TEXT NOT NULL DEFAULT 'INFO',
                    is_read INTEGER NOT NULL DEFAULT 0,
                    created_at TEXT NOT NULL
                )
                """,
            )
            _exec(
                conn,
                """
                CREATE TABLE IF NOT EXISTS device_tokens (
                    id SERIAL PRIMARY KEY,
                    user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
                    token TEXT UNIQUE NOT NULL,
                    platform TEXT NOT NULL DEFAULT 'android',
                    updated_at TEXT NOT NULL
                )
                """,
            )
        else:
            _exec(
                conn,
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
                """,
            )
            _exec(
                conn,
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
                """,
            )
            _exec(
                conn,
                """
                CREATE TABLE IF NOT EXISTS notifications (
                    id INTEGER PRIMARY KEY AUTOINCREMENT,
                    user_id INTEGER,
                    target_role TEXT,
                    report_id TEXT,
                    title TEXT NOT NULL,
                    body TEXT NOT NULL,
                    severity TEXT NOT NULL DEFAULT 'INFO',
                    is_read INTEGER NOT NULL DEFAULT 0,
                    created_at TEXT NOT NULL,
                    FOREIGN KEY(user_id) REFERENCES users(id) ON DELETE CASCADE
                )
                """,
            )
            _exec(
                conn,
                """
                CREATE TABLE IF NOT EXISTS device_tokens (
                    id INTEGER PRIMARY KEY AUTOINCREMENT,
                    user_id INTEGER NOT NULL,
                    token TEXT UNIQUE NOT NULL,
                    platform TEXT NOT NULL DEFAULT 'android',
                    updated_at TEXT NOT NULL,
                    FOREIGN KEY(user_id) REFERENCES users(id) ON DELETE CASCADE
                )
                """,
            )

            _ensure_sqlite_column(conn, "users", "imo_sicil_no", "TEXT")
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
                _ensure_sqlite_column(conn, "reports", col_name, col_def)

        # Backfill legacy role names & empty columns
        _exec(
            conn,
            "UPDATE users SET role = ? WHERE role = 'Arama Kurtarma'",
            (ROLE_AFAD,),
        )
        _exec(
            conn,
            "UPDATE reports SET ai_triage_code = triage_code WHERE ai_triage_code IS NULL OR ai_triage_code = ''",
        )
        _exec(
            conn,
            "UPDATE reports SET workflow_status = ? WHERE workflow_status IS NULL OR workflow_status = ''",
            (STATUS_PENDING_REVIEW,),
        )
        _exec(
            conn,
            "UPDATE reports SET photos_json = '[]' WHERE photos_json IS NULL OR photos_json = ''",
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
            existing = _exec(
                conn,
                "SELECT id FROM users WHERE email = ?",
                (normalized_email,),
            ).fetchone()
            if existing is None:
                _exec(
                    conn,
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


def _row_to_user_dict(raw_row: Any) -> dict[str, Any]:
    row = _row_dict(raw_row)
    return {
        "id": row["id"],
        "full_name": row["full_name"],
        "email": row["email"],
        "phone": row["phone"],
        "role": normalize_role(row["role"]),
        "imo_sicil_no": row.get("imo_sicil_no"),
        "created_at": row["created_at"],
    }


def _safe_json_loads(raw: str | None, fallback: Any) -> Any:
    if not raw:
        return fallback
    try:
        return json.loads(raw)
    except Exception:
        return fallback


def _row_to_report_dict(raw_row: Any) -> dict[str, Any]:
    row = _row_dict(raw_row)
    ai_code = row.get("ai_triage_code") or row["triage_code"]
    final_code = row.get("final_triage_code")
    effective_code = final_code or ai_code or row["triage_code"]
    workflow_status = row.get("workflow_status") or STATUS_PENDING_REVIEW
    return {
        "id": row["id"],
        "user_id": row.get("user_id"),
        "citizen_name": row.get("citizen_name"),
        "citizen_phone": row.get("citizen_phone"),
        "triage_code": effective_code,
        "ai_triage_code": ai_code,
        "final_triage_code": final_code,
        "workflow_status": workflow_status,
        "recommendation": row["recommendation"],
        "building_label": row.get("building_label"),
        "floor_count": row.get("floor_count"),
        "uavt_code": row.get("uavt_code"),
        "latitude": row.get("latitude"),
        "longitude": row.get("longitude"),
        "image_width": row.get("image_width"),
        "image_height": row.get("image_height"),
        "ai_detections": _safe_json_loads(row.get("ai_detections_json"), []),
        "photos": _safe_json_loads(row.get("photos_json"), []),
        "survey_summary": _safe_json_loads(row.get("survey_summary_json"), {}),
        "engineer_id": row.get("engineer_id"),
        "engineer_name": row.get("engineer_name"),
        "engineer_imo_no": row.get("engineer_imo_no"),
        "engineer_note": row.get("engineer_note"),
        "engineer_signature_mock": row.get("engineer_signature_mock"),
        "engineer_reviewed_at": row.get("engineer_reviewed_at"),
        "field_team_id": row.get("field_team_id"),
        "field_team_name": row.get("field_team_name"),
        "field_note": row.get("field_note"),
        "field_updated_at": row.get("field_updated_at"),
        "created_at": row["created_at"],
    }


def _row_to_notification_dict(raw_row: Any) -> dict[str, Any]:
    row = _row_dict(raw_row)
    return {
        "id": row["id"],
        "user_id": row.get("user_id"),
        "target_role": row.get("target_role"),
        "report_id": row.get("report_id"),
        "title": row["title"],
        "body": row["body"],
        "severity": row.get("severity") or "INFO",
        "is_read": bool(row.get("is_read")),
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
            if _is_postgres():
                row = _exec(
                    conn,
                    """
                    INSERT INTO users (
                        full_name, email, phone, role, imo_sicil_no,
                        password_hash, created_at
                    )
                    VALUES (?, ?, ?, ?, ?, ?, ?)
                    RETURNING *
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
                ).fetchone()
                conn.commit()
                return _row_to_user_dict(row) if row else None

            cursor = _exec(
                conn,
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
        except Exception:
            if _is_postgres():
                conn.rollback()
            return None

        row = _exec(
            conn,
            "SELECT * FROM users WHERE id = ?",
            (user_id,),
        ).fetchone()
        return _row_to_user_dict(row) if row else None


def authenticate_user(email: str, password: str) -> dict[str, Any] | None:
    normalized_email = email.strip().lower()
    with _connect() as conn:
        row = _exec(
            conn,
            "SELECT * FROM users WHERE email = ?",
            (normalized_email,),
        ).fetchone()
        if not row:
            return None
        row_d = _row_dict(row)
        if not verify_password(password, row_d["password_hash"]):
            return None
        return _row_to_user_dict(row)


def get_user_by_id(user_id: int) -> dict[str, Any] | None:
    with _connect() as conn:
        row = _exec(
            conn,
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
    is_new = False

    with _connect() as conn:
        existing_raw = _exec(
            conn,
            "SELECT * FROM reports WHERE id = ?",
            (report_id,),
        ).fetchone()

        if existing_raw:
            existing = _row_dict(existing_raw)
            existing_status = existing.get("workflow_status") or STATUS_PENDING_REVIEW
            if existing_status != STATUS_PENDING_REVIEW:
                workflow_status = existing_status
                final_code = existing.get("final_triage_code") or final_code
                effective_code = final_code or existing.get("ai_triage_code") or raw_ai_code
            ai_code_to_store = existing.get("ai_triage_code") or raw_ai_code
            _exec(
                conn,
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
            is_new = True
            _exec(
                conn,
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
        "is_new": is_new,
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
        rows = _exec(
            conn,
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
            rows = _exec(
                conn,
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
                """,
            ).fetchall()
        elif role == ROLE_AFAD:
            placeholders = ",".join("?" for _ in AFAD_VISIBLE_STATUSES)
            rows = _exec(
                conn,
                f"""
                SELECT * FROM reports
                WHERE workflow_status IN ({placeholders})
                ORDER BY {_priority_order_sql()}
                """,
                AFAD_VISIBLE_STATUSES,
            ).fetchall()
        else:
            rows = _exec(
                conn,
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
        row = _exec(
            conn,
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
        existing_raw = _exec(
            conn,
            "SELECT * FROM reports WHERE id = ?",
            (report_id,),
        ).fetchone()
        if existing_raw is None:
            return None
        existing = _row_dict(existing_raw)

        ai_code = existing.get("ai_triage_code") or existing["triage_code"]
        _exec(
            conn,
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
        updated = _exec(
            conn,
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
        existing_raw = _exec(
            conn,
            "SELECT * FROM reports WHERE id = ?",
            (report_id,),
        ).fetchone()
        if existing_raw is None:
            return None
        existing = _row_dict(existing_raw)

        current_status = existing.get("workflow_status") or STATUS_PENDING_REVIEW
        if current_status == STATUS_PENDING_REVIEW:
            raise ValueError(
                "Mühendis onayı olmayan raporlar için saha durumu güncellenemez."
            )

        note_to_save = (
            field_note.strip()
            if field_note is not None
            else (existing.get("field_note") or "")
        )
        _exec(
            conn,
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
        updated = _exec(
            conn,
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
            cursor = _exec(
                conn,
                "DELETE FROM reports WHERE id = ?",
                (report_id,),
            )
        else:
            cursor = _exec(
                conn,
                "DELETE FROM reports WHERE id = ? AND user_id = ?",
                (report_id, user_id),
            )
        conn.commit()
        return cursor.rowcount > 0


# ---------------------------------------------------------------------------
# Notifications & Device FCM Tokens (v3.1)
# ---------------------------------------------------------------------------

def create_notification(
    title: str,
    body: str,
    severity: str = "INFO",
    user_id: int | None = None,
    target_role: str | None = None,
    report_id: str | None = None,
) -> dict[str, Any]:
    now_iso = datetime.now(timezone.utc).isoformat()
    norm_role = normalize_role(target_role) if target_role else None
    sev = (severity or "INFO").strip().upper()

    with _connect() as conn:
        if _is_postgres():
            row = _exec(
                conn,
                """
                INSERT INTO notifications (
                    user_id, target_role, report_id, title, body,
                    severity, is_read, created_at
                )
                VALUES (?, ?, ?, ?, ?, ?, 0, ?)
                RETURNING *
                """,
                (user_id, norm_role, report_id, title, body, sev, now_iso),
            ).fetchone()
            conn.commit()
            return _row_to_notification_dict(row)

        cursor = _exec(
            conn,
            """
            INSERT INTO notifications (
                user_id, target_role, report_id, title, body,
                severity, is_read, created_at
            )
            VALUES (?, ?, ?, ?, ?, ?, 0, ?)
            """,
            (user_id, norm_role, report_id, title, body, sev, now_iso),
        )
        conn.commit()
        row = _exec(
            conn,
            "SELECT * FROM notifications WHERE id = ?",
            (cursor.lastrowid,),
        ).fetchone()
        return _row_to_notification_dict(row)


def list_notifications_for_user(
    user: dict[str, Any],
    limit: int = 50,
) -> list[dict[str, Any]]:
    role = normalize_role(user.get("role"))
    with _connect() as conn:
        rows = _exec(
            conn,
            """
            SELECT * FROM notifications
            WHERE user_id = ? OR target_role = ?
            ORDER BY created_at DESC, id DESC
            LIMIT ?
            """,
            (user["id"], role, limit),
        ).fetchall()
    return [_row_to_notification_dict(r) for r in rows]


def mark_notification_read(notif_id: int, user: dict[str, Any]) -> bool:
    role = normalize_role(user.get("role"))
    with _connect() as conn:
        cursor = _exec(
            conn,
            """
            UPDATE notifications SET is_read = 1
            WHERE id = ? AND (user_id = ? OR target_role = ?)
            """,
            (notif_id, user["id"], role),
        )
        conn.commit()
        return cursor.rowcount > 0


def mark_all_notifications_read(user: dict[str, Any]) -> int:
    role = normalize_role(user.get("role"))
    with _connect() as conn:
        cursor = _exec(
            conn,
            """
            UPDATE notifications SET is_read = 1
            WHERE is_read = 0 AND (user_id = ? OR target_role = ?)
            """,
            (user["id"], role),
        )
        conn.commit()
        return cursor.rowcount


def save_device_token(
    user_id: int,
    token: str,
    platform: str = "android",
) -> None:
    cleaned = token.strip()
    if not cleaned:
        return
    now_iso = datetime.now(timezone.utc).isoformat()
    with _connect() as conn:
        _exec(
            conn,
            """
            INSERT INTO device_tokens (user_id, token, platform, updated_at)
            VALUES (?, ?, ?, ?)
            ON CONFLICT(token) DO UPDATE SET
                user_id = excluded.user_id,
                platform = excluded.platform,
                updated_at = excluded.updated_at
            """,
            (user_id, cleaned, platform.strip() or "android", now_iso),
        )
        conn.commit()


def get_device_tokens(
    user_id: int | None = None,
    role: str | None = None,
) -> list[str]:
    tokens: list[str] = []
    with _connect() as conn:
        if user_id is not None:
            rows = _exec(
                conn,
                "SELECT token FROM device_tokens WHERE user_id = ?",
                (user_id,),
            ).fetchall()
            tokens.extend(_row_dict(r)["token"] for r in rows)
        if role is not None:
            norm_role = normalize_role(role)
            rows = _exec(
                conn,
                """
                SELECT dt.token
                FROM device_tokens dt
                JOIN users u ON u.id = dt.user_id
                WHERE u.role = ?
                """,
                (norm_role,),
            ).fetchall()
            tokens.extend(_row_dict(r)["token"] for r in rows)
    return list(dict.fromkeys(tokens))
