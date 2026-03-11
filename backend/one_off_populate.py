#!/usr/bin/env python3
"""
Tek Seferlik Halka Arz Doldurma (Son 20 Halka Arz)
===================================================
1. Firestore'daki tüm 'halka_arzlar' belgelerini siler.
2. Gemini AI'dan Türkiye'deki son 20 halka arzı alır.
3. Her halka arz için analiz yaptırır.
4. İşlem görenler için Yahoo Finance'ten (ilk günden bugüne, haftasonu hariç) kapanış fiyatlarını listeler.
5. Verileri Firestore'a yazar. Müşteri isteğine göre 'durum' ve 'sirket_aciklama' alanları CIKARILDI. 'bireysel_lot' ve 'bireysel_yuzde' Gemini'den eklenir.
"""

import json
import os
import re
import sys
import time
from datetime import datetime, timedelta

import requests
import yfinance as yf
from google.oauth2 import service_account
from google.auth.transport.requests import Request

# ─── Yapılandırma ─────────────────────────────────────────────────
FIREBASE_PROJECT_ID = os.environ.get("FIREBASE_PROJECT_ID", "")
FIREBASE_SA_KEY_JSON = os.environ.get("FIREBASE_SA_KEY_JSON", "")
GEMINI_API_KEY = os.environ.get("GEMINI_API_KEY", "")

FIRESTORE_COLLECTION = "halka_arzlar"
GEMINI_API_URL = "https://generativelanguage.googleapis.com/v1beta/models/gemini-2.0-flash:generateContent"

AY_MAP = {
    "ocak": 1, "şubat": 2, "mart": 3, "nisan": 4,
    "mayıs": 5, "haziran": 6, "temmuz": 7, "ağustos": 8,
    "eylül": 9, "ekim": 10, "kasım": 11, "aralık": 12,
}

if not FIREBASE_PROJECT_ID or not FIREBASE_SA_KEY_JSON or not GEMINI_API_KEY:
    print("[HATA] Ortam değişkenleri eksik! (FIREBASE_PROJECT_ID, FIREBASE_SA_KEY_JSON, GEMINI_API_KEY)")
    sys.exit(1)


# ═══════════════════════════════════════════════════════════════════
# FIREBASE AUTH & REST API
# ═══════════════════════════════════════════════════════════════════
def get_firestore_token():
    sa_info = json.loads(FIREBASE_SA_KEY_JSON)
    creds = service_account.Credentials.from_service_account_info(
        sa_info, scopes=["https://www.googleapis.com/auth/datastore"]
    )
    creds.refresh(Request())
    return creds.token

def _fs_url(path):
    return f"https://firestore.googleapis.com/v1/projects/{FIREBASE_PROJECT_ID}/databases/(default)/documents/{path}"

def _to_fv(val):
    if val is None: return {"nullValue": None}
    if isinstance(val, bool): return {"booleanValue": val}
    if isinstance(val, int): return {"integerValue": str(val)}
    if isinstance(val, float): return {"doubleValue": val}
    if isinstance(val, str): return {"stringValue": val}
    if isinstance(val, list): return {"arrayValue": {"values": [_to_fv(v) for v in val]}}
    if isinstance(val, dict): return {"mapValue": {"fields": {k: _to_fv(v) for k, v in val.items()}}}
    return {"stringValue": str(val)}

def fs_set(doc_path, data, token):
    body = {"fields": {k: _to_fv(v) for k, v in data.items()}}
    url = _fs_url(doc_path)
    r = requests.patch(url, json=body, headers={"Authorization": f"Bearer {token}", "Content-Type": "application/json"}, timeout=15)
    return r.status_code == 200

def fs_delete(doc_path, token):
    url = _fs_url(doc_path)
    r = requests.delete(url, headers={"Authorization": f"Bearer {token}"}, timeout=15)
    return r.status_code == 200


def clear_firestore():
    print("\n[1/4] Firestore temizleniyor...")
    token = get_firestore_token()
    
    # Belgeleri listele
    docs = []
    pt = None
    while True:
        r = requests.get(_fs_url(FIRESTORE_COLLECTION), params={"pageSize": 100, "pageToken": pt} if pt else {"pageSize": 100},
                         headers={"Authorization": f"Bearer {token}"})
        if r.status_code != 200: break
        res = r.json()
        for doc in res.get("documents", []):
            docs.append(doc["name"].split("/")[-1])
        pt = res.get("nextPageToken")
        if not pt: break
        
    print(f"  Silinecek belge sayısı: {len(docs)}")
    for doc_id in docs:
        fs_delete(f"{FIRESTORE_COLLECTION}/{doc_id}", token)
        print(f"    - Silindi: {doc_id}")
    print("  ✓ Temizleme tamamlandı.")


