import main_gemini as m
docs = m.fs_collection("halka_arzlar")
print(f"Total documents: {len(docs)}")
statuses = {}
for d in docs:
    st = d.get("durum", "MISSING")
    statuses[st] = statuses.get(st, 0) + 1
print(f"Status counts: {statuses}")
