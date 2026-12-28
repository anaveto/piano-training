#!/usr/bin/env python3
"""Packs performances for the app: Performances.data, read by Performances.swift.
   make.py all FOLDER       every candidate that may be taken, for lay-performances
   make.py chosen FOLDER    of those that fit their score, up to eight for a piece, no player twice, the most heard first
   The second also takes the jazz recordings of tunes that two pianists or more play, without a score.
FOLDER holds candidates.json, heard.jsonl, names.json, shares.tsv, levels.json and the sources: raw.zip (PianoCoRe), majeppa/, pijama/ with pijama.csv."""
import collections, csv, glob, json, lzma, os, re, struct, sys, unicodedata, zipfile
import numpy as np
from symusic import Score
# Where a source names the composer as the player, it does not know the player.
COMPOSERS = "Ludwig van Beethoven, Johann Sebastian Bach, Frédéric Chopin, Claude Debussy, Franz Schubert, Robert Schumann, Wolfgang Amadeus Mozart, Franz Liszt, Erik Satie, Johannes Brahms, Joseph Haydn, Felix Mendelssohn, Edvard Grieg, Maurice Ravel, Domenico Scarlatti, Pyotr Ilyich Tchaikovsky, Muzio Clementi, Friedrich Burgmüller, Antonín Dvořák, George Frideric Handel, Gabriel Fauré, Isaac Albéniz, Modest Mussorgsky, Alexander Scriabin".split(", ")
KINDS = {"piano_teacher": "teacher", "virtuoso": "concert pianist", "child_professional": "young pianist"}

def strokes(data):
    score = Score.from_midi(data).to("second"); parts = [t.notes.numpy() for t in score.tracks if len(t.notes) and t.name != "melody"]
    if not parts: return None
    a = np.concatenate([np.c_[p["time"], p["pitch"], p["velocity"], p["duration"]] for p in parts]); return a[np.lexsort((a[:, 1], a[:, 0]))]

def packed(a, start):
    """by columns: ms after the note before, 4 ms of sound, key, velocity"""
    on = np.round((a[:, 0] - start) * 1000).astype(int); step = np.diff(np.concatenate([[0], on])); assert (step >= 0).all()
    raw = np.minimum(step, 65535).astype("<u2").tobytes() + np.clip(np.round(a[:, 3] * 250), 1, 65535).astype("<u2").tobytes() + a[:, 1].astype("u1").tobytes() + np.clip(a[:, 2], 1, 127).astype("u1").tobytes()
    return lzma.compress(raw, format=lzma.FORMAT_XZ, preset=6)

def grams(a):
    """rows of eight top notes, each four keys or more, in the key they are played in"""
    out, begun = [], -9.0
    for on, key in a[np.lexsort((-a[:, 1], a[:, 0]))][:, :2]:
        if on - begun > 0.045: out.append(int(key)); begun = on
        elif key > out[-1]: out[-1] = int(key)
    out = [k for i, k in enumerate(out) if not i or out[i - 1] != k]
    return {tuple(out[i:i + 8]) for i in range(len(out) - 7) if len(set(out[i:i + 8])) > 3}

def key(title): return re.sub(r"^(the|a) ", "", re.sub(r"[^a-z0-9 ]", "", title.lower().replace("&", "and")).strip())

def jazz(folder):
    """(tune, pianist, video, second at which it begins, file) of the tunes that two pianists or more play; of each pianist one recording, not a live one where there is a choice"""
    tunes = collections.defaultdict(dict)
    for r in csv.DictReader(open(folder + "pijama/pijama.csv")):
        title = re.sub(r"\s*[\(\[].*?[\)\]]", "", r["title"]); title = re.sub(r"\s+-\s+(live|take|remaster|solo|alt|vers|bonus).*$", "", title, flags=re.I).strip()
        key = globals()["key"](title); path = folder + "pijama/" + r["midi_filepath"].replace("data/midi/", "x/midi_kong/")
        if key and os.path.exists(path) and 45 < float(r["duration_sec"]) < 900 and not re.search(r"medley|improvisation|blues in|^blues$|untitled|intro$|/", title, re.I):
            old = tunes[key].get(r["artist"])
            if old is None or old[5] == "live" and r["recording_condition"] == "studio": tunes[key][r["artist"]] = (title, r["artist"], r["youtube_url"].split("v=")[-1][:11], float(r["performance_start_sec"] or 0), path, r["recording_condition"], r["id"])
    for key, own in sorted(tunes.items()):
        if len(own) > 1:
            title = collections.Counter(one[0] for one in own.values()).most_common(1)[0][0]
            for one in list(own.values())[:8]: yield title, *one[1:5], one[6]

