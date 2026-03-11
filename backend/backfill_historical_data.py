#!/usr/bin/env python3
"""
Historical Data Backfill - Son 20 halka arzı geçmiş fiyatlarıyla ekler
=======================================================================
Bu script bir kerelik çalışır ve:
1. halkarz.com'dan son 20 halka arzı çeker
2. Her halka arz için detaylı bilgileri alır
3. Yahoo Finance'ten geçmiş fiyatları çeker (hafta sonları hariç)
4. Firestore'a ekler
5. Realtime Database'e güncel fiyatları yazar

Kullanım:
    python backend/backfill_historical_data.py
"""

import json
import os
import re
import random
import time
from datetime import datetime, timedelta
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
SCRAPE_BASE_URL = "https://halkarz.com"
GEMINI_API_URL = "https://generativelanguage.googleapis.com/v1beta/models/gemini-pro:generateContent"
SCRAPE_HEADERS = {
    "User-Agent": "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36",
    "Accept": "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8",
    "Accept-Language": "tr-TR,tr;q=0.9",
}
AY_MAP = {
    "ocak": 1, "şubat": 2, "mart": 3, "nisan": 4,
    "mayıs": 5, "haziran": 6, "temmuz": 7, "ağustos": 8,
    "eylül": 9, "ekim": 10, "kasım": 11, "aralık": 12,
}
MAX_IPO_COUNT = 20


# ═══════════════════════════════════════════════════════════════════
# FIREBASE AUTH
# ═══════════════════════════════════════════════════════════════════
def _get_credentials(scopes):
    if not FIREBASE_SA_KEY_JSON:
        print("[UYARI] FIREBASE_SA_KEY_JSON ayarlanmadı.")
        return None
    try:
        sa_info = json.loads(FIREBASE_SA_KEY_JSON)
        creds = service_account.Credentials.from_service_account_info(sa_info, scopes=scopes)
        creds.refresh(Request())
        return creds
    except Exception as e:
        print(f"[HATA] Firebase credentials: {e}")
        return None


def get_firestore_token():
    c = _get_credentials(["https://www.googleapis.com/auth/datastore"])
    return c.token if c else None


def get_rtdb_token():
    c = _get_credentials(["https://www.googleapis.com/auth/firebase.database"])
    return c.token if c else None


# ═══════════════════════════════════════════════════════════════════
# FIRESTORE REST API
# ═══════════════════════════════════════════════════════════════════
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


def fs_set(doc_path, data, merge=False):
    token = get_firestore_token()
    if not token: return False
    body = {"fields": {k: _to_fv(v) for k, v in data.items()}}
    url = _fs_url(doc_path)
    try:
        if merge:
            fp = "&".join([f"updateMask.fieldPaths={k}" for k in data.keys()])
            r = requests.patch(f"{url}?{fp}", json=body, headers={"Authorization": f"Bearer {token}", "Content-Type": "application/json"}, timeout=15)
        else:
            r = requests.patch(url, json=body, headers={"Authorization": f"Bearer {token}", "Content-Type": "application/json"}, timeout=15)
        return r.status_code == 200
    except: return False


# ═══════════════════════════════════════════════════════════════════
# REALTIME DATABASE REST API
# ═══════════════════════════════════════════════════════════════════
def rtdb_set(path: str, data: dict) -> bool:
    """Realtime Database'e veri yazar"""
    if not FIREBASE_RTDB_URL:
        print("[HATA] FIREBASE_RTDB_URL ayarlanmadı.")
        return False
    
    token = get_rtdb_token()
    if not token:
        print("[HATA] RTDB token alınamadı.")
        return False
    
    url = f"{FIREBASE_RTDB_URL}/{path}.json"
    try:
        r = requests.put(
            url,
            json=data,
            headers={"Authorization": f"Bearer {token}"},
            timeout=10
        )
        return r.status_code == 200
    except Exception as e:
        print(f"[HATA] RTDB yazma hatası: {e}")
        return False


# ═══════════════════════════════════════════════════════════════════
# WEB SCRAPING
# ═══════════════════════════════════════════════════════════════════
def safe_get(url, timeout=15):
    time.sleep(random.uniform(0.5, 1.2))
    try:
        r = requests.get(url, headers=SCRAPE_HEADERS, timeout=timeout)
        r.raise_for_status()
        return r
    except requests.RequestException as e:
        print(f"  [HATA] {url}: {e}")
        return None


