#!/usr/bin/env python3
"""Which performances of the collections belong to which score of the app, by composer and number; lay-performances tests each one by its notes.
   candidates.py METADATA.csv(PianoCoRe) REPERTOIRE.pieces ATEPP.csv MAJEPPA.csv MATCHES.json(match.py) LEVELS.json > candidates.json
   The notes go before the number. A piece that neither finds stands under its own name, "classical/...": its best known recording takes the place of the score. LEVELS.json: how hard those pieces are, from the app's list."""
import collections, csv, json, lzma, re, struct, sys, unicodedata
csv.field_size_limit(10 ** 9)
plain = lambda text: unicodedata.normalize("NFKD", text.replace("_", " ").replace("♯", "#")).encode("ascii", "ignore").decode().lower()
CATS = {"op": "op", "bwv": "bwv", "k": "k", "kv": "k", "d": "d", "woo": "woo", "l": "l", "s": "s", "hob": "hob", "hwv": "hwv", "anh": "bwvanh", "wwo": "woo"}
def numbers(text):
    """(catalogue, number, number in the set) as a title gives them"""
    out = []
    for m in re.finditer(r"\b(bwv anh|op|bwv|kv|k|d|woo|l|s|hwv)\.? ?(?:posth\.? ?)?(\d+)([a-z]?)(?:[ ,/]*(?:no|nr|n)?\.? ?(\d+)\b)?", text):
        if not re.match(r" ?- ?\d", text[m.end():]): out.append((CATS.get(m[1], "bwvanh"), int(m[2]), int(m[4]) if m[4] else None))   # "BWV 772-786" is a collection
    return out
def name_of(composer, work, movement):
    """the piece as the page names it: "Satie, 3 Gymnopédies, 1. Lent et douloureux" """
    parts = [composer.split(",")[0], re.sub(r",? (?:IES|P\.|M\.|H\.|RO) ?\d+[a-z]?\b", "", work.replace("_", " ")), re.sub(r" \([A-G][^()]* (?:major|minor)\)$", "", movement.replace("_", " "))]
    return "classical/" + ", ".join(p.strip(" ,") for p in parts if p.strip(" ,")).replace("/", " ")

