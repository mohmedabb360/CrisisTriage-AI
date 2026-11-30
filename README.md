# 🏗️ CrisisTriage-AI (BinaTriyaj)
**Kriz ve Afet Bölgelerinde Yapay Zekâ Tabanlı Hızlı Bina Güvenlik ve Hasar Triyaj Sistemi**

## 📌 Proje Özeti
Deprem, savaş ve afet gibi kriz durumlarında inşaat mühendislerinin her binaya anında ulaşması mümkün değildir. Bu proje, vatandaşların telefon kamerasıyla binalardaki kritik hasarları (kolon çatlağı, beton dökülmesi, donatı bükülmesi) fotoğraflayıp yapay zekâ destekli hızlı bir **ön eleme (triyaj)** almasını ve verilerin onay için ilgili mühendislere iletilmesini sağlar.

## 📂 Proje Mimarisi (Monorepo)
* `docs/` — Proje dokümantasyonu, ihtiyaç analizi ve arayüz prototipleri.
* `ai-model/` — Görüntü işleme (YOLO) eğitim dosyaları ve veri seti testleri.
* `backend/` — Mobil uygulama ile yapay zekâ modelini bağlayan API servisi (FastAPI).
* `mobile-app/` — Vatandaşlar için geliştirilen Android mobil uygulaması.

## 🛠️ Planlanan Teknolojiler
* **Yapay Zekâ:** Python, YOLOv8, PEER Hub ImageNet & Roboflow Veri Setleri
* **Backend:** FastAPI, Firebase / Firestore
* **Mobil:** Android (Java/XML), Google Maps API