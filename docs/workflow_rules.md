# CrisisTriage-AI — Workflow & Engineering Rules

> **For any AI assistant starting a new session:** Read this file along with `docs/mobile_plan.md`, `backend/main.py`, and `docs/designs/` before proposing or executing any work.

---

## 1. Core Project References
- **Architecture & Phase Plan:** `docs/mobile_plan.md`
- **Backend API Contract:** `backend/main.py` (FastAPI + YOLOv8)
- **UI Designs & Design System:** `docs/designs/` (`crisistriage_ai_tasar_m_sistemi.md` + HTML screens `1._giri_yap.html` to `6._ge_mi_analizler_ve_profil.html`)

---

## 2. Language Rules
- **Developer Communication:** Always communicate, plan, and explain code/concepts to the user in **clear, simple Arabic**.
- **App UI & Errors:** **100% of visible UI text, labels, buttons, and user-facing error messages inside the Flutter app must be in Turkish**.

---

## 3. Step-by-Step Execution & Learning Cadence
- **One Phase at a Time:** Follow `docs/mobile_plan.md` strictly phase by phase. **Never** move to the next phase until the user tests the current phase on their physical phone and confirms it works.
- **Plan Before Acting:** Before writing any code or running mutating terminal commands, present the implementation plan in Arabic and wait for explicit user approval.
- **Educational Wrap-Up:** After completing code for a phase, briefly explain in Arabic the new Flutter/Dart concepts introduced so the user learns along the way.

---

## 4. Git & GitHub Flow (Branch per Phase)
- **Branch per Phase:** Before starting any new phase, create a dedicated branch from an up-to-date `main`:
  - Phase 2: `feat/phase-2-auth`
  - Phase 3: `feat/phase-3-home`
  - Phase 4: `feat/phase-4-assessment`
  - Phase 5: `feat/phase-5-result`
  - Phase 6: `feat/phase-6-history`
- **Commit & Push:** After the user verifies the phase works on their phone:
  1. Commit using **Conventional Commits** (e.g., `feat(mobile): build login and signup screens with local session`).
  2. Push the branch to GitHub (`git push -u origin <branch>`).
  3. Guide the user to merge the branch into `main` (via PR on GitHub or `git merge`) before starting the next phase.
- **Ignore Hygiene:** Always verify `.gitignore` excludes `venv/`, `__pycache__/`, `build/`, `.dart_tool/`, `.gradle/`, `.idea/`, `local.properties`, and `*.iml` so no temporary or environment files are committed.

---

## 5. Phase 4 Physical-Device Backend Connection Reminder
When reaching **Phase 4** (live backend testing on a real Android phone over USB):
- Remind the user to run:
  ```powershell
  adb reverse tcp:8000 tcp:8000
  ```
- Remind the user to set the API base URL in `mobile-app/lib/services/api_service.dart` to `http://127.0.0.1:8000` (endpoint `http://127.0.0.1:8000/analyze`) to bypass Windows Firewall issues.

---

## 6. Phase Progress Tracker
- [x] **Phase 1:** Foundation (`app_theme.dart`, `triage_result.dart`, `api_service.dart`) — committed to `main`
- [x] **Phase 2:** Auth & Local Session (`local_storage_service.dart`, `login_screen.dart`, `signup_screen.dart`) — merged to `main`
- [x] **Phase 3:** Home Dashboard & Bottom Navigation (`home_screen.dart`) — merged to `main`
- [x] **Phase 4:** Assessment Screen (`assessment_screen.dart` + `image_picker` + `api_service.dart`) — merged to `main`
- [x] **Phase 5:** Result Screen (`result_screen.dart` + save to history) — merged to `main`
- [x] **Phase 6:** History & Profile Screen (`history_profile_screen.dart` + filtering) — merged to `main` (`v1.0.0`)

### v2.0 Enhancements Roadmap (One Branch per Phase)
- [x] **Phase 7 (`feat/phase-7-bbox-ai`):** Real YOLOv8 Bounding Boxes (backend normalized `bbox` + Flutter overlay in `ResultScreen`) — merged to `main`
- [x] **Phase 8 (`feat/phase-8-gps-share-pdf`):** Real GPS coordinates + Google Maps link + native share (`share_plus`) + PDF report export — merged to `main`
- [x] **Phase 9 (`feat/phase-9-ui-polish`):** Custom typography (`Red Hat Text` / `Instrument Sans` / `Red Hat Mono`), custom app icon, splash screen & UI polish — merged to `main`
- [x] **Phase 10 (`feat/phase-10-backend-auth-db`):** Real Auth & Database (FastAPI + SQLite + password hashing/JWT) — merged to `main`
- [x] **Phase 11 (`feat/phase-11-cloud-deploy`):** Cloud deployment package (Dockerfile + Hugging Face Spaces config) + in-app Server URL settings — merged to `main` (`v2.0.0`)

