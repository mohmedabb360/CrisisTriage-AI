import os
import time

# Yazılabilir dizinler
os.environ.setdefault("CRISIS_DB_PATH", "/tmp/crisistriage.db")
os.environ.setdefault("CRISIS_UPLOAD_DIR", "/tmp/uploads")
os.environ.setdefault("YOLO_CONFIG_DIR", "/tmp/Ultralytics")

import gradio as gr
import spaces

from main import MAX_PHOTOS_PER_REPORT, app as fastapi_app


@spaces.GPU
def _zerogpu_status() -> str:
    return "CrisisTriage-AI API Online (v3.0)"


with gr.Blocks(title="CrisisTriage-AI API") as demo:
    gr.Markdown(
        "# CrisisTriage-AI — Cloud Backend API (v3.0)\n"
        "FastAPI + YOLOv8 + SQLite (RBAC + Çoklu Fotoğraf + İş Akışı) servisi aktif. "
        "Mobil uygulama bu Space adresine bağlanabilir."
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

    # Tüm özel FastAPI uç noktalarını doğrudan Gradio'nun canlı FastAPI sunucusuna ekle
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
            "version": "3.0",
            "max_photos_per_report": MAX_PHOTOS_PER_REPORT,
        }

    while True:
        time.sleep(60)
