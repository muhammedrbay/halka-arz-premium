import os
import json
from datetime import datetime
from google.oauth2 import service_account
from google.auth.transport.requests import Request
import requests
import main_gemini as m

print("Moving data from halka_arzlar -> ipos")

docs = m.fs_collection("halka_arzlar")
for doc in docs:
    kod = doc.get("sirket_kodu", doc["_doc_id"])
    print(f"Migrating {kod}...")
    
    # Check details doc
    detay = m.fs_get(f"halka_arzlar/{kod}/detaylar/bilgi") or {}
    sirket_aciklama = doc.get("yapay_zeka_yorumu", "")
    
    # Map durum
    old_durum = doc.get("durum", "taslak")
    if old_durum == "arz": new_durum = "talep_topluyor"
    elif old_durum == "islem": new_durum = "islem_goruyor"
    else: new_durum = "taslak"
        
    doc["durum"] = new_durum
    doc["sirket_aciklama"] = sirket_aciklama
    
    # Add dummy/empty values for deprecated fields expected by old UI
    doc["iskonto_orani"] = 0
    doc["fon_kullanim_yeri"] = ""
    doc["son_katilimci_sayilari"] = ""
    doc["bireysel_lot"] = 0
    doc["bireysel_yuzde"] = 0
    
    # Clean up non-schema fields
    if "yapay_zeka_yorumu" in doc: del doc["yapay_zeka_yorumu"]
    if "_doc_id" in doc: del doc["_doc_id"]
        
    m.fs_set(f"ipos/{kod}", doc, merge=False)

print("Migration complete.")
