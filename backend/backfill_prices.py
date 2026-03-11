import os
import yfinance as yf
from datetime import datetime, timedelta
import main_gemini as m

print("Backfilling historical prices for active IPOs...")
docs = m.fs_collection("halka_arzlar")
islem_docs = [d for d in docs if d.get("durum") == "islem_goruyor"]

for doc in islem_docs:
    kod = doc["sirket_kodu"]
    print(f"Fetching history for {kod}...")
    try:
        tk = yf.Ticker(f"{kod}.IS")
        hist = tk.history(period="3mo")
        if hist.empty:
            print("  No data from Yahoo.")
            continue
        
        fiyat_gecmisi = doc.get("fiyat_gecmisi", {})
        if not isinstance(fiyat_gecmisi, dict):
            fiyat_gecmisi = {}
            
        for date, row in hist.iterrows():
            d_str = date.strftime("%Y-%m-%d")
            fiyat_gecmisi[d_str] = round(float(row["Close"]), 2)
            
        doc_update = {
            "fiyat_gecmisi": fiyat_gecmisi
        }
        if len(hist) > 0:
            doc_update["son_fiyat"] = round(float(hist["Close"].iloc[-1]), 2)
        
        m.fs_set(f"halka_arzlar/{kod}", doc_update, merge=True)
        print(f"  Saved {len(fiyat_gecmisi)} days of history for {kod}")
    except Exception as e:
        print(f"  Failed for {kod}: {e}")

print("Migration complete.")