# No solo of one song: accompaniments, medleys, hours of background music, lessons, several players.
OTHER = re.compile(r"\bMR\b.*(?:반주|inst|악보)|반주|accompaniment|backing track|karaoke|medley|compilation|모음|연속재생|\d+ ?hours?\b|(?:music|piano|for|to) (?:relax|sleep|stud)|(?:relax|sleep|heal|study)ing (?:piano|music)|music (?:playlist|mix)|live ?stream|lesson|how to (?:play|compose)|\bduets?\b|\bduo\b|\b(?:4|four|3|three) hands|full orchestra|improvisation|mashup|mini album|beginner course|every .* song|\d+ songs|anime songs on|easy to|harder\b|the larger|impossible", re.I)
CLASSICAL = re.compile(r"beethoven|\bbach\b|chopin|debussy|schubert|schumann|mozart|liszt|satie|brahms|haydn|mendelssohn|grieg|\bravel\b|scarlatti|tchaikovsky|clementi|burgm|rachmaninoff|pachelbel|vivaldi|handel|scriabin|czerny", re.I)
def song(title):
    """the name of the song in the title of a video"""
    title = re.sub(r"[\(\[【「][^\)\]】」]*(?:cover|piano|tutorial|sheet|arr|official|video|audio|live|solo|synthesia|version|ver|4k|hd|midi|music|악보|피아노)[^\)\]】」]*[\)\]】」]", " ", title, flags=re.I)
    title = re.sub(r"#\S+", " ", title)
    title = re.sub(r"[\U0001F000-\U0001FAFF\u2600-\u27BF]", " ", title); parts = [x.strip(" -–|:~/_\"'“”‘’,.") for x in re.split(r"\s[|ㅣ/]+\s?|ㅣ|\s//\s|\s~\s", title)]
    parts = [x for x in parts if x and not re.fullmatch(r"(?:the |easy |solo |advanced |beautiful |intermediate |full |free |\+|&|and |by |on |with |w/ ?)*(?:piano|cover|tutorial|sheet|music|sheets|version|solo|performance|arrangement|pdf|score|midi|synthesia|\s|\+|&|w/)+(?: by .*)?", x, re.I)]
    out = []
    for part in parts[:2]:
        part = re.sub(r"\s*[-–:]?\s*\b(?:(?:easy|advanced|beautiful|solo|slow|epic|scary) )*piano (?:cover|tutorial|version|solo|arrangement|performance|sheet).*$|\s*[-–:]?\s*\b(?:cover|tutorial) (?:by|w/|with|\+).*$|^\[full\]|^piano cover\b", "", part, flags=re.I).strip(" -–|:~/_,.")
        if part.count('"') % 2: part = (part + '"' if '"' in part[:-1] and not part.endswith('"') else part.replace('"', "")).strip()
        if len(re.findall(r"[A-Za-z]", part)) > 2 and not re.search(r"[\u3040-\u30ff\u3400-\u9fff\uac00-\ud7af]", part) and not re.match(r"by\b", part, re.I): out.append(re.sub(r"\s+", " ", part))
    return ", ".join(out)

