import main_gemini as m
docs = m.fs_collection("halka_arzlar")
bist_docs = [d for d in docs if d.get("durum") == "islem_goruyor"]
for d in bist_docs[:5]:
    fg = d.get('fiyat_gecmisi', {})
    print(f"{d['sirket_kodu']}: len(fg) -> {len(fg)}")
    if isinstance(fg, dict):
        print(f"   keys: {list(fg.keys())[:3]}")
    elif isinstance(fg, list):
        print(f"   list items: {fg[:3]}")
    else:
        print(f"   type: {type(fg)}")
