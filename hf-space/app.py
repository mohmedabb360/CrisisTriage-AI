import os

# Envanter/ömürlük dizinler için yazılabilir yollar (Hugging Face Gradio Space uyumu)
os.environ.setdefault("CRISIS_DB_PATH", "/tmp/crisistriage.db")
os.environ.setdefault("YOLO_CONFIG_DIR", "/tmp/Ultralytics")

import gradio as gr
import uvicorn

from main import app as fastapi_app


def _space_status() -> str:
    return "CrisisTriage-AI FastAPI + YOLOv8 API is online and ready!"


status_ui = gr.Interface(
    fn=_space_status,
    inputs=None,
    outputs=gr.Textbox(label="API Durumu"),
    title="CrisisTriage-AI Cloud API",
    description=(
        "FastAPI + YOLOv8 backend çalışıyor. "
        "Mobil uygulamadan doğrudan bu Space adresine bağlanabilirsiniz."
    ),
)

# Gradio arayüzünü /ui altına bağlayıp ana FastAPI uç noktalarını (/, /analyze, /auth/*, /reports) koruyoruz
app = gr.mount_gradio_app(fastapi_app, status_ui, path="/ui")

if __name__ == "__main__":
    uvicorn.run(app, host="0.0.0.0", port=7860)
