#!/usr/bin/env python3
"""
Bir Seferlik Düzeltme v2: katilim_endeksine_uygun & fon_kullanim_yeri
=====================================================================
fon_kullanim_yeri artık detaylı array: [{yuzde: 40, aciklama: "..."}]
"""

import json, os, re, time, sys, requests
from bs4 import BeautifulSoup
from google.oauth2 import service_account
from google.auth.transport.requests import Request

FIREBASE_PROJECT_ID = os.environ.get("FIREBASE_PROJECT_ID", "")
FIREBASE_SA_KEY_JSON = os.environ.get("FIREBASE_SA_KEY_JSON", "")
COLLECTION = "halka_arzlar"
BASE_URL = "https://halkarz.com"
HEADERS = {"User-Agent": "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36"}

# ─── Firebase ──────────────────────────────────────────────────────
def _get_token():
    sa = json.loads(FIREBASE_SA_KEY_JSON)
    creds = service_account.Credentials.from_service_account_info(sa, scopes=["https://www.googleapis.com/auth/datastore"])
    creds.refresh(Request())
    return creds.token

def _fs_url(path):
    return f"https://firestore.googleapis.com/v1/projects/{FIREBASE_PROJECT_ID}/databases/(default)/documents/{path}"

def _from_fv(fv):
    if not fv: return None
    if "stringValue" in fv: return fv["stringValue"]
    if "booleanValue" in fv: return fv["booleanValue"]
    if "integerValue" in fv: return int(fv["integerValue"])
    if "doubleValue" in fv: return fv["doubleValue"]
    if "nullValue" in fv: return None
    if "arrayValue" in fv: return [_from_fv(v) for v in fv.get("arrayValue",{}).get("values",[])]
    if "mapValue" in fv: return {k: _from_fv(v) for k,v in fv.get("mapValue",{}).get("fields",{}).items()}
    return None

def _to_fv(val):
    if isinstance(val, bool): return {"booleanValue": val}
    if isinstance(val, str): return {"stringValue": val}
    if isinstance(val, int): return {"integerValue": str(val)}
    if isinstance(val, float): return {"doubleValue": val}
    if isinstance(val, list):
        return {"arrayValue": {"values": [_to_fv(v) for v in val]}}
    if isinstance(val, dict):
        return {"mapValue": {"fields": {k: _to_fv(v) for k, v in val.items()}}}
    return {"nullValue": None}

def fs_get_all(token):
    docs, pt = [], None
    while True:
        url = _fs_url(COLLECTION)
        params = {"pageSize": 100}
        if pt: params["pageToken"] = pt
        r = requests.get(url, headers={"Authorization": f"Bearer {token}"}, params=params, timeout=20)
        r.raise_for_status()
        data = r.json()
        for doc in data.get("documents", []):
            fields = {k: _from_fv(v) for k, v in doc.get("fields", {}).items()}
            fields["_id"] = doc["name"].split("/")[-1]
            docs.append(fields)
        pt = data.get("nextPageToken")
        if not pt: break
    return docs

def fs_patch_fields(doc_id, updates: dict, token):
    mask = "&".join(f"updateMask.fieldPaths={k}" for k in updates.keys())
    url = _fs_url(f"{COLLECTION}/{doc_id}") + f"?{mask}"
    fields_body = {k: _to_fv(v) for k, v in updates.items()}
    r = requests.patch(url, json={"fields": fields_body},
                       headers={"Authorization": f"Bearer {token}", "Content-Type": "application/json"},
                       timeout=15)
    return r.status_code == 200

# ─── Scraping ──────────────────────────────────────────────────────
def build_bist_url_map():
    r = requests.get(BASE_URL, headers=HEADERS, timeout=15)
    r.raise_for_status()
    soup = BeautifulSoup(r.text, "html.parser")
    mapping = {}
    for ul in soup.find_all("ul", class_="halka-arz-list"):
        for li in ul.find_all("li", recursive=False):
            article = li.find("article", class_="index-list")
            if not article: continue
            h3 = article.find("h3", class_="il-halka-arz-sirket")
            if not h3: continue
            a_tag = h3.find("a")
            if not a_tag: continue
            bist = article.find("span", class_="il-bist-kod")
            bist = bist.get_text(strip=True).upper() if bist else ""
            url = a_tag.get("href", "")
            if url and not url.startswith("http"): url = BASE_URL + url
            if bist and url: mapping[bist] = url
    return mapping

