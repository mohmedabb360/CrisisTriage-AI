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
                triage_code TEXT NOT NULL,
                recommendation TEXT NOT NULL,
                building_label TEXT,
                latitude REAL,
                longitude REAL,
                image_width INTEGER,
                image_height INTEGER,
                ai_detections_json TEXT NOT NULL,
                survey_summary_json TEXT NOT NULL,
                created_at TEXT NOT NULL,
                FOREIGN KEY(user_id) REFERENCES users(id) ON DELETE CASCADE
            )
            """
        )
        conn.commit()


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
        "role": role,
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
    return {
        "id": row["id"],
        "full_name": row["full_name"],
        "email": row["email"],
        "phone": row["phone"],
        "role": row["role"],
        "created_at": row["created_at"],
    }


def create_user(
    full_name: str,
    email: str,
    phone: str,
    role: str,
    password: str,
) -> dict[str, Any] | None:
    normalized_email = email.strip().lower()
    now_iso = datetime.now(timezone.utc).isoformat()
    pwd_hash = hash_password(password)

    with _connect() as conn:
        try:
            cursor = conn.execute(
                """
                INSERT INTO users (full_name, email, phone, role, password_hash, created_at)
                VALUES (?, ?, ?, ?, ?, ?)
                """,
                (
                    full_name.strip(),
                    normalized_email,
                    phone.strip(),
                    role.strip() or "İnşaat Mühendisi",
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


def upsert_report(report_data: dict[str, Any], user_id: int | None) -> dict[str, Any]:
    report_id = str(report_data["id"]).strip()
    detections_json = json.dumps(report_data.get("ai_detections", []))
    survey_json = json.dumps(report_data.get("survey_summary", {}))

    with _connect() as conn:
        conn.execute(
            """
            INSERT INTO reports (
                id, user_id, triage_code, recommendation, building_label,
                latitude, longitude, image_width, image_height,
                ai_detections_json, survey_summary_json, created_at
            )
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            ON CONFLICT(id) DO UPDATE SET
                user_id = COALESCE(excluded.user_id, reports.user_id),
                triage_code = excluded.triage_code,
                recommendation = excluded.recommendation,
                building_label = excluded.building_label,
                latitude = excluded.latitude,
                longitude = excluded.longitude,
                image_width = excluded.image_width,
                image_height = excluded.image_height,
                ai_detections_json = excluded.ai_detections_json,
                survey_summary_json = excluded.survey_summary_json,
                created_at = excluded.created_at
            """,
            (
                report_id,
                user_id,
                str(report_data["triage_code"]).upper(),
                str(report_data["recommendation"]),
                report_data.get("building_label"),
                report_data.get("latitude"),
                report_data.get("longitude"),
                report_data.get("image_width"),
                report_data.get("image_height"),
                detections_json,
                survey_json,
                str(report_data["created_at"]),
            ),
        )
        conn.commit()
    return {"status": "saved", "id": report_id}


def list_reports(user_id: int) -> list[dict[str, Any]]:
    with _connect() as conn:
        rows = conn.execute(
            """
            SELECT * FROM reports
            WHERE user_id = ?
            ORDER BY created_at DESC
            """,
            (user_id,),
        ).fetchall()

    results: list[dict[str, Any]] = []
    for row in rows:
        results.append(
            {
                "id": row["id"],
                "triage_code": row["triage_code"],
                "recommendation": row["recommendation"],
                "building_label": row["building_label"],
                "latitude": row["latitude"],
                "longitude": row["longitude"],
                "image_width": row["image_width"],
                "image_height": row["image_height"],
                "ai_detections": json.loads(row["ai_detections_json"]),
                "survey_summary": json.loads(row["survey_summary_json"]),
                "created_at": row["created_at"],
            }
        )
    return results


def delete_report(report_id: str, user_id: int) -> bool:
    with _connect() as conn:
        cursor = conn.execute(
            "DELETE FROM reports WHERE id = ? AND user_id = ?",
            (report_id, user_id),
        )
        conn.commit()
        return cursor.rowcount > 0
