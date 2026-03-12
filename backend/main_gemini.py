#!/usr/bin/env python3
"""
Halka Arz Bot — BeautifulSoup + Gemini AI + Yahoo Finance + Firebase
====================================================================
İki modda çalışır:

  --daily     Günde 1x (08:00 TR)
              1. halkarz.com sitesinden ilk 20 halka arzı kazır (BeautifulSoup)
              2. Yeni olanları tespit edip Gemini'den analiz alır
              3. Verileri Firestore'a yazar (AĞIR DOSYALAR ALT KOLEKSİYONA)
              4. FCM bildirimi atar

  --realtime  Her 5 dk, borsa saatlerinde (09:30–18:10 TR)
              1. Firestore'dan işlem gören hisseleri okur
              2. Yahoo Finance'ten anlık fiyat çeker
              3. Realtime Database'e yazar
              4. Tavan/taban kontrolü + FCM bildirim
"""

import argparse
import json
import os
import re
import random
import time
from datetime import datetime, timedelta, timezone
from typing import Optional, Dict, List

import requests
from bs4 import BeautifulSoup
from google.oauth2 import service_account
from google.auth.transport.requests import Request

# ─── Yapılandırma ─────────────────────────────────────────────────
FIREBASE_PROJECT_ID = os.environ.get("FIREBASE_PROJECT_ID", "")
FIREBASE_SA_KEY_JSON = os.environ.get("FIREBASE_SA_KEY_JSON", "")
FIREBASE_RTDB_URL = os.environ.get("FIREBASE_RTDB_URL", "")
GEMINI_API_KEY = os.environ.get("GEMINI_API_KEY", "")

FIRESTORE_COLLECTION = "halka_arzlar"
STATE_DOC_PATH = "meta/notification_state"
LAST_UPDATE_DOC = "meta/last_update"
FCM_V1_URL = "https://fcm.googleapis.com/v1/projects/{project_id}/messages:send"
GEMINI_API_URL = "https://generativelanguage.googleapis.com/v1beta/models/gemini-2.0-flash:generateContent"

SCRAPE_BASE_URL = "https://halkarz.com"
SCRAPE_HEADERS = {
    "User-Agent": "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/122.0.0.0 Safari/537.36",
    "Accept": "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8",
}

AY_MAP = {
    "ocak": 1, "şubat": 2, "mart": 3, "nisan": 4,
    "mayıs": 5, "haziran": 6, "temmuz": 7, "ağustos": 8,
    "eylül": 9, "ekim": 10, "kasım": 11, "aralık": 12,
}

# BIST tavan/taban kuralları
TAVAN_CARPANI = 1.10
TABAN_CARPANI = 0.90
TAVAN_ESIGI = 0.999
TABAN_ESIGI = 1.001

TR_TZ = timezone(timedelta(hours=3))
BORSA_ACILIS = (9, 30)
BORSA_KAPANIS = (18, 10)


# ═══════════════════════════════════════════════════════════════════
# SAAT KONTROLÜ
# ═══════════════════════════════════════════════════════════════════
def borsa_acik_mi() -> bool:
    now_tr = datetime.now(TR_TZ)
    if now_tr.weekday() >= 5:
        print(f"[BİLGİ] Hafta sonu ({now_tr.strftime('%A')}) — çıkılıyor.")
        return False
    saat = now_tr.hour * 60 + now_tr.minute
    acilis = BORSA_ACILIS[0] * 60 + BORSA_ACILIS[1]
    kapanis = BORSA_KAPANIS[0] * 60 + BORSA_KAPANIS[1]
    if saat < acilis or saat > kapanis:
        print(f"[BİLGİ] Borsa kapalı ({now_tr.strftime('%H:%M')} TR) — çıkılıyor.")
        return False
    return True


# ═══════════════════════════════════════════════════════════════════
# FIREBASE AUTH & REST API
# ═══════════════════════════════════════════════════════════════════
def _get_credentials(scopes):
    if not FIREBASE_SA_KEY_JSON: return None
    try:
        sa_info = json.loads(FIREBASE_SA_KEY_JSON)
        creds = service_account.Credentials.from_service_account_info(sa_info, scopes=scopes)
        creds.refresh(Request())
        return creds
    except: return None

