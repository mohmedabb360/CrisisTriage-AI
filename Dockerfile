FROM python:3.11-slim

WORKDIR /app

# OpenCV ve Ultralytics sistem bağımlılıkları
RUN apt-get update && apt-get install -y --no-install-recommends \
    libgl1 \
    libglib2.0-0 \
    && rm -rf /var/lib/apt/lists/*

# CPU uyumlu PyTorch + FastAPI bağımlılıkları (ücretsiz bulut sunucuları için hızlı kurulum)
COPY backend/requirements.txt /app/requirements.txt
RUN pip install --no-cache-dir torch torchvision --index-url https://download.pytorch.org/whl/cpu \
    && pip install --no-cache-dir -r /app/requirements.txt

# Backend kodunu ve eğitilmiş YOLOv8 modelini kopyala
COPY backend/main.py backend/database.py /app/
COPY ai-model/best.pt /app/ai-model/best.pt

# Kalıcı SQLite veritabanı ve Ultralytics önbelleği için yazılabilir dizin
RUN mkdir -p /data /tmp/Ultralytics && chmod -R 777 /data /tmp/Ultralytics

ENV MODEL_PATH=/app/ai-model/best.pt
ENV CRISIS_DB_PATH=/data/crisistriage.db
ENV YOLO_CONFIG_DIR=/tmp/Ultralytics

EXPOSE 7860

CMD ["uvicorn", "main:app", "--host", "0.0.0.0", "--port", "7860"]