### v3.0 Multi-Role & Workflow Architecture (Phases 12–18)
- [x] **Phase 12 (`feat/phase-12-backend-v3-workflow`):** Backend v3.0 (SQLite migrations, RBAC, 3 demo accounts, multi-photo YOLOv8, 3-choice survey, state machine, HF Space routes) + backward-compatible Flutter models/services — merged to `main`
- [x] **Phase 13 (`feat/phase-13-auth-roles-quickfixes`):** Quick UI fixes (`Sarı Kod` stat card, `112 / AFAD`, clean card titles + workflow badges, filter chip spacing, `AFAD / Saha Ekibi` + `İMO Sicil No`), quick demo-login buttons, strict `RoleRouter` — merged to `main`
- [x] **Phase 14 (`feat/phase-14-citizen-assessment-v3`):** 3-section `Fotoğraf Çekim Rehberi`, dynamic multi-photo upload + compression, optional floor count & manual `UAVT`, 3-choice smart survey cards, updated `ResultScreen` — merged to `main`
- [x] **Phase 15 (`feat/phase-15-engineer-portal`):** Engineer-only portal (`Mühendis Paneli`, `Dosya İnceleme` with zoom/contrast/bboxes + final decision + mock `E-İmza`, confirmed tab, `Profil`) — merged to `main`
- [x] **Phase 16 (`feat/phase-16-afad-map-missions`):** AFAD-only portal (`Öncelik Haritası` via `flutter_map`, `Saha Görevleri`, `Görev Detayı` with directions/call/field status, `Profil`) — merged to `main`
- [x] **Phase 17 (`feat/phase-17-pdf-qr-offline-queue`):** Upgraded Turkish PDF with annotated photos, AI vs Engineer comparison, QR code (`qr_flutter`) + offline draft/queue (`connectivity_plus`) — merged to `main`
- [x] **Phase 18 (`feat/phase-18-cloud-release-v3`):** Cloud HF Space v3.0 upload guide, full verification, final `app-release.apk`, tag `v3.0.0` — merged to `main` (`v3.0.0`)

### v3.1 Branding, UX, Hybrid Edge AI, Persistent DB & Notifications (Phases 19–25)
- [x] **Phase 19 (`feat/phase-19-branding-theme-icons`):** New brand logo (`app_logo.png`), app icon (`app_icon.png` + `flutter_launcher_icons`), updated palette (`#1E293B`, `#DC2626`, `#64748B`, `#F8FAFC`), unified typography & spacing scale, PDF brand logo — merged to `main`
- [x] **Phase 20 (`feat/phase-20-ux-navigation-cleanup`):** Navigation UX (`Result → Ana Sayfa`, `PopScope` exit confirmation), direct `112 Acil Ara`, folded `UAVT`, hidden dev `Sunucu Ayarı`, `Yenile` cleanup, cloud thumbnail previews, concise copy — merged to `main`
- [x] **Phase 21 (`feat/phase-21-citizen-onboarding-guide`):** Comprehensive citizen guide (`Nasıl Çalışır?` with `Atla` & reopen button) + inline photo guidance — merged to `main`
- [x] **Phase 22 (`feat/phase-22-smart-map-center`):** Remove `Hatay` hardcode, smart map camera (`fitBounds` → GPS → Turkey overview) — merged to `main`
- [x] **Phase 23 (`feat/phase-23-hybrid-edge-yolov8`):** Hybrid Edge-Cloud YOLOv8 (`best.tflite` offline + server online) + Store-and-Forward sync queue + `Acil SMS Gönder` — merged to `main`
- [x] **Phase 24 (`feat/phase-24-persistent-supabase-db`):** Persistent Supabase PostgreSQL + Storage Bucket (with local SQLite fallback) — merged to `main`
- [x] **Phase 25 (`feat/phase-25-notifications-release`):** Real notifications for all 3 roles (`flutter_local_notifications` + Firebase `FCM` Option B), verification, final APK, tag `v3.1.0` — merged to `main` (`v3.1.0`)
