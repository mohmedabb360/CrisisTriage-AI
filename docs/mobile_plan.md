# CrisisTriage-AI — Mobile App Implementation Plan (Flutter)

## 1. Project Overview
- **App Name:** CrisisTriage-AI
- **Language:** All visible UI text must be in **Turkish**.
- **Framework:** Flutter (Material 3).
- **Backend Reference:** `../backend/main.py` (FastAPI + YOLOv8).

## 2. Visual Theme
- Background: `#F8FAFC`
- Primary Dark Text: `#0F172A`
- Primary Emergency Red: `#B91C1C`
- Status Colors:
  - Critical Red: `#DC2626`
  - Caution Amber: `#D97706`
  - Safe Green: `#16A34A`
- Style: Clean cards (`16px` border radius), clear icons, high-contrast typography.

## 3. Target Folder Structure (`mobile-app/lib/`)
- `main.dart` — App entry point, ThemeData, initial route.
- `theme/app_theme.dart` — Colors, typography, button & card styles.
- `models/triage_result.dart` — Data models for AI detections & saved reports.
- `services/api_service.dart` — Multipart POST request to FastAPI (`/analyze`).
- `services/local_storage_service.dart` — Save/load user session & inspection history locally (`shared_preferences`).
- `screens/login_screen.dart` — Giriş Yap.
- `screens/signup_screen.dart` — Kayıt Ol (with role selector: Vatandaş, İnşaat Mühendisi, Arama Kurtarma).
- `screens/home_screen.dart` — Main shell with BottomNavigationBar + Dashboard (Ana Sayfa).
- `screens/assessment_screen.dart` — Photo upload (Kamera/Galeri) + 4-question survey.
- `screens/result_screen.dart` — Triage banner (KIRMIZI/SARI/YEŞİL), YOLOv8 detections, recommendations, Save/Share.
- `screens/history_profile_screen.dart` — Profile summary + filterable list of past analyses.

## 4. Backend API Contract (`POST /analyze`)
- **Request (multipart/form-data):**
  - `image`: file
  - `door_jammed`, `rebar_visible`, `x_cracks`, `building_tilted`: `"true"` / `"false"`
- **Response (JSON):**
  - `triage_code`: `"RED"` | `"YELLOW"` | `"GREEN"`
  - `recommendation`: string
  - `ai_detections`: list of `{ "damage_type": string, "confidence": float }`

## 5. Step-by-Step Build Phases (Execute ONE phase at a time)
- **Phase 1:** Create `theme/app_theme.dart`, `models/triage_result.dart`, and `services/api_service.dart` (syncing cleanly with `backend/main.py`).
- **Phase 2:** Build `login_screen.dart` and `signup_screen.dart` matching Stitch designs + local session handling.
- **Phase 3:** Build `home_screen.dart` (Dashboard + Bottom Navigation).
- **Phase 4:** Build `assessment_screen.dart` connected to real `image_picker` and `api_service.dart`.
- **Phase 5:** Build `result_screen.dart` displaying live FastAPI/YOLOv8 response + saving report to history.
- **Phase 6:** Build `history_profile_screen.dart` with filtering (`Tümü`, `Kırmızı`, `Sarı`, `Yeşil`).
