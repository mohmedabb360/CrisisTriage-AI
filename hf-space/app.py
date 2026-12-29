import os
import time

# Yazılabilir geçici dizinler (DATABASE_URL ayarlıysa Supabase PostgreSQL kullanılır)
os.environ.setdefault("CRISIS_DB_PATH", "/tmp/crisistriage.db")
os.environ.setdefault("CRISIS_UPLOAD_DIR", "/tmp/uploads")
os.environ.setdefault("YOLO_CONFIG_DIR", "/tmp/Ultralytics")

import gradio as gr
import spaces

from main import (
    MAX_PHOTOS_PER_REPORT,
    _get_storage_mode,
    app as fastapi_app,
    get_db_engine_name,
)


@spaces.GPU
def _zerogpu_status() -> str:
    return (
        f"CrisisTriage-AI API Online (v3.1) | "
        f"DB: {get_db_engine_name()} | Storage: {_get_storage_mode()}"
    )


with gr.Blocks(title="CrisisTriage-AI API") as demo:
    gr.Markdown(
        "# CrisisTriage-AI — Cloud Backend API (v3.1)\n"
        "FastAPI + YOLOv8 + PostgreSQL/SQLite + Bildirimler (FCM) servisi aktif."
    )
    btn = gr.Button("Sunucu Durumunu Kontrol Et")
    out = gr.Textbox(label="Durum")
    btn.click(_zerogpu_status, outputs=out)


if __name__ == "__main__":
    gradio_app, _, _ = demo.launch(
        server_name="0.0.0.0",
        server_port=7860,
        ssr_mode=False,
        prevent_thread_lock=True,
    )

    api_paths = {
        "/analyze",
        "/auth/register",
        "/auth/login",
        "/auth/me",
        "/auth/demo-accounts",
        "/reports",
        "/reports/{report_id}",
        "/reports/{report_id}/engineer-review",
        "/reports/{report_id}/field-status",
        "/notifications",
        "/notifications/{notif_id}/read",
        "/notifications/read-all",
        "/notifications/fcm-token",
        "/uploads/{filename}",
    }
    for route in fastapi_app.routes:
        if getattr(route, "path", "") in api_paths:
            gradio_app.router.routes.insert(0, route)

    @gradio_app.get("/health")
    def health():
        return {
            "status": "online",
            "message": "CrisisTriage-AI Backend is running!",
            "version": "3.1",
            "max_photos_per_report": MAX_PHOTOS_PER_REPORT,
            "db_engine": get_db_engine_name(),
            "storage_mode": _get_storage_mode(),
        }

    while True:
        time.sleep(60)
