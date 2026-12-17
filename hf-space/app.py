import os

# Yazılabilir dizinler ve SSR çakışmasını önleme
os.environ["GRADIO_SSR_MODE"] = "false"
os.environ.setdefault("CRISIS_DB_PATH", "/tmp/crisistriage.db")
os.environ.setdefault("YOLO_CONFIG_DIR", "/tmp/Ultralytics")

import spaces
import uvicorn

from main import app


@spaces.GPU
def _zerogpu_ready() -> str:
    return "ok"


if __name__ == "__main__":
    port = int(os.environ.get("PORT", "7860"))
    uvicorn.run(app, host="0.0.0.0", port=port)