# ═══════════════════════════════════════════════════════════════════
# GEMINI AI
# ═══════════════════════════════════════════════════════════════════
def ask_gemini(prompt: str) -> str:
    delay = 6
    print(f"    (Gemini API'ye istek atılıyor, {delay} sn bekleniyor...)")
    time.sleep(delay)
    response = requests.post(f"{GEMINI_API_URL}?key={GEMINI_API_KEY}",
                             json={"contents": [{"parts": [{"text": prompt}]}]},
                             headers={"Content-Type": "application/json"}, timeout=60)
    if response.status_code == 200:
        res = response.json()
        if "candidates" in res and len(res["candidates"]) > 0:
            return res["candidates"][0]["content"]["parts"][0]["text"].strip()
    print(f"[HATA] Gemini API ({response.status_code}): {response.text[:200]}")
    return ""


def get_last_20_ipos():
    print("\n[2/4] Gemini'dan son 20 halka arz çekiliyor...")
    prompt = """
Türkiye'de Borsa İstanbul'da (BIST) yakın zamanda (2024 sonu - 2025 başı civarı) halka arz olmuş veya olacak olan 
EN SON 20 şirketin listesini ver. Eğer 20 tane bulamazsan bulabildiğin tüm güncel olanları ver.

Her şirket için şu bilgileri JSON formatında ver:
{
  "sirket_kodu": "BIST kodu (örn: EBEBK)",
  "sirket_adi": "Şirket adı",
  "halka_arz_tarihi": "DD.MM.YYYY veya DD-DD.MM.YYYY formatında",
  "borsaya_acilis_tarihi": "DD.MM.YYYY formatında (henüz açılmadıysa boş bırak)",
  "arz_fiyati": fiyat (sayı olarak düz double. Virgül değil nokta kullan, örn: 45.5),
  "kisi_basi_lot": "20 Lot vs",
  "toplam_lot": toplam dağıtılan lot sayısı (integer),
  "bireysel_lot": bireysele ayrılan lot sayısı (integer),
  "bireysel_yuzde": bireysele ayrılan oran yüzdesi (sadece sayı, örn: 70),
  "dagitim_sekli": "Eşit Dağıtım",
  "katilim_endeksine_uygun": true/false,
  "konsorsiyum_lideri": "Aracı kurum adı",
  "fon_kullanim_yerleri": "Fonun kullanım alanları (kısa)",
  "pazar": "Yıldız Pazar vb."
}

Dikkat: 'sirket_aciklama' veya 'durum' ekleme. Bireysel lot ve yüzdeleri kesinlikle tahmin et.
SADECE JSON ARRAY ([{}, {}...]) FORMATINDA YANIT VER.
"""
    raw = ask_gemini(prompt)
    if not raw: return []
    try:
        if "```" in raw:
            raw = re.sub(r"```json\s*", "", raw)
            raw = re.sub(r"```\s*$", "", raw)
        return json.loads(raw)
    except Exception as e:
        print(f"  [HATA] JSON Parse: {e}\n  Yanıt: {raw[:200]}")
        return []


def get_analysis(sirket_adi):
    prompt = f"{sirket_adi} şirketi halka arz oluyor. Yatırımcı için 100 kelimelik kısa analiz yap. Başlık koyma."
    return ask_gemini(prompt)


# ═══════════════════════════════════════════════════════════════════
# YARDIMCILAR
# ═══════════════════════════════════════════════════════════════════
def kategorize_ipo(halka_arz_tarihi, borsaya_acilis):
    today = datetime.now()
    if borsaya_acilis:
        try:
            if datetime.strptime(borsaya_acilis, "%d.%m.%Y").date() <= today.date():
                return "islem"
        except: pass
    if halka_arz_tarihi:
        try:
            # DD-DD.MM.YYYY ise son günü al
            part = halka_arz_tarihi.split("-")[-1].strip()
            if datetime.strptime(part, "%d.%m.%Y").date() <= today.date():
                return "arz"
        except: pass
    return "taslak"


def parse_islem_date(s):
    if not s: return None
    try:
        return datetime.strptime(s.strip(), "%d.%m.%Y")
    except: return None


def fetch_historical_prices(kod, start_date):
    """Borsaya açılış tarihinden bugüne kadar olan kapanış fiyatlarını (hafta sonu hariç) liste olarak getirir"""
    try:
        tk = yf.Ticker(f"{kod}.IS")
        # Start date'i bir gün geriye al ki o günü de dahil etsin
        real_start = start_date - timedelta(days=2) 
        hist = tk.history(start=real_start.strftime("%Y-%m-%d"),
                          end=(datetime.now() + timedelta(days=1)).strftime("%Y-%m-%d"))
        
        if hist.empty:
            return []
            
        prices = []
        for date, row in hist.iterrows():
            # Hafta sonu değilse ekle
            if date.weekday() < 5:
                # Sadece işleme başlama tarihinden sonraki veya aynı gün verilerini al
                if date.date() >= start_date.date():
                    prices.append({
                        "tarih": date.strftime("%Y-%m-%d"),
                        "fiyat": round(float(row["Close"]), 2)
                    })
                    
        return prices
    except Exception as e:
        print(f"      Hata ({kod}): {e}")
        return []