def parse_date_range(date_str):
    if not date_str or "hazırlanıyor" in date_str.lower():
        return None, None
    clean = re.sub(r"\(.*?\)", "", date_str).strip()
    year_m = re.search(r"(\d{4})", clean)
    year = int(year_m.group(1)) if year_m else datetime.now().year
    days = re.findall(r"\b(\d{1,2})\b", clean)
    months = [m for m in re.findall(r"([a-zA-ZğüşıöçĞÜŞİÖÇ]+)", clean.lower()) if m in AY_MAP]
    if not days or not months:
        return None, None
    try:
        start_dt = datetime(year, AY_MAP[months[0]], int(days[0]))
        end_dt = datetime(year, AY_MAP[months[-1]], int(days[-1]))
        return start_dt, end_dt
    except ValueError:
        return None, None


def clean_money(text):
    text = text.replace("TL", "").replace("₺", "").strip().split("/")[0].strip()
    text = text.replace(".", "").replace(",", ".")
    try: return float(text)
    except: return 0.0


def clean_lot(text):
    text = text.lower().replace("lot", "").replace(".", "").replace(",", "").strip()
    try: return int(text)
    except: return 0


def fetch_detail(url):
    defaults = {
        "arz_fiyati": 0.0, "toplam_lot": 0, "dagitim_sekli": "Eşit",
        "konsorsiyum_lideri": "", "katilim_endeksine_uygun": False,
        "kisi_basi_lot": "", "bireysel_lot": 0, "bireysel_yuzde": 0,
        "sirket_aciklama": "", "pazar": "", "bist_ilk_islem_tarihi": "",
    }
    if not url: return defaults
    resp = safe_get(url)
    if not resp: return defaults
    soup = BeautifulSoup(resp.text, "html.parser")
    d = dict(defaults)

    for tbl in soup.find_all("table"):
        for tr in tbl.find_all("tr"):
            txt = tr.get_text(" ", strip=True)
            lt = txt.lower()
            val = txt.split(":")[-1].strip() if ":" in txt else ""
            if "halka arz fiyatı" in lt and val: d["arz_fiyati"] = clean_money(val)
            elif ("pay" in lt and "lot" in lt) and val: d["toplam_lot"] = clean_lot(val)
            elif "dağıtım" in lt and val: d["dagitim_sekli"] = "Oransal" if "oransal" in val.lower() else "Eşit"
            elif "aracı kurum" in lt and val: d["konsorsiyum_lideri"] = val
            elif "kişi başı" in lt and val: d["kisi_basi_lot"] = val
            elif "pazar" in lt and val: d["pazar"] = val
            elif "ilk işlem" in lt and val: d["bist_ilk_islem_tarihi"] = val
        break

    body = soup.find("body")
    if body:
        full_text = body.get_text("\n", strip=True)
        if "katılım endeksi" in full_text.lower():
            idx = full_text.lower().find("katılım endeksi")
            if "uygun" in full_text.lower()[idx:idx+100]:
                d["katilim_endeksine_uygun"] = True

        for h2 in soup.find_all("h2"):
            if h2.get_text(strip=True).startswith("(") or "A.Ş." in h2.get_text(strip=True):
                sib = h2.find_next_sibling("p")
                if sib: d["sirket_aciklama"] = sib.get_text(strip=True)[:500]
                break
    return d


def scrape_first_20():
    """halkarz.com'dan ilk 20 halka arzı kazır."""
    print("[1/4] halkarz.com kazınıyor...")
    resp = safe_get(SCRAPE_BASE_URL)
    if not resp:
        print("  halkarz.com'a ulaşılamadı.")
        return []

    soup = BeautifulSoup(resp.text, "html.parser")
    arz_lists = soup.find_all("ul", class_="halka-arz-list")
    if not arz_lists:
        print("  halka-arz-list bulunamadı.")
        return []

    results = []
    items = arz_lists[0].find_all("li", recursive=False)

    for li in items[:MAX_IPO_COUNT]:
        article = li.find("article", class_="index-list")
        if not article: continue

        h3 = article.find("h3", class_="il-halka-arz-sirket")
        if not h3: continue
        a_tag = h3.find("a")
        sirket_adi = a_tag.get_text(strip=True) if a_tag else h3.get_text(strip=True)

        bist_span = article.find("span", class_="il-bist-kod")
        bist_kod = bist_span.get_text(strip=True).upper() if bist_span else ""
        if not bist_kod:
            bist_kod = re.sub(r"[^A-Z0-9]", "", sirket_adi.upper())[:10]

        tarih_span = article.find("span", class_="il-halka-arz-tarihi")
        tarih_str = ""
        if tarih_span:
            time_tag = tarih_span.find("time")
            tarih_str = (time_tag.get("datetime", time_tag.get_text(strip=True)) if time_tag else tarih_span.get_text(strip=True))

        start_dt, end_dt = parse_date_range(tarih_str)

        detail_url = ""
        if a_tag and a_tag.get("href"):
            href = a_tag["href"]
            detail_url = href if href.startswith("http") else SCRAPE_BASE_URL + href

        results.append({
            "sirket_kodu": bist_kod, "sirket_adi": sirket_adi,
            "tarih_str": tarih_str, "start_dt": start_dt, "end_dt": end_dt,
            "detail_url": detail_url,
        })

    print(f"  {len(results)} halka arz bulundu.")
    return results