def get_fcm_token(): return getattr(_get_credentials(["https://www.googleapis.com/auth/firebase.messaging"]), 'token', None)
def get_firestore_token(): return getattr(_get_credentials(["https://www.googleapis.com/auth/datastore"]), 'token', None)
def get_rtdb_token(): return getattr(_get_credentials(["https://www.googleapis.com/auth/firebase.database", "https://www.googleapis.com/auth/userinfo.email"]), 'token', None)

def _fs_url(path): return f"https://firestore.googleapis.com/v1/projects/{FIREBASE_PROJECT_ID}/databases/(default)/documents/{path}"

def _to_fv(val):
    if val is None: return {"nullValue": None}
    if isinstance(val, bool): return {"booleanValue": val}
    if isinstance(val, int): return {"integerValue": str(val)}
    if isinstance(val, float): return {"doubleValue": val}
    if isinstance(val, str): return {"stringValue": val}
    if isinstance(val, list): return {"arrayValue": {"values": [_to_fv(v) for v in val]}}
    if isinstance(val, dict): return {"mapValue": {"fields": {k: _to_fv(v) for k, v in val.items()}}}
    return {"stringValue": str(val)}

def _from_fv(fv):
    if "stringValue" in fv: return fv["stringValue"]
    if "integerValue" in fv: return int(fv["integerValue"])
    if "doubleValue" in fv: return fv["doubleValue"]
    if "booleanValue" in fv: return fv["booleanValue"]
    if "nullValue" in fv: return None
    if "arrayValue" in fv: return [_from_fv(v) for v in fv.get("arrayValue", {}).get("values", [])]
    if "mapValue" in fv: return {k: _from_fv(v) for k, v in fv.get("mapValue", {}).get("fields", {}).items()}
    return None

def fs_get(doc_path):
    token = get_firestore_token()
    if not token: return None
    try:
        r = requests.get(_fs_url(doc_path), headers={"Authorization": f"Bearer {token}"}, timeout=15)
        if r.status_code == 200: return {k: _from_fv(v) for k, v in r.json().get("fields", {}).items()}
        return {} if r.status_code == 404 else None
    except: return None

def fs_set(doc_path, data, merge=False):
    token = get_firestore_token()
    if not token: return False
    body = {"fields": {k: _to_fv(v) for k, v in data.items()}}
    try:
        if merge:
            fp = "&".join([f"updateMask.fieldPaths={k}" for k in data.keys()])
            r = requests.patch(f"{_fs_url(doc_path)}?{fp}", json=body, headers={"Authorization": f"Bearer {token}", "Content-Type": "application/json"}, timeout=15)
        else:
            r = requests.patch(_fs_url(doc_path), json=body, headers={"Authorization": f"Bearer {token}", "Content-Type": "application/json"}, timeout=15)
        return r.status_code == 200
    except: return False

def fs_collection(col):
    token = get_firestore_token()
    if not token: return []
    docs, pt = [], None
    try:
        while True:
            params = {"pageSize": 100}
            if pt: params["pageToken"] = pt
            r = requests.get(_fs_url(col), params=params, headers={"Authorization": f"Bearer {token}"}, timeout=30)
            if r.status_code != 200: break
            res = r.json()
            for doc in res.get("documents", []):
                p = {k: _from_fv(v) for k, v in doc.get("fields", {}).items()}
                p["_doc_id"] = doc["name"].split("/")[-1]
                docs.append(p)
            pt = res.get("nextPageToken")
            if not pt: break
        return docs
    except: return []

def fs_delete(doc_path):
    token = get_firestore_token()
    if not token: return False
    try:
        r = requests.delete(_fs_url(doc_path), headers={"Authorization": f"Bearer {token}"}, timeout=15)
        return r.status_code == 200
    except: return False


# ═══════════════════════════════════════════════════════════════════
# RTDB & FCM
# ═══════════════════════════════════════════════════════════════════
def rtdb_set(path: str, data) -> bool:
    token = get_rtdb_token()
    if not token or not FIREBASE_RTDB_URL: return False
    try:
        r = requests.put(f"{FIREBASE_RTDB_URL.rstrip('/')}/{path}.json", json=data, headers={"Authorization": f"Bearer {token}"}, timeout=10)
        return r.status_code == 200
    except: return False