# ═══════════════════════════════════════════════════════════════════
# MAIN
# ═══════════════════════════════════════════════════════════════════
def main():
    print("=" * 60)
    print("  Tek Seferlik Halka Arz Backfill (Gemini + Yahoo Finance)")
    print("=" * 60)

    # 1. Sil
    clear_firestore()

    # 2. Getirelim
    ipos = get_last_20_ipos()
    print(f"  ✓ {len(ipos)} halka arz alındı.")

    # 3. İşleyelim ve yazalım
    print("\n[3/4] Analiz ve Fiyat Geçmişi İşleniyor...")
    token = get_firestore_token()
    bugun_iso = datetime.now().isoformat()

    for idx, ipo in enumerate(ipos):
        k = ipo.get("sirket_kodu", "").upper()
        if not k: continue
        a = ipo.get("sirket_adi", "")
        print(f"\n  [{idx+1}/{len(ipos)}] {a} ({k})")

        # İşleme başlanıp başlanmadığını anlamak için durumu bul
        durum = kategorize_ipo(ipo.get("halka_arz_tarihi", ""), ipo.get("borsaya_acilis_tarihi", ""))

        # Analiz al
        print("    Analiz yapılıyor...")
        analiz = get_analysis(a)
        time.sleep(1) # rate limit

        # Fiyatları ayarla
        fiyat_gecmisi = []
        son_fiyat = None

        if durum == "islem":
            islem_tarihi = parse_islem_date(ipo.get("borsaya_acilis_tarihi", ""))
            if islem_tarihi:
                print(f"    Geçmiş fiyatlar çekiliyor (Başlangıç: {islem_tarihi.strftime('%d.%m.%Y')})...")
                fiyat_gecmisi = fetch_historical_prices(k, islem_tarihi)
                if fiyat_gecmisi:
                    # En son tarihli fiyat
                    son_fiyat = fiyat_gecmisi[-1]["fiyat"]
                    print(f"    ✓ {len(fiyat_gecmisi)} günlük veri bulundu. Son fiyat: ₺{son_fiyat}")
                else:
                    print("    ✗ Fiyat geçmişi bulunamadı.")
            else:
                print("    ✗ Borsaya açılış tarihi parse edilemedi.")
        else:
            son_fiyat = "Borsaya açılmadı henüz"


        # Doküman oluştur - DURUM YOK, SIRKET_ACIKLAMA YOK
        doc = {
            "sirket_kodu": k,
            "sirket_adi": a,
            "durum": durum,
            "tarih": ipo.get("halka_arz_tarihi", ""),
            "arz_fiyati": float(ipo.get("arz_fiyati", 0) or 0),
            "toplam_lot": int(ipo.get("toplam_lot", 0) or 0),
            "dagitim_sekli": ipo.get("dagitim_sekli", ""),
            "konsorsiyum_lideri": ipo.get("konsorsiyum_lideri", ""),
            "katilim_endeksine_uygun": bool(ipo.get("katilim_endeksine_uygun", False)),
            "kisi_basi_lot": str(ipo.get("kisi_basi_lot", "")),
            "bireysel_lot": int(ipo.get("bireysel_lot", 0) or 0),
            "bireysel_yuzde": int(ipo.get("bireysel_yuzde", 0) or 0),
            "pazar": ipo.get("pazar", ""),
            "bist_ilk_islem_tarihi": ipo.get("borsaya_acilis_tarihi", ""),
            "fon_kullanim_yerleri": ipo.get("fon_kullanim_yerleri", ""),
            "yapay_zeka_yorumu": analiz,
            "guncelleme_zamani": bugun_iso,
            "son_fiyat": son_fiyat,
            "fiyat_gecmisi": fiyat_gecmisi # liste formatında [{"tarih": "2024-03-01", "fiyat": 15.4}, ...]
        }

        # Kaydet
        try:
            tok = get_firestore_token()
        except: pass
        if fs_set(f"{FIRESTORE_COLLECTION}/{k}", doc, tok):
            print(f"    ✓ Firestore'a kaydedildi.")
        else:
            print(f"    ✗ Firestore kaydı BAŞARISIZ!")

    print("\n[4/4] İşlem Tamamlandı!")
    print("=" * 60)

if __name__ == "__main__":
    main()