def kategorize(start_dt, end_dt, bugun):
    if not start_dt or not end_dt: return "taslak"
    bugun_d = bugun.date()
    if bugun_d < start_dt.date(): return "taslak"
    elif start_dt.date() <= bugun_d <= end_dt.date(): return "arz"
    else: return "islem"


# ═══════════════════════════════════════════════════════════════════
# GEMINI AI
# ═══════════════════════════════════════════════════════════════════
def ask_gemini(prompt: str) -> Optional[str]:
    """Gemini AI'ya soru sorar"""
    if not GEMINI_API_KEY:
        print("[UYARI] GEMINI_API_KEY ayarlanmadı, analiz atlanıyor.")
        return "Yapay zeka analizi yapılamadı."
    
    try:
        response = requests.post(
            f"{GEMINI_API_URL}?key={GEMINI_API_KEY}",
            json={
                "contents": [{
                    "parts": [{"text": prompt}]
                }]
            },
            headers={"Content-Type": "application/json"},
            timeout=30
        )
        
        if response.status_code == 200:
            result = response.json()
            if "candidates" in result and len(result["candidates"]) > 0:
                text = result["candidates"][0]["content"]["parts"][0]["text"]
                return text.strip()
        else:
            print(f"      [HATA] Gemini API: {response.status_code}")
        
        return "Yapay zeka analizi yapılamadı."
    except Exception as e:
        print(f"      [HATA] Gemini API çağrısı: {e}")
        return "Yapay zeka analizi yapılamadı."


def get_stock_analysis(sirket_adi: str, sirket_kodu: str, sirket_aciklama: str, arz_fiyati: float) -> str:
    """Gemini'dan hisse analizi alır"""
    prompt = f"""
{sirket_adi} ({sirket_kodu}) hissesi hakkında kısa bir yatırım analizi yap.

Şirket Bilgileri:
- Halka arz fiyatı: ₺{arz_fiyati}
- Açıklama: {sirket_aciklama}

Lütfen şu konularda kısa ve öz bir analiz yap (maksimum 150 kelime):
1. Şirketin sektörü ve potansiyeli
2. Halka arz fiyatının değerlendirmesi
3. Yatırımcılar için öneriler
4. Dikkat edilmesi gereken riskler

Sadece analiz metnini ver, başlık veya ek açıklama ekleme.
"""
    
    return ask_gemini(prompt)


# ═══════════════════════════════════════════════════════════════════
# YAHOO FINANCE - Geçmiş Fiyatlar
# ═══════════════════════════════════════════════════════════════════
def fetch_historical_prices(ticker: str, start_date: datetime) -> Dict[str, float]:
    """Yahoo Finance'ten geçmiş fiyatları çeker (hafta sonları hariç)"""
    try:
        import yfinance as yf
        symbol = f"{ticker}.IS"
        print(f"    {ticker} için geçmiş fiyatlar çekiliyor...")
        
        tk = yf.Ticker(symbol)
        hist = tk.history(start=start_date, end=datetime.now())
        
        if hist.empty:
            print(f"      {ticker} için fiyat bulunamadı.")
            return {}
        
        prices = {}
        for date, row in hist.iterrows():
            # Hafta sonlarını atla
            if date.weekday() >= 5:  # 5=Cumartesi, 6=Pazar
                continue
            date_str = date.strftime("%Y-%m-%d")
            prices[date_str] = round(float(row["Close"]), 2)
        
        print(f"      ✓ {len(prices)} günlük fiyat alındı.")
        return prices
    except Exception as e:
        print(f"      [HATA] {ticker} fiyat çekme hatası: {e}")
        return {}


