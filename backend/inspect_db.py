import main_gemini as m
docs = m.fs_collection("halka_arzlar")
bist_dates = [d.get("bist_ilk_islem_tarihi", "") for d in docs if d.get("durum") == "islem_goruyor"]
print(f"Islem_goruyor count: {len(bist_dates)}")
print(f"First 5 dates: {bist_dates[:5]}")
