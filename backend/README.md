# Halka Arz Backend Sistemi

Bu backend sistemi, Türkiye'deki halka arzları takip etmek, fiyat güncellemeleri yapmak ve kullanıcılara bildirim göndermek için tasarlanmıştır.

## 📁 Dosya Yapısı

### 1. `main_gemini.py` - Günlük Halka Arz Botu
**Çalışma Sıklığı:** Günde 1 kez (08:00 TR)

**Görevleri:**
- ✅ Gemini AI'dan son 1 haftadaki halka arz bilgilerini alır
- ✅ Halka arzları kategorize eder (Taslak / Arz / İşlem)
- ✅ Yeni halka arzlar için Gemini'dan analiz/yorum alır
- ✅ Firestore'a halka arz bilgilerini yazar
- ✅ İşlem gören hisseler için Yahoo Finance'ten fiyat çeker
- ✅ Günlük kapanış fiyatlarını Firestore'daki `fiyat_gecmisi`'ne ekler
- ✅ Realtime Database'e güncel fiyatları yazar
- ✅ Yeni halka arz veya durum değişikliği için FCM bildirimi gönderir

**Kullanım:**
```bash
python backend/main_gemini.py
```

**Gerekli Environment Variables:**
- `FIREBASE_PROJECT_ID`
- `FIREBASE_SA_KEY_JSON`
- `FIREBASE_RTDB_URL`
- `GEMINI_API_KEY`

---

### 2. `realtime_price_updater.py` - Gerçek Zamanlı Fiyat Güncelleyici
**Çalışma Sıklığı:** Her 5 dakikada bir (sürekli çalışır)

**Görevleri:**
- ✅ Firestore'dan işlem gören halka arzları alır
- ✅ Yahoo Finance'ten güncel fiyatları çeker
- ✅ Firebase Realtime Database'e yazar
- ✅ Tavan/taban kontrolü yapar (%9.9 eşik değeri)
- ✅ Tavan/taban durumunda FCM bildirimi gönderir

**Kullanım:**
```bash
python backend/realtime_price_updater.py
```

**Gerekli Environment Variables:**
- `FIREBASE_PROJECT_ID`
- `FIREBASE_SA_KEY_JSON`
- `FIREBASE_RTDB_URL`

---

## 🗄️ Veritabanı Yapısı

### Firestore (`halka_arzlar` koleksiyonu)
Her halka arz için bir doküman (document ID = BIST kodu):

```json
{
  "sirket_kodu": "ASELS",
  "sirket_adi": "Aselsan Elektronik Sanayi ve Ticaret A.Ş.",
  "durum": "islem",  // "taslak", "arz", veya "islem"
  "tarih": "01.03.2026",
  "arz_fiyati": 25.50,
  "toplam_lot": 1000000,
  "dagitim_sekli": "Eşit",
  "konsorsiyum_lideri": "İş Yatırım",
  "katilim_endeksine_uygun": false,
  "kisi_basi_lot": "100 lot",
  "bireysel_lot": 0,
  "bireysel_yuzde": 0,
  "sirket_aciklama": "Şirket açıklaması...",
  "pazar": "Yıldız Pazar",
  "bist_ilk_islem_tarihi": "10.03.2026",
  "fon_kullanim_yerleri": "Ar-Ge, yatırım...",
  "yapay_zeka_yorumu": "Gemini AI analizi...",
  "son_fiyat": 28.75,
  "fiyat_gecmisi": {
    "2026-03-10": 28.75,
    "2026-03-09": 27.50,
    "2026-03-08": 26.80
  },
  "guncelleme_zamani": "2026-03-10T08:00:00"
}
```

### Realtime Database
```json
{
  "prices": {
    "ASELS": 28.75,
    "THYAO": 350.25,
    "GARAN": 125.50
  },
  "notification_state": {
    "tavan_ASELS_2026-03-10": "2026-03-10T10:30:00",
    "taban_THYAO_2026-03-10": "2026-03-10T14:15:00"
  }
}
```

---

## 📱 Bildirim Sistemi

### Bildirim Tipleri:
1. **Yeni Halka Arz** (`yeni_arz`)
   - Gemini AI yeni bir halka arz bulduğunda
   
2. **Talep Toplama Başladı** (`durum_degisim`)
   - Halka arz durumu "taslak"tan "arz"a geçtiğinde
   
3. **Borsada İşlem Başladı** (`islem_basladi`)
   - Halka arz durumu "arz"dan "islem"e geçtiğinde
   
4. **Tavan Yaptı** (`tavan`)
   - Hisse fiyatı %9.9 veya üzeri arttığında
   
5. **Taban Yaptı** (`taban`)
   - Hisse fiyatı %9.9 veya üzeri düştüğünde

### FCM Topic:
Tüm bildirimler `halka_arz` topic'ine gönderilir.

---

## 🔧 Kurulum

### 1. Gerekli Paketleri Yükleyin:
```bash
cd backend
pip install -r requirements.txt
```

