#!/usr/bin/env python3
"""How many people follow each pianist on Deezer, a public number: one search for each name, 8 a second at the most.
   fans.py candidates.json OUT.json"""
import json, os, re, sys, time, unicodedata, urllib.parse, urllib.request
plain = lambda text: re.sub(r"[^a-z]", "", unicodedata.normalize("NFKD", text).encode("ascii", "ignore").decode().lower())
out = json.load(open(sys.argv[2])) if os.path.exists(sys.argv[2]) else {}
names = sorted({c["player"] for c in json.load(open(sys.argv[1])) if c["player"]} - set(out))
for number, name in enumerate(names):
    begun = time.time()
    for attempt in range(4):
        try:
            r = json.load(urllib.request.urlopen(urllib.request.Request("https://api.deezer.com/search/artist?limit=5&q=" + urllib.parse.quote(name), headers={"User-Agent": "rank/0.1"}), timeout=15))
            if r.get("error", {}).get("code") == 4: time.sleep(5); continue
            out[name] = max([a.get("nb_fan", 0) for a in r.get("data", []) if plain(a["name"]) == plain(name)], default=0); break
        except Exception: time.sleep(3 * (attempt + 1))
    if number % 100 == 99: json.dump(out, open(sys.argv[2], "w"), ensure_ascii=False)
    time.sleep(max(0, 0.125 - (time.time() - begun)))
json.dump(out, open(sys.argv[2], "w"), ensure_ascii=False); print("done", len(names))
