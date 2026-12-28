#!/usr/bin/env python3
"""Packs performances for the app: Performances.data, read by Performances.swift.
   make.py all FOLDER       every candidate that may be taken, for lay-performances
   make.py chosen FOLDER    of those that fit their score, up to eight for a piece, no player twice, the most heard first
   The second also takes the jazz recordings of tunes that two pianists or more play, without a score.
FOLDER holds candidates.json, heard.jsonl, names.json, shares.tsv, levels.json and the sources: raw.zip (PianoCoRe), majeppa/, pijama/ with pijama.csv."""
import collections, csv, glob, json, lzma, os, re, struct, sys, unicodedata, zipfile
import numpy as np
from symusic import Score
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__))); sys.dont_write_bytecode = True
import songs
# Where a source names the composer as the player, it does not know the player.
COMPOSERS = "Ludwig van Beethoven, Johann Sebastian Bach, Frédéric Chopin, Claude Debussy, Franz Schubert, Robert Schumann, Wolfgang Amadeus Mozart, Franz Liszt, Erik Satie, Johannes Brahms, Joseph Haydn, Felix Mendelssohn, Edvard Grieg, Maurice Ravel, Domenico Scarlatti, Pyotr Ilyich Tchaikovsky, Muzio Clementi, Friedrich Burgmüller, Antonín Dvořák, George Frideric Handel, Gabriel Fauré, Isaac Albéniz, Modest Mussorgsky, Alexander Scriabin".split(", ")
KINDS = {"piano_teacher": "teacher", "virtuoso": "concert pianist", "child_professional": "young pianist"}

def strokes(data, pedal=True):
    """second, key, velocity, length of each note; with `pedal`, the pedal holds it on until it comes up or the key is struck again, as with the user's own notes in the app"""
    score = Score.from_midi(data).to("second"); parts = [t.notes.numpy() for t in score.tracks if len(t.notes) and t.name != "melody"]
    if not parts: return None
    a = np.concatenate([np.c_[p["time"], p["pitch"], p["velocity"], p["duration"]] for p in parts]); a = a[np.lexsort((a[:, 1], a[:, 0]))]
    downs = sorted((p.time, p.time + p.duration) for t in score.tracks for p in t.pedals) if pedal else []
    if downs:
        downs = np.array(downs); end = a[:, 0] + a[:, 3]; i = np.searchsorted(downs[:, 0], end, "right") - 1; up = np.where(i >= 0, downs[np.maximum(i, 0), 1], 0)
        again, later = np.full(len(a), np.inf), {}
        for n in range(len(a) - 1, -1, -1): again[n] = later.get(a[n, 1], np.inf); later[a[n, 1]] = a[n, 0]
        a[:, 3] = np.maximum(a[:, 3], np.minimum(up, again) - a[:, 0])
    return a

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
def pop(folder, lost=collections.Counter()):
    """(style, (song, artist), how much it is heard, pianist, video, notes, id) of the recordings of PIAST that are one song by one player, of a length that can be learned; no name where Deezer knows no song that the video's title names"""
    asked, tags = json.load(open(folder + "piast/titles.json")), {x["track_id"]: ", ".join(x["tag"]).lower() for x in json.load(open(folder + "piast/yt_text.json"))}
    found = {x["id"]: x["found"] for x in map(json.loads, open(folder + "songs.jsonl"))}
    for video, own in sorted(asked.items()):
        path, tag = folder + "piast/midi/" + video + ".mid", tags.get(video, "")
        if not own: lost["video gone"] += 1; continue
        if OTHER.search(own[0]): lost["accompaniment, medley, lesson, hours of music, several players"] += 1; continue
        if CLASSICAL.search(own[0]): lost["classical piece"] += 1; continue
        a = strokes(open(path, "rb").read()) if os.path.exists(path) else None
        if a is None: lost["no notes"] += 1; continue
        if len(a) <= 150 or not 45 < a[-1, 0] < 480: lost["shorter than 45 s or longer than 8 min"] += 1; continue
        named = songs.song(own[0], found.get(video, []), own[1]); lost["asked"] += 1
        if named:
            name, artist = (songs.LATIN.get(x, x) if x else x for x in named[:2]); far = named[0][0] > "\u2e80"
            # Deezer knows less of Korea and Japan: a fifth of the others' rank says as much there.
            named = (name.strip(), artist and artist.strip(), named[2] * (5 if far else 1)) if name else None
            if named and re.search(r"[\u2e80-\uffef]", named[0]): lost["song without a name in Latin letters"] += 1; named = None
        yield "jazz" if re.search(r"jazz|ragtime|swing|bossa|stride|blues", tag) and not re.search(r"\bpop\b|k-pop|anime|soundtrack", tag) else "pop", named and named[:2], named[2] if named else 0, re.sub(r" - Topic$|VEVO$", "", own[1]).strip(), video, a, "PIAST_" + video

