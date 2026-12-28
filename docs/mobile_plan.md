# CrisisTriage-AI — Mobile App & Backend Implementation Plan (v3.0)

## 1. Project Overview
- **App Name:** CrisisTriage-AI
- **Language:** All visible UI text and user-facing API messages must be in **Turkish**.
- **Framework:** Flutter (Material 3) + FastAPI + YOLOv8 + SQLite.
- **Backend Reference:** `../backend/main.py` & `../backend/database.py` (Cloud Space: `https://alsulibi-crisistriage-ai-api.hf.space`).

## 2. Visual Theme
- Background: `#F8FAFC`
- Primary Dark Text: `#0F172A`
- Primary Emergency Red: `#B91C1C`
- Status Colors:
  - Critical Red: `#DC2626`
  - Caution Amber: `#D97706`
  - Safe Green: `#16A34A`
- Typography: `Red Hat Text`, `Instrument Sans`, `Red Hat Mono`.
- Style: Clean cards (`16px` border radius), clear icons, high-contrast typography.

## 3. Roles & Strict Role-Based UI (v3.0)
Canonical roles (legacy `Arama Kurtarma` maps automatically to `AFAD / Saha Ekibi`):
1. **`Vatandaş` (Citizen)**
   - Views: `Ana Sayfa` (4 stat cards including `Sarı Kod`, `112 / AFAD` quick button, recent reports with workflow status), multi-photo assessment with `Fotoğraf Çekim Rehberi` & 3-choice survey, `Taleplerim` (status tracking + engineer note + PDF/QR export), `Profil`.
2. **`İnşaat Mühendisi` (Structural Engineer)**
   - Requires **`İMO Sicil No`** at signup.
   - Views: `Mühendis Paneli` (`PENDING_REVIEW` reports sorted RED first), `Dosya İnceleme` (all photos + YOLOv8 bounding boxes + zoom/contrast tools + survey + final decision + technical note + mock `E-İmza` + `Onayla ve Öncelik Haritasına Ekle`), confirmed reports tab, `Profil`.
3. **`AFAD / Saha Ekibi` (Field Team)**
   - Views: `Öncelik Haritası` (`flutter_map` OpenStreetMap pins for `ENGINEER_CONFIRMED+` reports only), `Saha Görevleri` (sorted RED → YELLOW → distance), `Görev Detayı` (directions via `url_launcher`, call citizen, status update `Yola Çıkıldı` / `Yerinde İnceleme Tamamlandı` + field note), `Profil` (sync status & server settings).

## 4. Workflow State Machine (SQLite)
- `PENDING_REVIEW` — Visible to Citizen & Engineer only (strictly hidden from AFAD).
- `ENGINEER_CONFIRMED` — Engineer approved final code & note; visible on AFAD priority map & task list.
- `FIELD_IN_PROGRESS` — AFAD team en route (`Yola Çıkıldı`).
- `FIELD_COMPLETED` — On-site inspection completed with field note.
- **`ai_triage_code`** is always preserved alongside **`final_triage_code`** for AI-vs-Engineer evaluation.