def send_fcm(title, body, data=None):
    token = get_fcm_token()
    if not token or not FIREBASE_PROJECT_ID: return False
    msg = {"message": {"topic": "halka_arz", "notification": {"title": title, "body": body}, "android": {"priority": "high", "notification": {"sound": "default", "channel_id": "halka_arz_channel", "click_action": "FLUTTER_NOTIFICATION_CLICK"}}, "apns": {"payload": {"aps": {"sound": "default", "badge": 1}}}, "data": {k: str(v) for k, v in (data or {}).items()}}}
    try:
        r = requests.post(FCM_V1_URL.format(project_id=FIREBASE_PROJECT_ID), json=msg, headers={"Authorization": f"Bearer {token}", "Content-Type": "application/json; UTF-8"}, timeout=10)
        return r.status_code == 200
    except: return False


# ═══════════════════════════════════════════════════════════════════
# GEMINI AI (JSON FORMATLI ANALİZ)
# ═══════════════════════════════════════════════════════════════════
def get_ipo_analysis(sirket_adi: str, det: dict, status: str) -> dict:
    if not GEMINI_API_KEY: return {"yorum": "", "kisi_basi_lot": ""}
    aciklama = det.get("sirket_aciklama", "")
    fiyat = det.get("arz_fiyati", 0)
    lot = det.get("toplam_lot", 0)
    dagitim = det.get("dagitim_sekli", "Bilinmiyor")
    
    prompt = f"""
{sirket_adi} şirketi halka arz oluyor. 
- Arz Fiyatı: {fiyat} TL
- Toplam Lot: {lot}
- Durum: {'Borsada Islem Goruyor (Arz bitti)' if status == 'islem' else 'Henuz talep topluyor veya taslak'}

Şirket hakkında bilgi:
{aciklama[:1000]}

Lütfen JSON formatında bir analiz dön:
{{
  "yorum": "Şirketin sektörü, potansiyeli ve riskleri hakkında 50 kelimelik kısa ve öz bir finansal analiz",
  "kisi_basi_lot": "(Eğer durum borsada islem goruyorsa ve tahmini bir katılımcı sayısına göre dağıtılacak / dağıtılmış lot oranı varsa '10-15 Lot' gibi düz bir metin yaz. Yoksa veya taslaksa boş bir string bırak.)"
}}
Sadece JSON çıktısını (```json vs yazmadan) doğrudan ver.
"""
    try:
        response = requests.post(
            f"{GEMINI_API_URL}?key={GEMINI_API_KEY}",
            json={"contents": [{"parts": [{"text": prompt}]}]},
            headers={"Content-Type": "application/json"},
            timeout=20,
        )
        if response.status_code == 200:
            result = response.json()
            if "candidates" in result and len(result["candidates"]) > 0:
                txt = result["candidates"][0]["content"]["parts"][0]["text"].strip()
                txt = txt.replace("```json", "").replace("```", "").strip()
                return json.loads(txt)
    except: pass
    return {"yorum": "Analiz alınamadı.", "kisi_basi_lot": ""}


# ═══════════════════════════════════════════════════════════════════
# HALKARZ.COM KAZIMA (ROCK-SOLID SCRAPER)
# ═══════════════════════════════════════════════════════════════════
def safe_get(url, timeout=15):
    time.sleep(random.uniform(0.5, 1.2))
    try:
        r = requests.get(url, headers=SCRAPE_HEADERS, timeout=timeout)
        r.raise_for_status()
        return r
    except: return None

def clean_money(text):
    text = text.replace("TL", "").replace("₺", "").strip().split("/")[0].strip()
    text = text.replace(".", "").replace(",", ".")
    try: return float(text)
    except: return 0.0

def clean_lot(text):
    text = text.lower().replace("lot", "").replace(".", "").replace(",", "").strip()
    try: return int(text)
    except: return 0

