#!/usr/bin/env python3
"""How much each recording is listened to: Deezer's public rank of the track, one request each, 8 a second at the most.
   heard.py candidates.json OUT.jsonl"""
import json, sys, time, urllib.request
seen = set()
try: seen = {json.loads(line)["id"] for line in open(sys.argv[2])}
except FileNotFoundError: pass
todo = sorted({c["id"][10:] for c in json.load(open(sys.argv[1])) if c["id"].startswith("PERiScoPe_") and c["player"]} - seen)
with open(sys.argv[2], "a") as out:
    for track in todo:
        begun = time.time()
        for attempt in range(4):
            try:
                r = json.load(urllib.request.urlopen(urllib.request.Request("https://api.deezer.com/track/" + track, headers={"User-Agent": "rank/0.1"}), timeout=15))
                if r.get("error", {}).get("code") == 4: time.sleep(5); continue
                out.write(json.dumps(dict(id=track, rank=r.get("rank"), title=r.get("title"), artist=r.get("artist", {}).get("name"), seconds=r.get("duration"), isrc=r.get("isrc"), year=(r.get("release_date") or "")[:4])) + "\n"); out.flush(); break
            except Exception as error: time.sleep(3 * (attempt + 1))
        time.sleep(max(0, 0.125 - (time.time() - begun)))
print("done", len(todo))
