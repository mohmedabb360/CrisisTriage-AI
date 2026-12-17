import os

# Envanter/ömürlük dizinler için yazılabilir yollar ve SSR çakışmasını önleme
os.environ["GRADIO_SSR_MODE"] = "false"
os.environ.setdefault("CRISIS_DB_PATH", "/tmp/crisistriage.db")
os.environ.setdefault("YOLO_CONFIG_DIR", "/tmp/Ultralytics")

import uvicorn

from main import app

if __name__ == "__main__":
    port = int(os.environ.get("PORT", "7860"))
    uvicorn.run(app, host="0.0.0.0", port=port)