def main():
    meta, pieces, atepp, majeppa, matches, listed, levels = sys.argv[1:8]
    by_notes = {tuple(k): [i for i, share in own if share >= 0.15 and share >= 0.5 * own[0][1]] for k, own in json.load(open(matches))}
    data = open(pieces, "rb").read(); size = struct.unpack("<I", data[4:8])[0]; shelf = json.loads(data[8:8 + size])
    ids = collections.defaultdict(list)
    def add(name):
        m = re.match(r"^(?:[a-z]+-)*?([a-z]+)-(bwvanh|op|bwv|k|d|woo|l|s|hwv|anh)(\d+)[a-z]?(?:-(\d+))?(?:-m(\d+))?(?:-|$)", name)
        if m: ids[(m[1], m[2], int(m[3]))].append((int(m[4]) if m[4] else None, int(m[5]) if m[5] else None, name))
    for entry in shelf: add(entry["id"])
    heading = lambda text: re.sub(r"[^a-z0-9]+", " ", plain(re.sub(r"\([^)]*\)|\b[BK]\.\s?\d+|, .*$", " ", text.replace("_", " ")))).strip()
    named = collections.defaultdict(list)
    for entry in shelf: named[(re.sub(r"[^a-z]", "", plain(entry["composer"]).split()[-1]), heading(entry["title"]))].append(entry["id"])
    number_of = {i: (cat, number) for (_, cat, number), all_ in ids.items() for _, _, i in all_}
    def find(composer, work, movement):
        """by number, else by the title; "Sonata in A major" is a title of many, and says nothing where both have a number of the same catalogue"""
        cats = {cat for cat, _, _ in numbers(plain(work)) + numbers(plain(movement))}
        return by_number(composer, work, movement) or {i for i in by_title(composer, work, movement) if number_of.get(i, ("",))[0] not in cats or not re.search(r" in [a-g]\b", heading(work))}
    def by_title(composer, work, movement):
        return (set(named.get((re.sub(r"[^a-z]", "", plain(composer).split(",")[0].split()[-1]), heading(work)), [])) if composer.strip() and not movement else set())
    def by_number(composer, work, movement):
        if not composer.strip(): return set()
        composer = re.sub(r"[^a-z]", "", plain(composer).split(",")[0].split()[-1]); a, b = plain(work), plain(movement); lead = re.match(r"\s*(\d+)\.", b); no = re.search(r"\bno\.? ?(\d+)", b)
        own = {int(x[1]) for x in (lead, no) if x}; found = set()
        closer = {cat for cat, _, _ in numbers(b)}   # the movement's own number goes before that of the whole
        for cat, number, sub in [n for n in numbers(a) if n[0] not in closer] + numbers(b):
            for s, m, i in ids.get((composer, cat, number), []):
                subs = {sub} if sub else set()
                if s is None and m is None: fits = not own or not sub and not any(x[0] or x[1] for x in ids[(composer, cat, number)])   # prelude and fugue stand under one number: the notes say which of them it is
                elif m is None: fits = s in subs or not sub and s in own
                elif s is None: fits = m in own
                else: fits = s in subs and m in own
                if fits: found.add(i)
        return found
    video = {}
    for r in csv.DictReader(open(atepp)):
        if r["youtube_links"]: video[r["midi_path"].split("/")[-1].rsplit(".", 1)[0]] = (r["artist"], r["youtube_links"].split("watch?v=")[-1][:11], r["album_date"][:4])
    out, without, keys = [], {}, {}
    for r in csv.DictReader(open(meta)):
        if r["performance_dataset"] not in ("ATEPP", "PERiScoPe", "GiantMIDI-Piano", "Aria-MIDI"): continue
        key = (r["composer"], r["composition"], r["movement"]); own = by_notes.get(key) or find(*key); part = len(own) > 1
        keys[name_of(*key)] = key
        if not own: own = [name_of(*key)]; without[own[0]] = key
        for i in own:
            name = r["performance_id"].split("_", 1)[1]; known = video.get(name) if r["performance_dataset"] == "ATEPP" else None
            out.append(dict(piece=i, alone=name_of(*key), id=r["performance_id"], player=known[0] if known else r["performer"], video=known[1] if known else name if r["performance_dataset"] == "GiantMIDI-Piano" else None, year=known[2] if known else None, seconds=float(r["performance_duration"]), path=r["performance_midi_path"], double=r["lead_performance"] if r["is_duplicate"] == "True" else None, quality=r["quality_label"], refined=r["tier_a"] == "True" or i in without and r["quality_label"] == "high quality", good=r["quality_label"] == "high quality", part=part, exact=round(float(r["raw_recall"]) + float(r["raw_precision"]), 3) if r["raw_recall"] and r["raw_precision"] else None))
    for r in csv.DictReader(open(majeppa)):
        if r["expertise_level"] not in ("piano_teacher", "virtuoso", "child_professional") or r["recording_type"] not in ("performance", "concert_performance", "demo_class"): continue
        t = r["piece_title"]; roman = re.search(r"- ?(\d)\.|\b(I|II|III|IV)\.", t); move = f"{roman[1] or ['I','II','III','IV'].index(roman[2]) + 1}. " if roman else ""
        words = {"allegro": 1, "spiritoso": 1, "andante": 2, "vivace": 3, "rondo": 3}
        if not move: move = next((f"{n}. " for w, n in words.items() if w in t.lower()), "")
        for i in find(r["composer"], t, move): out.append(dict(piece=i, id="MAJEPPA_" + r["performance_id"], player="", video=r["youtube_url"].split("watch?v=")[-1][:11], year=None, start=float(r["clip_start_s"] or 0), seconds=0, path=None, level=r["expertise_level"], double=None))
    json.dump(out, sys.stdout)
    # The level of a piece without a score, where the list knows it by its number or its title and no other of the same number has another one.
    works = json.loads(lzma.decompress(open(listed, "rb").read())); names = [c["name"] for c in works["composers"]]; ids.clear(); named.clear(); play = {}
    for w in works["works"]:
        if w.get("play") is None: continue
        play[w["id"]] = w["play"]; add(w["id"]); named[(re.sub(r"[^a-z]", "", (plain(names[w["c"]]).split() or [""])[-1]), heading(w["t"]))].append(w["id"])
    number_of.clear(); number_of.update({i: (cat, number) for (_, cat, number), all_ in ids.items() for _, _, i in all_})
    known = {name: [play[i] for i in find(*key)] for name, key in keys.items()}
    json.dump({name: sorted(own)[len(own) // 2] for name, own in known.items() if own and max(own) - min(own) <= 1}, open(levels, "w"), ensure_ascii=False)
    print(len(without), "pieces without a score,", sum(bool(known[name]) for name in without), "of them in the list", file=sys.stderr)
    per = collections.defaultdict(list)
    for c in out: per[c["piece"]].append(c)
    print(len(shelf), "scores,", len(per), "with performances,", sum(len({c["player"] for c in v if c["player"]}) >= 2 for v in per.values()), "with 2 named players or more,", sum(sum(bool(c["video"]) for c in v) >= 2 for v in per.values()), "with 2 videos or more; candidates", len(out), file=sys.stderr)
    for k in ("burgmuller-op100-2", "clementi-op36-1-m1", "chopin-op28-7", "beethoven-op27-2-m1", "schumann-op15-7", "bach-bwv775", "chopin-op9-2", "beethoven-woo59", "debussy-l75-3"): print(k, len(per[k]), sum(bool(c["video"]) for c in per[k]), sorted({c["player"] for c in per[k]})[:6], file=sys.stderr)
main()