## 5. Backend API Contract (v3.0)
- `GET /` & `GET /health` — Status, `version: "3.0"`, `max_photos_per_report`.
- `POST /auth/register` — Creates user (`imo_sicil_no` required for `İnşaat Mühendisi`).
- `POST /auth/login` — Email/password login returning HS256 JWT + user object.
- `GET /auth/me` — Current authenticated user profile.
- `GET /auth/demo-accounts` — 3 auto-seeded demo accounts for quick demo login.
- `POST /analyze` (multipart/form-data) — Supports both `images` (list, up to `MAX_PHOTOS_PER_REPORT = 15`) and legacy `image`; `photo_metadata` JSON; `floor_count`, `uavt_code`, `building_label`, `latitude`, `longitude`; 3-choice survey (`yes` / `no` / `unsure`, legacy `true` / `false` supported). Runs YOLOv8 (`device="cpu"`) per photo, compresses & saves photos to `UPLOAD_DIR`, applies **Worst-Case Aggregation** (`>= 2 unsure` → min `YELLOW`; critical `yes` → `RED`).
- `GET /uploads/{filename}` — Serves uploaded annotated-source images.
- `GET /reports` — RBAC-filtered report list (Citizen: own; Engineer: all; AFAD: `ENGINEER_CONFIRMED+` only).
- `POST /reports` — Saves/upserts a report (backward-compatible with v2.0 payloads).
- `DELETE /reports/{report_id}` — Deletes a report (owner or engineer).
- `PATCH /reports/{report_id}/engineer-review` — Engineer-only: sets `final_triage_code`, `engineer_note`, `engineer_signature_mock`, transitions to `ENGINEER_CONFIRMED`.
- `PATCH /reports/{report_id}/field-status` — AFAD-only: transitions `ENGINEER_CONFIRMED` → `FIELD_IN_PROGRESS` → `FIELD_COMPLETED` with `field_note`. Returns HTTP 400 on `PENDING_REVIEW`.

## 6. Build Phases Roadmap
### Completed (v1.0.0 & v2.0.0)
- **Phases 1–6 (`v1.0.0`):** Core theme/models/API, local Auth, Home dashboard, Assessment with `image_picker`, Result screen, History & Profile with filtering.
- **Phases 7–11 (`v2.0.0`):** Real YOLOv8 bounding boxes, GPS/share/PDF, typography/icon/splash polish, FastAPI SQLite/JWT auth, cloud deployment wrapper (`hf-space/`) + in-app `Sunucu Ayarı`.

### v3.0 Multi-Role & Workflow Architecture (Phases 12–18)
| Phase | Branch | Scope | Status |
| :--- | :--- | :--- | :--- |
| **Phase 12** | `feat/phase-12-backend-v3-workflow` | Backend v3.0 (SQLite migrations, RBAC, 3 demo accounts, multi-photo YOLOv8, 3-choice survey, state machine, HF Space routes) + backward-compatible Flutter models/services | **Done** |
| **Phase 13** | `feat/phase-13-auth-roles-quickfixes` | Quick UI fixes (`Sarı Kod` 4th stat card, `112 / AFAD`, clean titles + status badge, filter chip spacing, `AFAD / Saha Ekibi` + conditional `İMO Sicil No`), quick demo-login buttons, strict `RoleRouter` | **Done** |
| **Phase 14** | `feat/phase-14-citizen-assessment-v3` | 3-section `Fotoğraf Çekim Rehberi`, dynamic multi-photo upload (`+ Fotoğraf Ekle`, compression, >10 warning), optional floor count & manual `UAVT`, 3-choice smart survey cards, updated `ResultScreen` (disclaimer + `RED` warning + send to engineer) | **Done** |
| **Phase 15** | `feat/phase-15-engineer-portal` | Engineer-only portal (`Mühendis Paneli`, `Dosya İnceleme` with zoom/contrast/bboxes + final decision + `İMO Sicil No` + mock `E-İmza`, confirmed tab, `Profil`) | **Done** |
| **Phase 16** | `feat/phase-16-afad-map-missions` | AFAD-only portal (`Öncelik Haritası` via `flutter_map`, `Saha Görevleri`, `Görev Detayı` with `url_launcher` directions + citizen call + field status updates, `Profil`) | **Done** |
| **Phase 17** | `feat/phase-17-pdf-qr-offline-queue` | Upgraded Turkish PDF (annotated photos, 3-choice survey, AI vs Engineer comparison, QR code via `qr_flutter`) + offline draft/queue (`connectivity_plus`) | **Done** |
| **Phase 18** | `feat/phase-18-cloud-release-v3` | Upload v3.0 files to HF Space, end-to-end phone test across all 3 roles, build final `app-release.apk`, tag `v3.0.0` | Pending |