def parse_date_range(date_str):
    if not date_str or "hazırlanıyor" in date_str.lower(): return None, None
    clean_str = re.sub(r"\(.*?\)", "", date_str).strip()
    year_m = re.search(r"(\d{4})", clean_str)
    year = int(year_m.group(1)) if year_m else datetime.now().year
    days = re.findall(r"\b(\d{1,2})\b", clean_str)
    months = [m for m in re.findall(r"([a-zA-ZğüşıöçĞÜŞİÖÇ]+)", clean_str.lower()) if m in AY_MAP]
    if not days or not months: return None, None
    try:
        start_dt = datetime(year, AY_MAP[months[0]], int(days[0]))
        end_dt = datetime(year, AY_MAP[months[-1]], int(days[-1]))
        return start_dt, end_dt
    except: return None, None

def fetch_detail(url):
    defaults = {"arz_fiyati": 0.0, "toplam_lot": 0, "dagitim_sekli": "Eşit", "konsorsiyum_lideri": "", "katilim_endeksine_uygun": False, "kisi_basi_lot": "", "pazar": "", "bist_ilk_islem_tarihi": "", "sirket_aciklama": "", "bireysel_lot": 0.0, "bireysel_yuzde": 0}
    resp = safe_get(url)
    if not resp: return defaults
    soup = BeautifulSoup(resp.text, "html.parser")
    d = dict(defaults)
    
    for tbl in soup.find_all("table"):
        for tr in tbl.find_all("tr"):
            txt = tr.get_text(" ", strip=True).lower()
            val = tr.get_text(" ", strip=True).split(":")[-1].strip() if ":" in tr.get_text() else ""
            if "halka arz fiyatı" in txt and val: d["arz_fiyati"] = clean_money(val)
            elif ("pay" in txt and "lot" in txt) and val: d["toplam_lot"] = clean_lot(val)
            elif "dağıtım" in txt and val: d["dagitim_sekli"] = "Oransal" if "oransal" in val.lower() else "Eşit"
            elif "aracı kurum" in txt and val: d["konsorsiyum_lideri"] = val
            elif "kişi başı" in txt and val: d["kisi_basi_lot"] = val
            elif "pazar" in txt and val: d["pazar"] = val
            elif "ilk işlem" in txt and val: d["bist_ilk_islem_tarihi"] = val
            
            # Halka Arz Sonuçları tablosu kontrolü
            tds = [td.get_text(" ", strip=True) for td in tr.find_all(["td", "th"])]
            if len(tds) >= 4 and "yurt içi bireysel" in tds[0].lower():
                try:
                    kisi_str = tds[1].replace(".", "").replace(",", "").strip()
                    lot_str = tds[2].replace(".", "").replace(",", "").strip()
                    oran_str = tds[3].replace("%", "").replace(",", ".").strip()
                    kisi = int(kisi_str) if kisi_str.isdigit() else 0
                    lot = int(lot_str) if lot_str.isdigit() else 0
                    oran = float(oran_str) if oran_str else 0.0
                    
                    if kisi > 0 and lot > 0:
                        d["bireysel_lot"] = round(lot / kisi, 2)
                    if oran > 0:
                        d["bireysel_yuzde"] = round(oran)
                except Exception as e:
                    print(f"Bireysel lot parse hatası: {e}")

    full_text = soup.get_text("\n", strip=True)
    
    # ── katilim_endeksine_uygun ──
    katilim = False
    for li in soup.find_all("li", class_="endks-m"):
        if "katılım" in li.get_text(strip=True).lower():
            katilim = True
            break
    if not katilim:
        fl = full_text.lower()
        if "katılım endeksi" in fl:
            idx = fl.find("katılım endeksi")
            w = fl[idx:idx+120]
            if "uygun değil" not in w and "uygun degil" not in w and "uygun" in w:
                katilim = True
    d["katilim_endeksine_uygun"] = katilim

    # ── fon_kullanim_yeri ──
    fon_items = []
    lines = full_text.split("\n")
    start_idx = None
    for i, line in enumerate(lines):
        clean = line.strip().lower()
        if clean in ("fonun kullanım yeri", "fon kullanım yeri"):
            start_idx = i
            break
    
    if start_idx is not None:
        for j in range(start_idx + 1, min(start_idx + 15, len(lines))):
            line = lines[j].strip()
            if line.startswith("*"): break
            if not line.startswith("-"): break
            
            # Lines look like: "- %25-40 Description text."
            m = re.match(r"^-\s+%([0-9][0-9,.\-]*)\s+(.*)", line)
            if m:
                pct_raw = m.group(1).replace(",", ".")
                desc = m.group(2).strip().rstrip(".")
                
                nums = re.findall(r"\d+(?:\.\d+)?", pct_raw)
                if nums:
                    parts = [float(n) for n in nums]
                    pct = int(sum(parts) / len(parts))
                else:
                    pct = 0
                    
                gorunen = "%" + m.group(1)
                fon_items.append({"yuzde": pct, "gorunen_yuzde": gorunen, "aciklama": desc})
    d["fon_kullanim_yeri"] = fon_items

    for h2 in soup.find_all("h2"):
        if h2.get_text(strip=True).startswith("(") or "A.Ş." in h2.get_text(strip=True):
            sib = h2.find_next_sibling("p")
            if sib: d["sirket_aciklama"] = sib.get_text(strip=True)[:800]
            break
            
    return d