def pop(folder, lost=collections.Counter()):
    """(style, title, pianist, video, notes, id) of the recordings of PIAST that are one song by one player, of a length that can be learned; the title is None where the video gives no name in Latin letters"""
    asked, tags = json.load(open(folder + "piast/titles.json")), {x["track_id"]: ", ".join(x["tag"]).lower() for x in json.load(open(folder + "piast/yt_text.json"))}
    for video, own in sorted(asked.items()):
        path, tag = folder + "piast/midi/" + video + ".mid", tags.get(video, "")
        if not own: lost["video gone"] += 1; continue
        if OTHER.search(own[0]): lost["accompaniment, medley, lesson, hours of music, several players"] += 1; continue
        if CLASSICAL.search(own[0]): lost["classical piece"] += 1; continue
        # What stands in another script goes, if a name in Latin letters is left.
        title = song(own[0]); plain = song(re.sub(r"[\u1100-\u11ff\u3000-\u30ff\u3130-\u318f\u3400-\u9fff\uac00-\ud7af\uff00-\uffef\u0400-\u04ff\u0590-\u0fff]+", " ", own[0])) if not title else title
        plain = re.sub(r"^\W+|\(\s*\)|\[\s*\]", "", plain).strip(); player = re.sub(r" - Topic$|VEVO$", "", own[1]).strip()
        for left, right in ("()", "[]"):
            if plain.count(left) != plain.count(right): plain = re.sub(r"\s+", " ", plain.replace(left, " ").replace(right, " "))
        plain = re.sub(r"\s+([,)])|(\()\s+", r"\1\2", re.sub(r"^[\W\d]+(?=[A-Za-z]{3})", "", plain)).strip(" -,/")
        words = [w for w in re.findall(r"[A-Za-z']{2,}", plain) if w.lower() not in ("ost", "op", "ed", "piano", "ver", "bgm", "cover", "solo", "part", "easy", "feat", "by", "sheet", "music")]
        if sum(map(len, words)) < 4: plain = None   # its name may come from another recording with the same notes
        a = strokes(open(path, "rb").read()) if os.path.exists(path) else None
        if a is None: lost["no notes"] += 1; continue
        if len(a) <= 150 or not 45 < a[-1, 0] < 480: lost["shorter than 45 s or longer than 8 min"] += 1; continue
        lost["taken"] += 1; yield ("jazz" if re.search(r"jazz|ragtime|swing|bossa|stride|blues", tag) and not re.search(r"\bpop\b|k-pop|anime|soundtrack", tag) else "pop"), plain, player, video, a, "PIAST_" + video