def main():
    what, folder = sys.argv[1], sys.argv[2] + "/"; only = part = sys.argv[3] if len(sys.argv) > 3 else ""   # the beginning of the pieces' names, or of the recordings' as id:...
    candidates = json.load(open(folder + "candidates.json")); heard = {}
    # Recordings of the user's own scores, found by their notes: nameless ones of Aria-MIDI, and those of PIAST with player and video.
    if os.path.exists(folder + "own.json"):
        titles = json.load(open(folder + "piast/titles.json"))
        for name, all_ in json.load(open(folder + "own.json")).items():
            known = titles.get(name[6:]) if name.startswith("PIAST_") else None
            for piece in all_: candidates.append(dict(piece="own-" + piece, id=name, player=re.sub(r" - Topic$|VEVO$", "", known[1]).strip() if known else "", video=name[6:] if known else None, year=None, seconds=0, path=None, double=None, refined=True, file=folder + ("piast/midi/" + name[6:] if name.startswith("PIAST_") else "aria/" + name[5:]) + ".mid"))
    # Pieces inside long videos, found by their notes (long.py).
    inner = [json.loads(line) for line in open(folder + "long.jsonl")] if os.path.exists(folder + "long.jsonl") else []
    candidates += [dict(piece=x["piece"], id=x["id"], player=x["player"], video=x["video"], start=x["start"], year=None, seconds=0, path=None, double=None, refined=True, file=folder + "piast/cut/" + x["id"] + ".npy") for x in inner if not x["style"]]
    gone = {v for f in ("videos.json", "piast/titles.json") if os.path.exists(folder + f) for v, own in json.load(open(folder + f)).items() if own is None}
    for c in candidates:
        if c["video"] in gone: c["video"] = None
    if only.startswith("id:"): candidates = [c for c in candidates if c["id"].startswith(only[3:])]; only = ""
    for line in open(folder + "heard.jsonl"): r = json.loads(line); heard["PERiScoPe_" + r["id"]] = r
    names = json.load(open(folder + "names.json")) if os.path.exists(folder + "names.json") else {}
    levels = json.load(open(folder + "levels.json")); fans = json.load(open(folder + "fans.json")) if os.path.exists(folder + "fans.json") else {}
    plain = lambda text: re.sub(r"[^a-z]", "", unicodedata.normalize("NFKD", text).encode("ascii", "ignore").decode().lower()); composers = {plain(c) for c in COMPOSERS}
    shares = {}
    if what == "chosen":
        for line in open(folder + "shares.tsv"):
            f = line.rstrip("\n").split("\t")
            if len(f) == 9: shares[(f[0], f[1])] = (float(f[2]), float(f[3]), float(f[4]), float(f[7]), float(f[8]))   # the last two: from which second to which the piece sounds
    # What fits another number of its set better belongs there.
    named_ = collections.defaultdict(list); given = {(c["piece"], c["id"]) for c in candidates}
    for c in candidates: named_[c["id"]].append(c)
    moved = [dict(named_[i][0], piece=p) for p, i in shares if (p, i) not in given and i in named_]; candidates += moved
    if moved: print("moved to another number of the set:", len(moved), "recordings of", len({c["piece"] for c in moved}), "pieces")
    half = lambda piece: re.search(r"-(prelude|fugue)$", piece)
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
            takes.append(dict(lead, player=player, rank=max([k["rank"] or 0 for k in known], default=None), year=min(years, default=None), named=lead["id"][:3] not in ("MAJ", "Gia", "Ari", "LON")))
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
            wide = 2 if half(piece) else 1; some = [t for t in takes if t["video"]][:30 * wide] + [t for t in takes if not t["video"] and t["player"]][:20 * wide]
            takes = some + ([t for t in takes if not t["video"] and not t["player"] and t.get("refined")][:40 if piece.startswith("own-") else 10] if len({t["player"] for t in some}) < 6 else [])
        for t in takes:
            if t.get("file"): data = open(t["file"], "rb").read() if os.path.exists(t["file"]) else None
            elif t["id"].startswith("MAJEPPA_"): data = open(majeppa[t["id"][8:]], "rb").read() if t["id"][8:] in majeppa else None
            else: data = raw.read(inside[t["path"]]) if t["path"] in inside else None
            try: a = np.load(t["file"]) if t.get("file", "").endswith(".npy") else strokes(data) if data else None
            except Exception: a = None
            if a is None or len(a) < 20: lost["no notes"] += 1; continue
            # Prelude and fugue in one recording: the part that is asked for.
            if what == "chosen" and half(piece) and shares[(piece, t["id"])][2] < 0.85:
                begin, end = shares[(piece, t["id"])][3:]; begin = max(0, begin - 0.5); a = a[(a[:, 0] >= begin) & (a[:, 0] <= end + 0.1)].copy(); a[:, 0] -= begin; t["start"] = (t.get("start") or 0) + begin
            blob = packed(a, 0); entry = dict(piece=piece, id=t["id"], player=t["player"] or KINDS.get(t.get("level"), ""), seconds=round(float((a[:, 0] + a[:, 3]).max()), 1), offset=at, length=len(blob))
            if t["year"]: entry["year"] = t["year"]
            if t["video"]: entry.update(video=t["video"], start=round(t.get("start") or 0, 1))
            if not t["named"]: entry["isNamed"] = False
            first.setdefault(piece, a); head.append(entry); blobs.append(blob); at += len(blob)
    count = collections.Counter(e["piece"] for e in head); order = sorted((p for p in count if count[p] > 1), key=lambda p: (levels.get(p, 99), p))
    tunes = {}
    if what == "chosen":
        import hard
        reckon = hard.learn(*hard.known(folder + "Candidates.data", levels, shares)[:2]); level = lambda a: round(float(reckon(hard.features(a))[0]), 1)
        for piece in order:
            if piece.startswith("own-"): levels[piece] = level(first[piece])
        def add(style, title, player, video, a, name, start=0, **more):
            nonlocal at
            blob = packed(a, 0); head.append(dict(piece=title, id=name, player=player, seconds=round(float((a[:, 0] + a[:, 3]).max()), 1), offset=at, length=len(blob), style=style, **(dict(video=video, start=start) if video else {}), **more)); blobs.append(blob); at += len(blob)
        tunes_, much = collections.defaultdict(list), collections.Counter()
        for title, player, video, start, path, number in jazz(folder):
            a = strokes(open(path, "rb").read())
            if a is not None: a = a[a[:, 0] > start - 0.5]   # its notes count from the video's beginning; before the start somebody speaks or claps
            if a is None or len(a) < 100: lost["jazz without notes"] += 1; continue
            tunes_[("jazz", title)].append((level(a), player, None if video in gone else video, a, "PiJAMA_" + number, 0))
        standard = {tuple(songs.words(title)): title for _, title in tunes_}; heard_ = {x["id"]: x["found"] for x in map(json.loads, open(folder + "standards.jsonl"))} if os.path.exists(folder + "standards.jsonl") else {}
        for _, title in tunes_: much[("jazz", title)] = max([rank for name, _, _, rank in heard_.get(title, []) if songs.words(re.sub(r"\s*[\(\[].*", "", name)) == songs.words(title)], default=0)
        # Recordings with the same rows of notes are one song, whatever the videos are called, and those of the same name are one.
        out = collections.Counter(); all_ = list(pop(folder, out)); print("PIAST", dict(out)); rows = [grams(a) for *_, a, _ in all_]; where = collections.defaultdict(list); group = list(range(len(all_)))
        def root(i):
            while group[i] != i: i = group[i]
            return i
        for i, own in enumerate(rows): [where[g].append(i) for g in own]
        for i, own in enumerate(rows):
            shared = collections.Counter(j for g in own for j in where[g] if j < i); j = next((j for j, n in shared.most_common(1) if n > 0.12 * min(len(own), len(rows[j]))), None)
            if j is not None: group[root(i)] = root(j)
        same_name = {}
        for i, x in enumerate(all_):
            if x[1]: name = (tuple(songs.words(x[1][0])), tuple(songs.words(x[1][1] or ""))); group[root(i)] = root(same_name.setdefault(name, i))
        # A name without its singer is the most heard song of this name.
        for (name, artist), i in same_name.items():
            others = [(all_[j][2], j) for (n, singer), j in same_name.items() if n == name and singer] if not artist else []
            if others: group[root(i)] = root(max(others)[1])
        members = collections.defaultdict(list)
        for i in range(len(all_)): members[root(i)].append(i)
        for own in members.values():
            named = collections.Counter(all_[i][1] for i in own if all_[i][1])
            if not named: out["no known song"] += len(own); continue
            out["named by another recording with the same notes"] += sum(not all_[i][1] for i in own)
            style = max(("pop", "jazz"), key=lambda s: sum(all_[i][0] == s for i in own)); name, artist = max(named, key=lambda n: (named[n], n[1] is not None, max(all_[i][2] for i in own if all_[i][1] == n)))
            # The words ask for the most viewed. Deezer's rank stands in for that; it knows less of jazz.
            if max(all_[i][2] for i in own if all_[i][1]) < (20000 if style == "jazz" else 100000): out["a song that is hardly heard"] += len(own); continue
            title = name + (", " + artist if artist else "")
            tune = standard.get(tuple(songs.words(name))) if style == "jazz" else None
            title = tune or title
            if title in {t for s, t in tunes_ if s != style}: title += " (" + style + ")"
            much[(style, title)] = max([much[(style, title)]] + [all_[i][2] for i in own if all_[i][1]])
            for i in own: tunes_[(style, title)].append((level(all_[i][5]), all_[i][3], all_[i][4], all_[i][5], all_[i][6], 0))
        tune_of = {own[4]: tune for tune, all_own in tunes_.items() for own in all_own}
        for x in inner:
            tune = tune_of.get(x["like"])
            if tune and x["video"] not in gone and x["player"] not in {own[1] for own in tunes_[tune]}:
                a = np.load(folder + "piast/cut/" + x["id"] + ".npy"); tunes_[tune].append((level(a), x["player"], x["video"], a, x["id"], x["start"])); out["found in long videos"] += 1
        print("PIAST", {k: out[k] for k in ("no known song", "a song that is hardly heard", "named by another recording with the same notes", "found in long videos")})
        left = out
        more = json.load(open(folder + "same.json")) if os.path.exists(folder + "same.json") else {}
        for (style, title), own in tunes_.items():
            # Of each player one recording, the easiest; pop from the easiest arrangement on, jazz from the best known pianist on.
            own.sort(key=lambda x: x[0]); once = set(); own = [x for x in own if not (x[1] in once or once.add(x[1]))]
            if style == "jazz": own.sort(key=lambda x: -fans.get(x[1], 0))
            out["more than eight, or the same player again"] += len(tunes_[(style, title)]) - len(own[:8])
            tunes.setdefault(style, []).append((int(own[0][0]), -much[(style, title)], title)); levels[style + "/" + title] = own[0][0]
            for lv, player, video, a, name, start in own[:8]:
                add(style, title, player, video, a, name, start)
                for number, file in enumerate(more.get(name, [])[:4]):
                    b = strokes(open(folder + "aria/" + file + ".mid", "rb").read())
                    if b is not None: add(style, title, "Pianist " + "ABCD"[number], None, b, "Aria_" + file, ground=name, isNamed=False)
        order, taken = sorted((p for p in count if count[p] > 1), key=lambda p: (levels.get(p, 99), p)), []
        # Of several copies of a piece among the user's own scores one stands in the list, the one with the most recordings; the others keep theirs on their own page.
        same = {p: {e["id"] for e in head if e["piece"] == p} for p in order if p.startswith("own-")}
        for p in sorted(same, key=lambda p: (-len(same[p]), p)):
            if any(len(same[p] & same[q]) >= 0.5 * len(same[p]) for q in taken): order.remove(p)
            else: taken.append(p)
        print("more than eight, or the same player again", left["more than eight, or the same player again"])
    rest = dict(order=order, levels={p: levels.get(p, 0) for p in order} | {p: level for p, level in levels.items() if "/" in p}, tunes={style: [title for *_, title in sorted(own)] for style, own in tunes.items()})
    top = json.dumps(dict(performances=head, **rest), ensure_ascii=False, separators=(",", ":")).encode(); base = 8 + len(top)
    for _ in range(3):   # the places in the file depend on the length of the head
        top = json.dumps(dict(performances=[dict(e, offset=e["offset"] + base) for e in head], **rest), ensure_ascii=False, separators=(",", ":")).encode(); base = 8 + len(top)
    top = json.dumps(dict(performances=[dict(e, offset=e["offset"] + base) for e in head], **rest), ensure_ascii=False, separators=(",", ":")).encode()
    assert 8 + len(top) == base
    with open(folder + ("Candidates" + part.replace("id:", "") + ".data" if what == "all" else "Performances.data"), "wb") as out: out.write(b"PRF1" + struct.pack("<I", len(top)) + top); [out.write(b) for b in blobs]
    print(what, len(head), "performances of", len(count), "pieces and", {s: (len(v), sum(e.get("style") == s for e in head)) for s, v in tunes.items()}, "tunes and recordings without a score,", len(order), "with two or more,", sum(e.get("video") is not None for e in head), "with a video,", (base + at) // 1000, "kB; left out", dict(lost))
if __name__ == "__main__": main()
