import main_gemini as m
docs = m.fs_collection("halka_arzlar")
print(f"Total docs: {len(docs)}")
for d in docs:
    print(f"{d.get('sirket_kodu')}: durum={d.get('durum')}, kategori={d.get('kategori')}")