def scrape_first_20():
    print("[1/5] halkarz.com kazınıyor (BeautifulSoup)...")
    resp = safe_get(SCRAPE_BASE_URL)
    if not resp: return []
    soup = BeautifulSoup(resp.text, "html.parser")
    arz_lists = soup.find_all("ul", class_="halka-arz-list")
    if not arz_lists: return []

    results = []
    # Genellikle tüm güncel halka arzlar (Taslak + Aktif) birinci listede toplanmıştır.
    items = arz_lists[0].find_all("li", recursive=False)

    for li in items[:20]:
        article = li.find("article", class_="index-list")
        if not article: continue
        h3 = article.find("h3", class_="il-halka-arz-sirket")
        if not h3: continue
        
        a_tag = h3.find("a")
        sirket_adi = a_tag.get_text(strip=True) if a_tag else h3.get_text(strip=True)
        bist_kod = article.find("span", class_="il-bist-kod")
        bist_kod = bist_kod.get_text(strip=True).upper() if bist_kod else re.sub(r"[^A-Z0-9]", "", sirket_adi.upper())[:10]
        
        tarih_span = article.find("span", class_="il-halka-arz-tarihi")
        tarih_str = ""
        if tarih_span:
            time_tag = tarih_span.find("time")
            tarih_str = time_tag.get("datetime", time_tag.get_text(strip=True)) if time_tag else tarih_span.get_text(strip=True)

        start_dt, end_dt = parse_date_range(tarih_str)
        detail_url = a_tag["href"] if a_tag and a_tag.get("href") else ""
        if detail_url and not detail_url.startswith("http"): detail_url = SCRAPE_BASE_URL + detail_url

        results.append({
            "sirket_kodu": bist_kod, "sirket_adi": sirket_adi,
            "tarih_str": tarih_str, "start_dt": start_dt, "end_dt": end_dt,
            "detail_url": detail_url,
        })
    print(f"  {len(results)} halka arz bulundu.")
    return results

def kategorize(start_dt, end_dt, bugun, bist_ilk_islem_tarihi=""):
    if not start_dt or not end_dt: return "taslak"
    bugun_d = bugun.date()
    if bugun_d < start_dt.date(): return "taslak"
    elif start_dt.date() <= bugun_d <= end_dt.date(): return "arz"
    else: return "islem"

# ═══════════════════════════════════════════════════════════════════
# YAHOO FINANCE
# ═══════════════════════════════════════════════════════════════════
def fetch_yahoo_prices(ticker_list: List[str]) -> Dict[str, float]:
    if not ticker_list: return {}
    try:
        import yfinance as yf
        prices = {}
        for kod in ticker_list:
            sym = f"{kod}.IS"
            try:
                tk = yf.Ticker(sym)
                hist = tk.history(period="5d")
                if not hist.empty:
                    prices[kod] = round(float(hist["Close"].iloc[-1]), 2)
                    print(f"    {kod} → ₺{prices[kod]}")
            except: pass
        return prices
    except ImportError: return {}