### 2. Environment Variables Ayarlayın:
```bash
export FIREBASE_PROJECT_ID="your-project-id"
export FIREBASE_SA_KEY_JSON='{"type":"service_account",...}'
export FIREBASE_RTDB_URL="https://your-project.firebaseio.com"
export GEMINI_API_KEY="your-gemini-api-key"
```

### 3. Scriptleri Çalıştırın:

**Günlük Bot (tek seferlik):**
```bash
python backend/main_gemini.py
```

**Realtime Updater (sürekli çalışır):**
```bash
python backend/realtime_price_updater.py
```

---

## 🚀 Production Deployment

### GitHub Actions ile Otomatik Çalıştırma:

**`.github/workflows/daily_ipo_update.yml`:**
```yaml
name: Daily IPO Update
on:
  schedule:
    - cron: '0 5 * * *'  # Her gün 08:00 TR (UTC+3)
  workflow_dispatch:

jobs:
  update:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v3
      - uses: actions/setup-python@v4
        with:
          python-version: '3.11'
      - run: pip install -r backend/requirements.txt
      - run: python backend/main_gemini.py
        env:
          FIREBASE_PROJECT_ID: ${{ secrets.FIREBASE_PROJECT_ID }}
          FIREBASE_SA_KEY_JSON: ${{ secrets.FIREBASE_SA_KEY_JSON }}
          FIREBASE_RTDB_URL: ${{ secrets.FIREBASE_RTDB_URL }}
          GEMINI_API_KEY: ${{ secrets.GEMINI_API_KEY }}
```

### Realtime Updater için Sunucu:
Realtime updater'ı sürekli çalışması gereken bir sunucuda (VPS, Cloud Run, vb.) çalıştırın:

```bash
# systemd service örneği
sudo nano /etc/systemd/system/halka-arz-realtime.service
```

```ini
[Unit]
Description=Halka Arz Realtime Price Updater
After=network.target

[Service]
Type=simple
User=your-user
WorkingDirectory=/path/to/halka_arz/backend
Environment="FIREBASE_PROJECT_ID=your-project-id"
Environment="FIREBASE_SA_KEY_JSON={...}"
Environment="FIREBASE_RTDB_URL=https://..."
ExecStart=/usr/bin/python3 realtime_price_updater.py
Restart=always

[Install]
WantedBy=multi-user.target
```

```bash
sudo systemctl enable halka-arz-realtime
sudo systemctl start halka-arz-realtime
```

---

## 📊 Flutter App Entegrasyonu

### Firestore Veri Çekme:
```dart
// İlk yüklemede tüm halka arzları çek
final ipos = await FirebaseFirestore.instance
    .collection('halka_arzlar')
    .get();

// Sonraki günlerde sadece güncellenen verileri çek
final lastUpdate = await Hive.box('cache').get('last_update');
if (lastUpdate != null) {
  final today = DateTime.now();
  final lastUpdateDate = DateTime.parse(lastUpdate);
  
  if (today.difference(lastUpdateDate).inDays >= 1) {
    // Sadece işlem gören hisselerin fiyatlarını güncelle
    final tradingIpos = await FirebaseFirestore.instance
        .collection('halka_arzlar')
        .where('durum', isEqualTo: 'islem')
        .get();
  }
}
```

### Realtime Database Veri Çekme:
```dart
// 3 dakikadan fazla durulursa veya yenile tuşuna basılırsa
if (shouldRefresh) {
  final prices = await RealtimePriceService.fetchAll(forceRefresh: true);
}
```

---

## 🐛 Hata Ayıklama

### Logları Kontrol Edin:
```bash
# Günlük bot
python backend/main_gemini.py 2>&1 | tee daily_log.txt

# Realtime updater
python backend/realtime_price_updater.py 2>&1 | tee realtime_log.txt
```

### Gemini API Test:
```bash
curl -X POST "https://generativelanguage.googleapis.com/v1beta/models/gemini-pro:generateContent?key=YOUR_API_KEY" \
  -H 'Content-Type: application/json' \
  -d '{"contents":[{"parts":[{"text":"Test"}]}]}'
```

### Firebase Test:
```bash
# Firestore
curl "https://firestore.googleapis.com/v1/projects/YOUR_PROJECT/databases/(default)/documents/halka_arzlar"

# Realtime Database
curl "https://YOUR_PROJECT.firebaseio.com/prices.json"
```

---

## 📝 Notlar

- **Gemini API Limitleri:** Ücretsiz tier'da dakikada 60 istek limiti var
- **Yahoo Finance:** Çok sık istek atarsanız rate limit yiyebilirsiniz
- **Firebase Realtime Database:** Eş zamanlı bağlantı sayısı sınırlıdır (Spark plan: 100)
- **FCM:** Günlük bildirim limiti yoktur, ancak topic başına 1000 cihaz limiti vardır

---

## 🔐 Güvenlik

- Service account key'lerini **asla** git'e commit etmeyin
- Environment variables kullanın
- Firebase Security Rules'ı doğru yapılandırın:
  - Firestore: Okuma herkese açık, yazma sadece admin
  - Realtime Database: Okuma herkese açık, yazma sadece admin

---

## 📞 Destek

Sorularınız için issue açabilirsiniz.