def main():
    what, folder = sys.argv[1], sys.argv[2] + "/"; only = sys.argv[3] if len(sys.argv) > 3 else ""
    candidates = json.load(open(folder + "candidates.json")); heard = {}
    # Recordings of the user's own scores, found by their notes: nameless ones of Aria-MIDI, and those of PIAST with player and video.
    if os.path.exists(folder + "own.json"):
        titles = json.load(open(folder + "piast/titles.json"))
        for name, all_ in json.load(open(folder + "own.json")).items():
            known = titles.get(name[6:]) if name.startswith("PIAST_") else None
            for piece in all_: candidates.append(dict(piece="own-" + piece, id=name, player=re.sub(r" - Topic$|VEVO$", "", known[1]).strip() if known else "", video=name[6:] if known else None, year=None, seconds=0, path=None, double=None, refined=True, file=folder + ("piast/midi/" + name[6:] if name.startswith("PIAST_") else "aria/" + name[5:]) + ".mid"))
    for line in open(folder + "heard.jsonl"): r = json.loads(line); heard["PERiScoPe_" + r["id"]] = r
    names = json.load(open(folder + "names.json")) if os.path.exists(folder + "names.json") else {}
    levels = json.load(open(folder + "levels.json")); fans = json.load(open(folder + "fans.json")) if os.path.exists(folder + "fans.json") else {}
    plain = lambda text: re.sub(r"[^a-z]", "", unicodedata.normalize("NFKD", text).encode("ascii", "ignore").decode().lower()); composers = {plain(c) for c in COMPOSERS}
    shares = {}
    if what == "chosen":
        for line in open(folder + "shares.tsv"):
            f = line.rstrip("\n").split("\t")
            if len(f) == 7: shares[(f[0], f[1])] = (float(f[2]), float(f[3]), float(f[4]))
    # What fits another number of its set better belongs there.
    named_ = collections.defaultdict(list); given = {(c["piece"], c["id"]) for c in candidates}
    for c in candidates: named_[c["id"]].append(c)
    moved = [dict(named_[i][0], piece=p) for p, i in shares if (p, i) not in given and i in named_]; candidates += moved
    if moved: print("moved to another number of the set:", len(moved), "recordings of", len({c["piece"] for c in moved}), "pieces")
    raw = zipfile.ZipFile(folder + "raw.zip"); inside = {n.removeprefix("PianoCoRe/raw/"): n for n in raw.namelist() if n.endswith(".mid")} if os.path.exists(folder + "raw.zip") else {}
    majeppa = {os.path.basename(f)[:-4]: f for f in glob.glob(folder + "majeppa/**/*.mid", recursive=True)}
    pieces = collections.defaultdict(list)
    for c in candidates: pieces[c["piece"]].append(c)
    head, blobs, at, lost, first = [], [], 0, collections.Counter(), {}
    for piece, all_ in sorted(pieces.items()):
        if not piece.startswith(only): continue
        # The same recording from two collections: one has the video, the other how much it is heard.
        groups = collections.defaultdict(list)
        for c in all_: groups[c["double"] or c["path"] or c["id"]].append(c)
        takes = []
        for group in groups.values():
            lead = next((c for c in group if c["video"]), group[0]); known = [heard[c["id"]] for c in group if c["id"] in heard]
            player = next((c["player"] for c in group if c["player"]), "") or names.get(lead["video"] or "", "")
            years = [int(y) for y in [lead["year"]] + [k["year"] for k in known] if y and y.isdigit() and int(y) > 1900]
            takes.append(dict(lead, player=player, rank=max([k["rank"] or 0 for k in known], default=None), year=min(years, default=None), named=lead["id"][:3] not in ("MAJ", "Gia", "Ari")))
        ranks = sorted(t["rank"] for t in takes if t["rank"]); middle = ranks[len(ranks) // 2] if ranks else 1
        # The best known pianists first: those who follow them, and how much the recording is heard, count alike. A name may belong to somebody else as well; then the recording is hardly heard.
        for t in takes:
            if plain(t["player"]) in composers: t["player"] = ""
            t["order"] = np.log1p(fans.get(t["player"], 0)) + np.log1p(t["rank"] if t["rank"] is not None else middle)
        takes.sort(key=lambda t: (not t["named"], -t["order"], not t["video"]))
        if what == "chosen":
            fits = [t for t in takes if (shares.get((piece, t["id"]), (0, 0, 0))[0] >= 0.85 and shares[(piece, t["id"])][1] >= 0.6 and (shares[(piece, t["id"])][2] >= 0.6 or not piece.startswith("own-")))]
            lost["does not fit"] += len(takes) - len(fits); once, takes = set(), []
            for t in fits:
                name = re.sub(r"[^a-z]", "", t["player"].lower())
                if t["player"] and name not in once: once.add(name); takes.append(t)
            # Where fewer than three are known by name, recordings of players whom the source does not name.
            for number, t in enumerate([t for t in fits if not t["player"]][:max(0, (5 if piece.startswith("own-") else 3) - len(takes))]): takes.append(dict(t, player="Pianist " + "ABCDE"[number], named=False))
            seen = [t for t in takes if t["video"]][:5]; takes = sorted(seen + [t for t in takes if t not in seen][:8 - len(seen)], key=takes.index)
        else:
            some = [t for t in takes if t["video"]][:30] + [t for t in takes if not t["video"] and t["player"]][:20]
            takes = some + ([t for t in takes if not t["video"] and not t["player"] and t.get("refined")][:40 if piece.startswith("own-") else 10] if len({t["player"] for t in some}) < 6 else [])
        for t in takes:
            if t.get("file"): data = open(t["file"], "rb").read() if os.path.exists(t["file"]) else None
            elif t["id"].startswith("MAJEPPA_"): data = open(majeppa[t["id"][8:]], "rb").read() if t["id"][8:] in majeppa else None
            else: data = raw.read(inside[t["path"]]) if t["path"] in inside else None
            try: a = strokes(data) if data else None
            except Exception: a = None
            if a is None or len(a) < 20: lost["no notes"] += 1; continue
            blob = packed(a, 0); entry = dict(piece=piece, id=t["id"], player=t["player"] or KINDS.get(t.get("level"), ""), seconds=round(float((a[:, 0] + a[:, 3]).max()), 1), offset=at, length=len(blob))
            if t["year"]: entry["year"] = t["year"]
            if t["video"]: entry.update(video=t["video"], start=round(t.get("start") or 0, 1))
            if not t["named"]: entry["isNamed"] = False
            first.setdefault(piece, a); head.append(entry); blobs.append(blob); at += len(blob)
    count = collections.Counter(e["piece"] for e in head); order = sorted((p for p in count if count[p] > 1), key=lambda p: (levels.get(p, 99), p))
    tunes = {}
    if what == "chosen":
        sys.path.insert(0, os.path.dirname(os.path.abspath(__file__))); import hard
        reckon = hard.learn(*hard.known(folder + "Candidates.data", levels, shares)[:2]); level = lambda a: round(float(reckon(hard.features(a))[0]), 1)
        for piece in order:
            if piece.startswith("own-"): levels[piece] = level(first[piece])
        def add(style, title, player, video, a, name, **more):
            nonlocal at
            blob = packed(a, 0); head.append(dict(piece=title, id=name, player=player, seconds=round(float((a[:, 0] + a[:, 3]).max()), 1), offset=at, length=len(blob), style=style, **(dict(video=video, start=0) if video else {}), **more)); blobs.append(blob); at += len(blob)
        songs = collections.defaultdict(list)
        for title, player, video, start, path, number in jazz(folder):
            a = strokes(open(path, "rb").read())
            if a is not None: a = a[a[:, 0] > start - 0.5]   # its notes count from the video's beginning; before the start somebody speaks or claps
            if a is None or len(a) < 100: lost["jazz without notes"] += 1; continue
            songs[("jazz", title)].append((level(a), player, video, a, "PiJAMA_" + number))
        # Pop recordings with the same rows of notes are one song, whatever the videos are called.
        out = collections.Counter(); all_, group = list(pop(folder, out)), {}; print("PIAST left out", dict(out)); rows = [grams(a) for *_, a, _ in all_]; where = collections.defaultdict(list)
        for i, own in enumerate(rows): [where[g].append(i) for g in own]
        for i, own in enumerate(rows):
            shared = collections.Counter(j for g in own for j in where[g] if j < i); j = next((j for j, n in shared.most_common(1) if n > 0.12 * min(len(own), len(rows[j]))), None); group[i] = group[j] if j is not None else i
        known = {key(title): title for _, title in songs}; names_ = collections.defaultdict(list); styles = collections.defaultdict(collections.Counter)
        for j in group: styles[group[j]][all_[j][0]] += 1
        for j in group:
            if all_[j][1]: names_[group[j]].append(all_[j][1])
        print("of these without a name in Latin letters", sum(not x[1] for x in all_), "named by another recording with the same notes", sum(not x[1] and group[i] in names_ for i, x in enumerate(all_)))
        for i, (style, title, player, video, a, name) in enumerate(all_):
            if group[i] not in names_: continue
            title = min(names_[group[i]], key=len); style = max(("pop", "jazz"), key=lambda s: styles[group[i]][s])
            if style == "jazz": title = known.get(key(title), title)
            songs[(style, title)].append((level(a), player, video, a, name))
        more = json.load(open(folder + "same.json")) if os.path.exists(folder + "same.json") else {}
        for (style, title), own in songs.items():
            own.sort(key=lambda x: x[0]); tunes.setdefault(style, []).append((own[0][0], title)); levels[style + "/" + title] = own[0][0]
            for lv, player, video, a, name in own[:8]:
                add(style, title, player, video, a, name)
                for number, file in enumerate(more.get(name, [])[:4]):
                    b = strokes(open(folder + "aria/" + file + ".mid", "rb").read())
                    if b is not None: add(style, title, "Pianist " + "ABCD"[number], None, b, "Aria_" + file, ground=name, isNamed=False)
        order, taken = sorted((p for p in count if count[p] > 1), key=lambda p: (levels.get(p, 99), p)), []
        # Of several copies of a piece among the user's own scores one stands in the list, the one with the most recordings; the others keep theirs on their own page.
        same = {p: {e["id"] for e in head if e["piece"] == p} for p in order if p.startswith("own-")}
        for p in sorted(same, key=lambda p: (-len(same[p]), p)):
            if any(len(same[p] & same[q]) >= 0.5 * len(same[p]) for q in taken): order.remove(p)
            else: taken.append(p)
    rest = dict(order=order, levels={p: levels.get(p, 0) for p in order} | {p: level for p, level in levels.items() if "/" in p}, tunes={style: [title for _, title in sorted(own)] for style, own in tunes.items()})
    top = json.dumps(dict(performances=head, **rest), ensure_ascii=False, separators=(",", ":")).encode(); base = 8 + len(top)
    for _ in range(3):   # the places in the file depend on the length of the head
        top = json.dumps(dict(performances=[dict(e, offset=e["offset"] + base) for e in head], **rest), ensure_ascii=False, separators=(",", ":")).encode(); base = 8 + len(top)
    top = json.dumps(dict(performances=[dict(e, offset=e["offset"] + base) for e in head], **rest), ensure_ascii=False, separators=(",", ":")).encode()
    assert 8 + len(top) == base
    with open(folder + ("Candidates" + only + ".data" if what == "all" else "Performances.data"), "wb") as out: out.write(b"PRF1" + struct.pack("<I", len(top)) + top); [out.write(b) for b in blobs]
    print(what, len(head), "performances of", len(count), "pieces and", {s: (len(v), sum(e.get("style") == s for e in head)) for s, v in tunes.items()}, "tunes and recordings without a score,", len(order), "with two or more,", sum(e.get("video") is not None for e in head), "with a video,", (base + at) // 1000, "kB; left out", dict(lost))
main()
