#!/usr/bin/env python3
"""Songs and pieces inside the long videos of PIAST (recitals, an hour of pop), found by their notes among the recordings that have a name.
   long.py FOLDER   writes long.jsonl, and the notes of each find into piast/cut/      FOLDER as for make.py, with piast/long.json (short name: full address, numbers of the ten-minute parts) and piast/long/;
   the single videos of piast/classic.json (address: title, channel) that the collection marks as classical are searched in the same way, and those that YouTube shows no longer: nobody knows their title, but their notes are there"""
import collections, json, os, re, sys
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__))); sys.dont_write_bytecode = True
import hard, make

def whole(folder, short, parts, pedal=False, name=None):
    """all notes of a video, in its own seconds; without the pedal, which can hide the rest between two pieces"""
    if not parts: a = make.strokes(open(folder + "piast/midi/" + short + ".mid", "rb").read(), pedal, name) if os.path.exists(folder + "piast/midi/" + short + ".mid") else None; return a if a is not None else np.zeros((0, 4))
    out = []
    for number in parts:
        path = folder + f"piast/long/{short}_part_{number}.mid"
        a = make.strokes(open(path, "rb").read(), pedal, name and (name, number)) if os.path.exists(path) else None
        if a is not None: a = a.copy(); a[:, 0] += 600 * (number - 1); out.append(a)
    a = np.concatenate(out) if out else np.zeros((0, 4)); return a[np.lexsort((a[:, 1], a[:, 0]))]

def stretches(a, rest):
    """between two rests of so many seconds in which nothing sounds"""
    ends = np.maximum.accumulate(a[:, 0] + a[:, 3]); cut = np.nonzero(a[1:, 0] - np.minimum(ends[:-1], a[:-1, 0] + 6) > rest)[0] + 1
    return [(i, j) for i, j in zip(np.r_[0, cut], np.r_[cut, len(a)])]

def main(folder):
    rows, names = [], []
    head, notes = hard.read(folder + "Performances.data"); seen = collections.Counter()
    for e in head["performances"]:
        if e["id"].startswith("LONG_"): continue   # a find of an earlier run is no witness for itself
        name = (e.get("style"), e["piece"]); seen[name] += 1
        if seen[name] <= 3: rows.append(make.grams(notes(e))); names.append((name, e["id"]))
    where = collections.defaultdict(list)
    for i, own in enumerate(rows):
        for g in own: where[g].append(i)
    count = collections.Counter(); titles = json.load(open(folder + "piast/long-titles.json")); os.makedirs(folder + "piast/cut", exist_ok=True); taken = {}
    single = json.load(open(folder + "piast/classic.json")) if os.path.exists(folder + "piast/classic.json") else {}
    single |= {v: ["no longer there", ""] for v, own in json.load(open(folder + "piast/titles.json")).items() if own is None}; titles |= single
    for short, (video, parts) in [*json.load(open(folder + "piast/long.json")).items(), *((v, (v, [])) for v in single)]:
        if not titles.get(video): continue
        a = whole(folder, short, parts)
        if len(a) < (300 if parts else 40): continue
        found = []
        for i, j in stretches(a, 0.7):
            if j - i < 40: continue
            own = make.grams(a[i:j]); shared = collections.Counter(names[k][0] for g in own for k in {names[k][0]: k for k in where.get(g, ())}.values())
            best = shared.most_common(1)
            if best and best[0][1] >= 12: found.append([i, j, best[0][0], best[0][1], len(own), collections.Counter(names[k][1] for g in own for k in where.get(g, ()) if names[k][0] == best[0][0]).most_common(1)[0][0]])
            else: found.append([i, j, None, 0, len(own), None])
        # Stretches that follow each other in one piece are one; a short one between them belongs to it.
        out = []
        for one in found:
            if one[2] and out and out[-1][2] == one[2] and a[one[0], 0] - a[out[-1][1] - 1, 0] < 40: out[-1][1] = one[1]; out[-1][3] += one[3]; out[-1][4] += one[4]
            elif one[2]: out.append(one)
        for i, j, (style, piece), n, of, like in out:
            size = max(len(rows[k]) for k in range(len(rows)) if names[k][0] == (style, piece)) if n else 0
            # Below a third of the shorter one's rows, or few of them: a chance likeness, or another piece of the same maker.
            if n < 45 or n < 0.3 * min(of, size) or not 45 < a[j - 1, 0] - a[i, 0] < 900: continue
            player = re.sub(r" - Topic$|VEVO$", "", titles[video][1]).strip()
            key = (player or video, piece)
            if key in taken and taken[key]["shared"] >= n: continue
            taken[key] = dict(id=f"LONG_{video}_{int(a[i, 0])}", video=video, player=player, start=round(float(a[i, 0]) - 0.5, 1), end=round(float(a[j - 1, 0]), 1), style=style, piece=piece, like=like, shared=n, of=of, size=size, rows=(short, parts, int(i), int(j)))
    with open(folder + "long.jsonl", "w") as out:
        for x in taken.values():
            short, parts, i, j = x.pop("rows"); a = whole(folder, short, parts, True, x["id"])[i:j].copy(); a[:, 0] -= x["start"]
            if x["id"] in make.unheard or any((x["id"], number) in make.unheard for number in range(int(x["start"] // 600) + 1, int(x["end"] // 600) + 2)): x["pedal"] = False
            np.save(folder + "piast/cut/" + x["id"] + ".npy", a); out.write(json.dumps(x, ensure_ascii=False) + "\n"); count[x["style"]] += 1
    print(dict(count), file=sys.stderr)
if __name__ == "__main__": main(sys.argv[1] + "/")