def scrape_fields(url: str) -> dict:
    try:
        r = requests.get(url, headers=HEADERS, timeout=15)
        if r.status_code != 200: return {}
        soup = BeautifulSoup(r.text, "html.parser")
        full = soup.get_text("\n", strip=True)
        lines = full.split("\n")

        # ── katilim_endeksine_uygun ──
        katilim = False
        for li in soup.find_all("li", class_="endks-m"):
            if "katılım" in li.get_text(strip=True).lower():
                katilim = True
                break
        if not katilim:
            fl = full.lower()
            if "katılım endeksi" in fl:
                idx = fl.find("katılım endeksi")
                w = fl[idx:idx+120]
                if "uygun değil" not in w and "uygun degil" not in w and "uygun" in w:
                    katilim = True

        # ── fon_kullanim_yeri (array of {yuzde, aciklama}) ──
        fon_items = []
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

        return {
            "katilim_endeksine_uygun": katilim,
            "fon_kullanim_yeri": fon_items,  # array of maps
        }
    except Exception as e:
        print(f"    Hata: {e}")
        return {}

# ─── Main ──────────────────────────────────────────────────────────
def main():
    if not FIREBASE_PROJECT_ID or not FIREBASE_SA_KEY_JSON:
        print("❌ FIREBASE_PROJECT_ID ve FIREBASE_SA_KEY_JSON set et!")
        return

    print("=" * 65)
    print("  katilim + fon_kullanim_yeri (detayli) — One-Off Fixer v2")
    print("=" * 65)

    token = _get_token()
    print("\n[1/3] Firestore belgeler çekiliyor...")
    docs = fs_get_all(token)
    print(f"  → {len(docs)} belge\n")

    print("[2/3] halkarz.com BIST→URL haritası oluşturuluyor...")
    url_map = build_bist_url_map()
    print(f"  → {len(url_map)} eşleşme\n")

    print("[3/3] Scraping + güncelleme...\n")
    degistirilen = atla = hata = 0

    for doc in docs:
        doc_id = doc["_id"]
        detail_url = url_map.get(doc_id)
        if not detail_url:
            print(f"  [{doc_id}] ⚠️  URL yok — atlandı")
            atla += 1
            continue

        print(f"  [{doc_id}] {detail_url}")
        scraped = scrape_fields(detail_url)
        time.sleep(0.8)

        if not scraped:
            hata += 1
            continue

        updates = {}
        
        # katilim
        old_k = doc.get("katilim_endeksine_uygun", False)
        new_k = scraped["katilim_endeksine_uygun"]
        if old_k != new_k:
            updates["katilim_endeksine_uygun"] = new_k
            print(f"    katilim: {old_k} → {new_k}")

        # fon_kullanim_yeri - always update to the new array format
        new_fon = scraped["fon_kullanim_yeri"]
        if new_fon:
            updates["fon_kullanim_yeri"] = new_fon
            print(f"    fon_kullanim_yeri: {len(new_fon)} kalem")
            for item in new_fon:
                print(f"      %{item['yuzde']} {item['aciklama'][:60]}")
        else:
            print(f"    fon_kullanim_yeri: bilgi yok")

        if updates:
            ok = fs_patch_fields(doc_id, updates, token)
            if ok:
                print(f"    ✅ Güncellendi")
                degistirilen += 1
            else:
                print(f"    ❌ Başarısız!")
                hata += 1
        else:
            print(f"    ✓ Değişiklik yok")

    print("\n" + "=" * 65)
    print(f"  Toplam: {len(docs)} | Güncellenen: {degistirilen} | Atlanan: {atla} | Hata: {hata}")
    print("=" * 65)

if __name__ == "__main__":
    main()