# ═══════════════════════════════════════════════════════════════════
# TAVAN / TABAN KONTROLÜ
# ═══════════════════════════════════════════════════════════════════
def check_tavan_taban(kod, adi, current_price, onceki_kapanis, state):
    if not onceki_kapanis or onceki_kapanis <= 0: return state
    tavan, taban = round(onceki_kapanis * TAVAN_CARPANI, 2), round(onceki_kapanis * TABAN_CARPANI, 2)
    new_state = "tavan" if current_price >= tavan * TAVAN_ESIGI else ("taban" if current_price <= taban * TABAN_ESIGI else "normal")
    prev_state = state.get(f"tt_{kod}", "normal")
    if new_state == prev_state: return state
    
    if new_state == "tavan" and prev_state != "tavan":
        if prev_state == "taban": send_fcm("📈 Taban Bozdu!", f"{adi} tabandan çıktı! ₺{taban} → ₺{current_price}", {"type": "taban_bozdu", "ticker": kod})
        send_fcm("🚀 Tavan Yaptı!", f"{adi} tavan yaptı! ₺{tavan} | ₺{current_price}", {"type": "tavan_yapti", "ticker": kod})
    elif prev_state == "tavan" and new_state != "tavan":
        send_fcm("⚠️ Tavan Bozdu!", f"{adi} tavan bozdu! ₺{tavan} → ₺{current_price}", {"type": "tavan_bozdu", "ticker": kod})
        if new_state == "taban": send_fcm("📉 Taban Yaptı!", f"{adi} tabana indi! ₺{taban} | ₺{current_price}", {"type": "taban_yapti", "ticker": kod})
    elif new_state == "taban" and prev_state != "taban":
        send_fcm("📉 Taban Yaptı!", f"{adi} tabana indi! ₺{taban} | ₺{current_price}", {"type": "taban_yapti", "ticker": kod})
    elif prev_state == "taban" and new_state == "normal":
        send_fcm("📈 Taban Bozdu!", f"{adi} tabandan çıktı! ₺{taban} → ₺{current_price}", {"type": "taban_bozdu", "ticker": kod})
    state[f"tt_{kod}"] = new_state
    return state

