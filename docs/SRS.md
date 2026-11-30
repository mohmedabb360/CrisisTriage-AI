# Sistem Gereksinimleri ve Triyaj Karar Mantığı (SRS)

## 1. Sistem Mimarisi (Veri Akışı)
1. **Mobil Uygulama (Vatandaş):** Taşıyıcı kolon/kiriş fotoğrafı çeker + 4 soruluk hızlı anketi doldurur + GPS konumunu alır.
2. **Backend API (FastAPI):** Fotoğrafı ve anket verilerini alır, YOLO modeline gönderir.
3. **Yapay Zekâ Modeli (YOLOv8):** Görüntüdeki yapısal kusurları tespit eder (`kesme_catlagi`, `beton_dokulmesi`, `donati_burkulmasi`, `yuzeysel_catlak`).
4. **Karar Motoru (Hibrit Puanlama):** Görüntü analizi + anket cevaplarını birleştirerek ön triyaj kodunu üretir.
5. **Mühendis Onayı:** Rapor haritaya düşer; yetkili mühendis inceleyip kesin onay (E-İmza) verir.

## 2. Hibrit Triyaj Puanlama Kuralları (Ön Eleme)
* 🔴 **KIRMIZI KOD (Acil Tahliye):** Donatı bükülmesi/açığa çıkması tespit edilirse VEYA ağır kesme çatlağı + ankette "Evet" cevabı varsa.
* 🟡 **SARI KOD (Kısıtlı Kullanım / Uzman Beklenmeli):** Orta düzey çatlak veya kabuk dökülmesi varsa ancak taşıyıcı sistemde çökme/eğilme belirtisi yoksa.
* 🟢 **YEŞİL KOD (Güvenli / Yüzeysel Hasar):** Yalnızca sıva çatlağı tespit edilirse ve anket sorularının tamamı "Hayır" ise.

## 3. API Veri Sözleşmesi (JSON Formatı)
Mobil uygulamadan sunucuya gidecek örnek istek yapısı:
```json
{
  "building_uavt": "10492817",
  "latitude": 41.3887,
  "longitude": 33.7827,
  "survey": {
    "door_jammed": true,
    "rebar_visible": false,
    "x_cracks": true,
    "building_tilted": false
  }
}