# ═══════════════════════════════════════════════════════════════════
# ANA FONKSİYON
# ═══════════════════════════════════════════════════════════════════
def main():
    bugun = datetime.now()
    print("=" * 60)
    print(f"  Historical Data Backfill — {bugun.strftime('%Y-%m-%d %H:%M')}")
    print("=" * 60)

    # 1. Scrape
    raw_list = scrape_first_20()
    if not raw_list:
        print("[BİTTİ] Veri alınamadı.")
        return

    # 2. Kategorize et ve detayları çek
    print("\n[2/5] Kategorize ediliyor ve detaylar çekiliyor...")
    taslak_list, arz_list, islem_list = [], [], []

    for item in raw_list:
        kod = item["sirket_kodu"]
        adi = item["sirket_adi"]
        kat = kategorize(item["start_dt"], item["end_dt"], bugun)
        item["kategori"] = kat

        print(f"  [{kat.upper()}] {adi} ({kod}) detay çekiliyor...")
        det = fetch_detail(item["detail_url"])
        item["det"] = det
        
        # Gemini'dan analiz al
        print(f"    Yapay zeka analizi alınıyor...")
        item["yapay_zeka_yorumu"] = get_stock_analysis(
            adi, kod, det["sirket_aciklama"], det["arz_fiyati"]
        )

        if kat == "taslak":
            taslak_list.append(item)
        elif kat == "arz":
            arz_list.append(item)
        else:
            islem_list.append(item)

    # 3. Firestore'a yaz
    print("\n[3/5] Firestore'a yazılıyor...")

    def build_doc(item, kat, extra=None):
        det = item["det"]
        doc = {
            "sirket_kodu": item["sirket_kodu"],
            "sirket_adi": item["sirket_adi"],
            "durum": kat,
            "tarih": item["tarih_str"],
            "arz_fiyati": det["arz_fiyati"],
            "toplam_lot": det["toplam_lot"],
            "dagitim_sekli": det["dagitim_sekli"],
            "konsorsiyum_lideri": det["konsorsiyum_lideri"],
            "katilim_endeksine_uygun": det["katilim_endeksine_uygun"],
            "kisi_basi_lot": det["kisi_basi_lot"],
            "sirket_aciklama": det["sirket_aciklama"],
            "pazar": det["pazar"],
            "bist_ilk_islem_tarihi": det["bist_ilk_islem_tarihi"],
            "yapay_zeka_yorumu": item.get("yapay_zeka_yorumu", ""),
            "guncelleme_zamani": bugun.isoformat(),
        }
        if extra:
            doc.update(extra)
        return doc

    # TASLAK + ARZ
    for item in taslak_list + arz_list:
        kod = item["sirket_kodu"]
        adi = item["sirket_adi"]
        kat = item["kategori"]
        doc = build_doc(item, kat)
        fs_set(f"{FIRESTORE_COLLECTION}/{kod}", doc, merge=False)
        print(f"  ✓ {adi} ({kod}) Firestore'a yazıldı.")

    # İŞLEM - Geçmiş fiyatlarla
    if islem_list:
        print(f"\n  İşlem gören {len(islem_list)} hisse için geçmiş fiyatlar çekiliyor...")
        
        realtime_prices = {}
        
        for item in islem_list:
            kod = item["sirket_kodu"]
            adi = item["sirket_adi"]
            
            # Borsaya açılış tarihini bul
            start_date = item["end_dt"] if item["end_dt"] else bugun - timedelta(days=365)
            
            # Geçmiş fiyatları çek
            fiyat_gecmisi = fetch_historical_prices(kod, start_date)
            
            extra = {}
            if fiyat_gecmisi:
                # Son fiyatı al
                sorted_dates = sorted(fiyat_gecmisi.keys(), reverse=True)
                son_fiyat = fiyat_gecmisi[sorted_dates[0]] if sorted_dates else 0
                
                extra["son_fiyat"] = son_fiyat
                extra["fiyat_gecmisi"] = fiyat_gecmisi
                realtime_prices[kod] = son_fiyat
                print(f"  [İŞLEM] {adi} ({kod}) → ₺{son_fiyat} ({len(fiyat_gecmisi)} gün)")
            else:
                extra["son_fiyat"] = "Borsaya açılmadı henüz"
                print(f"  [İŞLEM] {adi} ({kod}) → Borsaya açılmadı henüz")

            doc = build_doc(item, "islem", extra)
            fs_set(f"{FIRESTORE_COLLECTION}/{kod}", doc, merge=False)
            print(f"  ✓ {adi} ({kod}) Firestore'a yazıldı.")

        # 4. Realtime Database'e güncel fiyatları yaz
        if realtime_prices:
            print(f"\n[5/5] Realtime Database'e {len(realtime_prices)} fiyat yazılıyor...")
            if rtdb_set("prices", realtime_prices):
                print(f"  ✓ Realtime Database güncellendi.")
            else:
                print(f"  ✗ Realtime Database güncellenemedi.")

    print("\n" + "=" * 60)
    print(f"  Taslak: {len(taslak_list)} | Arz: {len(arz_list)} | İşlem: {len(islem_list)}")
    print("=" * 60)


if __name__ == "__main__":
    main()