# ═══════════════════════════════════════════════════════════════════
# DAILY MOD (--daily)
# ═══════════════════════════════════════════════════════════════════
def run_daily():
    bugun = datetime.now()
    print("=" * 60)
    print(f"  Günlük Halka Arz Web Scraper Botu — {bugun.strftime('%Y-%m-%d %H:%M')}")
    print("=" * 60)

    raw_list = scrape_first_20()
    if not raw_list:
        print("[BİTTİ] Veri alınamadı.")
        return

    print("\n[2/5] Bildirim durumu okunuyor...")
    state = fs_get(STATE_DOC_PATH) or {}
    prev_docs = {d["_doc_id"]: d for d in fs_collection(FIRESTORE_COLLECTION)}

    print("\n[3/5] Kategorize ediliyor ve detaylar çekiliyor...")
    taslak_list, arz_list, islem_list = [], [], []

    for item in raw_list:
        kod = item["sirket_kodu"]
        adi = item["sirket_adi"]
        kat = kategorize(item["start_dt"], item["end_dt"], bugun)
        item["kategori"] = kat
        
        # Sadece yeniler için sayfaya git (Eski verileri tekrar fetchlemeyerek UI kurallarına uyar)
        if kod not in prev_docs:
            print(f"  > {adi} ({kod}) YENI Halka Arz, detay ve YZ çekiliyor...")
            det = fetch_detail(item["detail_url"])
            kat = kategorize(item["start_dt"], item["end_dt"], bugun, det.get("bist_ilk_islem_tarihi", ""))
            item["kategori"] = kat
            item["det"] = det
            print(f"    [YAPAY ZEKA] YZ Yorumu oluşturuluyor...")
            ai_data = get_ipo_analysis(adi, det, kat)
            item["yapay_zeka_yorumu"] = ai_data.get("yorum", "")
            if ai_data.get("kisi_basi_lot"):
                det["kisi_basi_lot"] = ai_data["kisi_basi_lot"]
        else:
            print(f"  > {adi} ({kod}) zaten kayitli, durum guncellemesi kontrolu...")
            item["det"] = {"arz_fiyati": prev_docs[kod].get("arz_fiyati", 0), "toplam_lot": prev_docs[kod].get("toplam_lot", 0), "dagitim_sekli": prev_docs[kod].get("dagitim_sekli", "Eşit"), "konsorsiyum_lideri": prev_docs[kod].get("konsorsiyum_lideri", ""), "katilim_endeksine_uygun": prev_docs[kod].get("katilim_endeksine_uygun", False), "kisi_basi_lot": prev_docs[kod].get("kisi_basi_lot", ""), "pazar": prev_docs[kod].get("pazar", ""), "bist_ilk_islem_tarihi": prev_docs[kod].get("bist_ilk_islem_tarihi", ""), "bireysel_lot": prev_docs[kod].get("bireysel_lot", 0.0), "bireysel_yuzde": prev_docs[kod].get("bireysel_yuzde", 0)}
            item["yapay_zeka_yorumu"] = prev_docs[kod].get("sirket_aciklama", "")
            # Yeniden durum tespiti
            kat = kategorize(item["start_dt"], item["end_dt"], bugun, item["det"].get("bist_ilk_islem_tarihi", ""))
            item["kategori"] = kat

        if kat == "taslak": taslak_list.append(item)
        elif kat == "arz": arz_list.append(item)
        else: islem_list.append(item)

    print("\n[4/5] Firestore'a yazılıyor... (UI ile esit sekilde)")

    def build_doc(item, extra=None):
        det = item["det"]
        doc = {
            "sirket_kodu": item["sirket_kodu"], "sirket_adi": item["sirket_adi"],
            "durum": item["kategori"], "tarih": item["tarih_str"],
            "arz_fiyati": det["arz_fiyati"], "toplam_lot": det["toplam_lot"],
            "dagitim_sekli": det["dagitim_sekli"], "konsorsiyum_lideri": det["konsorsiyum_lideri"],
            "katilim_endeksine_uygun": det["katilim_endeksine_uygun"], "kisi_basi_lot": det["kisi_basi_lot"],
            "pazar": det["pazar"], "bist_ilk_islem_tarihi": det["bist_ilk_islem_tarihi"],
            "sirket_aciklama": item.get("yapay_zeka_yorumu", ""), # Flutterdaki UI icin AI yorumu sirket_aciklamaya basilacak
            "bireysel_lot": det.get("bireysel_lot", 0.0),
            "bireysel_yuzde": det.get("bireysel_yuzde", 0),
            "iskonto_orani": 0, "fon_kullanim_yeri": det.get("fon_kullanim_yeri", []), "son_katilimci_sayilari": "",
            "guncelleme_zamani": bugun.isoformat()
        }
        if extra: doc.update(extra)
        return doc

    for item in taslak_list + arz_list:
        kod = item["sirket_kodu"]
        doc = build_doc(item)
        fs_set(f"{FIRESTORE_COLLECTION}/{kod}", doc, merge=True)

        if f"yeni_arz_{kod}" not in state:
            send_fcm("🆕 Yeni Halka Arz!", f"{item['sirket_adi']} — ₺{item['det']['arz_fiyati']}", {"type": "yeni_arz", "ticker": kod})
            state[f"yeni_arz_{kod}"] = bugun.isoformat()
        
        prev = prev_docs.get(kod, {})
        if prev.get("durum") and prev["durum"] != item["kategori"]:
            if item["kategori"] == "talep_topluyor": send_fcm("📢 Talep Toplama Başladı!", f"{item['sirket_adi']} halka arzı talep topluyor!", {"type": "durum_degisim", "ticker": kod})
            state[f"durum_{kod}_{item['kategori']}"] = bugun.isoformat()

    if islem_list:
        print(f"\n  İşlem gören {len(islem_list)} hisse güncelleniyor...")
        fiyatlar = fetch_yahoo_prices([i["sirket_kodu"] for i in islem_list])
        for item in islem_list:
            kod = item["sirket_kodu"]
            fiyat = fiyatlar.get(kod)

            fiyat_gecmisi = prev_docs.get(kod, {}).get("fiyat_gecmisi", {})
            if not isinstance(fiyat_gecmisi, dict): fiyat_gecmisi = {}

            extra = {}
            if fiyat:
                bugun_key = bugun.strftime("%Y-%m-%d")
                fiyat_gecmisi[bugun_key] = fiyat
                extra["son_fiyat"] = fiyat
            else:
                extra["son_fiyat"] = prev_docs.get(kod, {}).get("son_fiyat", "Borsaya açılmadı henüz")

            extra["fiyat_gecmisi"] = fiyat_gecmisi
            doc = build_doc(item, extra)
            fs_set(f"{FIRESTORE_COLLECTION}/{kod}", doc, merge=True)

            prev = prev_docs.get(kod, {})
            if prev.get("durum") and prev["durum"] != "islem_goruyor":
                dkey = f"durum_{kod}_islem"
                if dkey not in state:
                    send_fcm("🔔 Borsada İşlem Başladı!", f"{item['sirket_adi']} artık borsada işlem görüyor!", {"type": "islem_basladi", "ticker": kod})
                    state[dkey] = bugun.isoformat()

    print(f"\n[5/5] Bildirim durumu kaydediliyor...")
    fs_set(LAST_UPDATE_DOC, {"daily_updated_at": bugun.isoformat()}, merge=False)
    
    cutoff = bugun - timedelta(days=7)
    def clean_val(v):
        try: return datetime.fromisoformat(str(v)) > cutoff
        except: return True
        
    cleaned = {k: v for k, v in state.items() if clean_val(v)}
    fs_set(STATE_DOC_PATH, cleaned, merge=False)

    print("\n" + "=" * 60)
    print(f"  Taslak: {len(taslak_list)} | Arz: {len(arz_list)} | İşlem: {len(islem_list)}")
    print("=" * 60)

# ═══════════════════════════════════════════════════════════════════
# REALTIME MOD (--realtime)
# ═══════════════════════════════════════════════════════════════════
def run_realtime():
    now_tr = datetime.now(TR_TZ)
    print("=" * 60)
    print(f"  Canlı Fiyat Takibi — {now_tr.strftime('%Y-%m-%d %H:%M')} TR")
    print("=" * 60)

    if not borsa_acik_mi(): return

    print("\n[1/3] İşlem gören hisseler Firestore'dan çekiliyor...")
    hisseler = [d for d in fs_collection(FIRESTORE_COLLECTION) if d.get("durum") == "islem_goruyor"]
    if not hisseler:
        print("  İşlem gören hisse bulunamadı.")
        return
        
    print(f"  {len(hisseler)} işlem gören hisse bulundu.")

    print("\n[2/3] Yahoo Finance'ten fiyatlar çekiliyor...")
    fiyatlar = fetch_yahoo_prices([h["_doc_id"] for h in hisseler])
    if not fiyatlar:
        print("  Fiyat alınamadı.")
        return

    print("\n[3/3] RTDB'ye yazılıyor ve fiyat kontrol ediliyor...")
    if rtdb_set("prices", fiyatlar): print("  [RTDB ✓] Fiyatlar yazıldı.")
    else: print("  [RTDB ✗] Yazılamadı.")

    state = fs_get(STATE_DOC_PATH) or {}
    state_changed = False

    for h in hisseler:
        kod = h["_doc_id"]
        fiyat = fiyatlar.get(kod)
        if not fiyat: continue
        
        fiyat_gecmisi = h.get("fiyat_gecmisi", [])
        if not isinstance(fiyat_gecmisi, list): fiyat_gecmisi = []
        
        try: onceki_kapanis = float(fiyat_gecmisi[-2]["fiyat"]) if len(fiyat_gecmisi) >= 2 else (h.get("arz_fiyati", 0) if len(fiyat_gecmisi) == 1 else h.get("arz_fiyati", 0))
        except: onceki_kapanis = h.get("arz_fiyati", 0)
            
        print(f"  {kod}: ₺{fiyat} (dünkü/arz: ₺{onceki_kapanis})")
        old_tt = state.get(f"tt_{kod}")
        state = check_tavan_taban(kod, h.get("sirket_adi", kod), fiyat, onceki_kapanis, state)
        if state.get(f"tt_{kod}") != old_tt: state_changed = True

    if state_changed: fs_set(STATE_DOC_PATH, state, merge=False)
    print("\n" + "=" * 60)
    print(f"  {len(fiyatlar)} fiyat güncellendi.")
    print("=" * 60)

if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--daily", action="store_true")
    parser.add_argument("--realtime", action="store_true")
    args = parser.parse_args()

    if args.realtime: run_realtime()
    else: run_daily()
