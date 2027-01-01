#!/usr/bin/env python3
"""Packs performances for the app: Performances.data, read by Performances.swift.
   make.py all FOLDER       every candidate that may be taken, for lay-performances
   make.py all FOLDER alone  the pieces that the score they were given to does not hold, each under its own name (`alone`), for lay-performances once more
   make.py chosen FOLDER    of those that fit their score, all whose player is known, the most heard first, a second one by the same player behind the others
   The second also takes jazz and pop, without a score. Classical pieces that the app has no score of stand on the best known recording that most others agree with ("classical/...").
   A file over 95 MB goes on in Performances-2.data and so on: GitHub takes none over 100 MB.
FOLDER holds candidates.json, heard.jsonl, names.json, shares.tsv, levels.json and the sources: raw.zip (PianoCoRe), majeppa/, pijama/ with pijama.csv."""
import collections, csv, glob, json, lzma, os, re, string, struct, sys, unicodedata, zipfile
import numpy as np
from symusic import Score
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__))); sys.dont_write_bytecode = True
import songs
# Where a source names the composer as the player, it does not know the player.
COMPOSERS = "Ludwig van Beethoven, Johann Sebastian Bach, Frédéric Chopin, Claude Debussy, Franz Schubert, Robert Schumann, Wolfgang Amadeus Mozart, Franz Liszt, Erik Satie, Johannes Brahms, Joseph Haydn, Felix Mendelssohn, Edvard Grieg, Maurice Ravel, Domenico Scarlatti, Pyotr Ilyich Tchaikovsky, Muzio Clementi, Friedrich Burgmüller, Antonín Dvořák, George Frideric Handel, Gabriel Fauré, Isaac Albéniz, Modest Mussorgsky, Alexander Scriabin".split(", ")
KINDS = {"piano_teacher": "teacher", "virtuoso": "concert pianist", "child_professional": "young pianist"}

def downs(score):
    """from which second to which the pedal is down"""
    return np.array(sorted((p.time, p.time + p.duration) for t in score.tracks for p in t.pedals)).reshape(-1, 2)

def deaf(downs, seconds):
    """Whether the program did not hear the pedal: it writes it down as held for more than eight seconds, again and again. Measured on 54 recordings with known pedal: where this is a fifth of the time, the lengths are wrong."""
    long = downs[:, 1] - downs[:, 0] if len(downs) else np.zeros(1); return bool(long[long > 8].sum() >= 0.2 * max(1, seconds))

def beside(b, a, width=8):
    """the notes of `b`, another writing down of the recording `a`, in the seconds of `a`; nothing where they do not meet"""
    keys = {int(k): a[a[:, 1] == k, 0] for k in np.unique(a[:, 1])}; found, asked = [], 0
    for begin in np.arange(b[0, 0], b[-1, 0], width / 2):
        part = b[(b[:, 0] >= begin) & (b[:, 0] < begin + width)]; apart = [keys[int(k)] - on for on, k in part[:, :2] if int(k) in keys]
        if len(part) < 15 or not apart: continue
        apart = np.sort(np.concatenate(apart)); to = np.searchsorted(apart, apart + 0.05); i = int(np.argmax(to - np.arange(len(apart)))); asked += 1
        if to[i] - i > 0.45 * len(part): found.append((begin + width / 2, float(np.median(apart[i:to[i]]))))
    if len(found) < 0.5 * asked or not found: return None
    x, y = np.array(found).T; near = np.abs(y - np.sort(y)[(len(y) - 1) // 2]) < 3; b = b.copy(); b[:, 0] += np.interp(b[:, 0], x[near], y[near]); b = b[(b[:, 0] > a[0, 0] - 1) & (b[:, 0] < a[-1, 0] + 2)]; b = b[np.lexsort((b[:, 1], b[:, 0]))]
    near = sum(int(k) in keys and np.abs(keys[int(k)] - on).min() < 0.08 for on, k in b[:, :2]); return b if near >= 0.6 * max(len(b), len(a)) else None

def mixed(a, others):
    """`a` with the mean loudness and length of what other programs wrote down of the same recording: each errs elsewhere. On 14 with known keys the loudness of a bar is wrong by a quarter less. `others`: (notes in the seconds of `a`, whether the pedal was heard)"""
    loud, long, number, longs = a[:, 2].copy(), np.log(np.maximum(a[:, 3], 0.02)), np.ones(len(a)), np.ones(len(a))
    for b, heard in others:
        place = lambda x: x[:, 1] * 1e5 + x[:, 0]   # each key on a stretch of its own
        order = np.argsort(place(b)); at = place(b)[order]; mine = place(a); i = np.clip(np.searchsorted(at, mine), 1, len(at) - 1); i -= mine - at[i - 1] < at[i] - mine
        near = np.abs(at[i] - mine) < 0.06; own = order[i[near]]
        if near.sum() < 0.5 * len(a): continue
        loud[near] += b[own, 2] + np.median(a[near, 2] - b[own, 2]); number[near] += 1
        if heard: long[near] += np.log(np.maximum(b[own, 3], 0.02)); longs[near] += 1
    a = a.copy(); a[:, 2] = np.clip(np.round(loud / number), 1, 127); a[:, 3] = np.where(longs > 1, np.exp(long / longs), a[:, 3]); return a

# Recordings of which the program did not hear the pedal.
unheard = set()

def strokes(data, pedal=True, name=None):
    """second, key, velocity, length of each note; with `pedal`, the pedal holds it on until it comes up or the key is struck again, as with the user's own notes in the app"""
    score = Score.from_midi(data).to("second"); parts = [t.notes.numpy() for t in score.tracks if len(t.notes) and t.name != "melody"]
    if not parts: return None
    a = np.concatenate([np.c_[p["time"], p["pitch"], p["velocity"], p["duration"]] for p in parts]); a = a[np.lexsort((a[:, 1], a[:, 0]))]
    down = downs(score) if pedal else []
    if pedal and deaf(down, a[-1, 0] - a[0, 0]): unheard.add(name)
    if len(down):
        end = a[:, 0] + a[:, 3]; i = np.searchsorted(down[:, 0], end, "right") - 1; up = np.where(i >= 0, down[np.maximum(i, 0), 1], 0)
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
    """(tune, pianist, video, second at which it begins, file) of the tunes; of each pianist the live recordings behind the others"""
    tunes = collections.defaultdict(list)
    for r in csv.DictReader(open(folder + "pijama/pijama.csv")):
        title = re.sub(r"\s*[\(\[].*?[\)\]]", "", r["title"]); title = re.sub(r"\s+-\s+(live|take|remaster|solo|alt|vers|bonus).*$", "", title, flags=re.I).strip()
        key = globals()["key"](title); path = folder + "pijama/" + r["midi_filepath"].replace("data/midi/", "x/midi_kong/")
        if key and os.path.exists(path) and not re.search(r"medley|improvisation|blues in|^blues$|untitled|intro$|/", title, re.I):
            tunes[key].append((title, r["artist"], r["youtube_url"].split("v=")[-1][:11], float(r["performance_start_sec"] or 0), path, r["recording_condition"], r["id"]))
    for key, own in sorted(tunes.items()):
        title = collections.Counter(one[0] for one in own).most_common(1)[0][0]
        for one in sorted(own, key=lambda one: one[5] == "live"): yield title, *one[1:5], one[6]

# No solo of one song: accompaniments, medleys, hours of background music, lessons, several players.
OTHER = re.compile(r"\bMR\b.*(?:반주|inst|악보)|반주|accompaniment|backing track|karaoke|medley|collection|\btop ?\d+|tribute|mixture of|\d+ [\w ]{0,20}(?:songs|themes)\b|compilation|모음|연속재생|\d+ ?hours?\b|(?:music|piano|for|to) (?:relax|sleep|stud)|(?:relax|sleep|heal|study)ing (?:piano|music)|music (?:playlist|mix)|live ?stream|lesson|how to (?:play|compose)|\bduets?\b|\bduo\b|\b(?:4|four|3|three) hands|full orchestra|improvisation|mashup|mini album|beginner course|every .* song|\d+ songs|anime songs on|easy to|harder\b|the larger|impossible", re.I)
CLASSICAL = re.compile(r"beethoven|\bbach\b|chopin|debussy|schubert|schumann|mozart|liszt|satie|brahms|haydn|mendelssohn|grieg|\bravel\b|scarlatti|tchaikovsky|clementi|burgm|rachmaninoff|pachelbel|vivaldi|handel|scriabin|czerny", re.I)
def pop(folder, lost=collections.Counter()):
    """(style, (song, artist), how much it is heard, pianist, video, notes, id) of the recordings of PIAST that are one song by one player; no name where Deezer knows no song that the video's title names"""
    asked, tags = json.load(open(folder + "piast/titles.json")), {x["track_id"]: ", ".join(x["tag"]).lower() for x in json.load(open(folder + "piast/yt_text.json"))}
    found = {x["id"]: x["found"] for x in map(json.loads, open(folder + "songs.jsonl"))}
    # A channel whose titles never name another musician, a film or a game plays its own pieces, under names that known songs have, too.
    covering = {own[1] for video, own in asked.items() if own and (songs.song(own[0], found.get(video, []), own[1]) or [0] * 4)[3]}
    for video, own in sorted(asked.items()):
        path, tag = folder + "piast/midi/" + video + ".mid", tags.get(video, "")
        if not own: lost["video gone"] += 1; continue
        if OTHER.search(own[0]): lost["accompaniment, medley, lesson, hours of music, several players"] += 1; continue
        if CLASSICAL.search(own[0]): lost["classical piece"] += 1; continue
        a = strokes(open(path, "rb").read(), name="PIAST_" + video) if os.path.exists(path) else None
        if a is None: lost["no notes"] += 1; continue
        if len(a) < 50: lost["fewer than 50 notes"] += 1; continue
        named = songs.song(own[0], found.get(video, []), own[1], covers=own[1] in covering); lost["asked"] += 1
        if named:
            name, artist = (songs.latin(x) if x else x for x in named[:2]); far = named[0][0] > "\u2e80"
            # Deezer knows less of Korea and Japan: a fifth of the others' rank says as much there.
            if name and name.isupper() and len(name.split()) > 2: name = string.capwords(name)
            named = (name.strip()[:1].upper() + name.strip()[1:], artist and artist.strip(), named[2] * (5 if far else 1)) if name else None
            if named and re.search(r"[\u2e80-\uffef]", named[0]): lost["song without a name in Latin letters"] += 1; named = None
        yield "jazz" if re.search(r"jazz|ragtime|swing|bossa|stride|blues", tag) and not re.search(r"\bpop\b|k-pop|anime|soundtrack", tag) else "pop", named and named[:2], named[2] if named else 0, re.sub(r" - Topic$|VEVO$", "", own[1]).strip(), video, a, "PIAST_" + video

def alone(candidates, shares):
    """Recordings of a piece that the score of this name or number does not hold: it has only a part, as the aria of the Goldberg Variations, or another version. Fewer than half of those that were laid on it fit.
    They stand under the collection's own name, on one of them, like the pieces without a score. One that does not fit where the others do was written down badly and stays out."""
    fit = {i for (piece, i), own in shares.items() if not piece.startswith("classical/") and own[0] >= 0.85 and own[1] >= 0.6}; laid = collections.defaultdict(set)
    for c in candidates:
        if c.get("alone") and c["alone"] != c["piece"] and (c["piece"], c["id"]) in shares: laid[c["alone"]].add(c["id"])
    out = {}
    for c in candidates:
        own = laid.get(c.get("alone"))
        if own and len(own & fit) < len(own) / 2 and c["id"] not in fit: out.setdefault((c["alone"], c["id"]), dict(c, piece=c["alone"], refined=c.get("refined") or c.get("good"), part=False))
    return list(out.values())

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
    unheard.update(x["id"] for x in inner if x.get("pedal") is False)
    candidates += [dict(piece=("classical/" if x["style"] else "") + x["piece"], id=x["id"], player=x["player"], video=x["video"], start=x["start"], year=None, seconds=0, path=None, double=None, refined=True, file=folder + "piast/cut/" + x["id"] + ".npy") for x in inner if x["style"] in (None, "classical")]
    every = candidates
    gone = {v for f in ("videos.json", "piast/titles.json") if os.path.exists(folder + f) for v, own in json.load(open(folder + f)).items() if own is None}
    for c in candidates:
        if c["video"] in gone: c["video"] = None
    ground = {}
    if only.startswith("id:"):
        ground = {f[0]: f[1] for f in (line.split("\t") for line in open(folder + "shares.tsv")) if f[0].startswith("classical/") and f[2:5] == ["1.000"] * 3}
        candidates = [c for c in candidates if c["id"].startswith(only[3:])]; more = {c["piece"] for c in candidates}; candidates += [c for c in every if ground.get(c["piece"]) == c["id"] and c["piece"] in more]; only = ""
    for line in open(folder + "heard.jsonl"): r = json.loads(line); heard["PERiScoPe_" + r["id"]] = r
    names = json.load(open(folder + "names.json")) if os.path.exists(folder + "names.json") else {}
    levels = json.load(open(folder + "levels.json")); fans = json.load(open(folder + "fans.json")) if os.path.exists(folder + "fans.json") else {}
    plain = lambda text: re.sub(r"[^a-z]", "", unicodedata.normalize("NFKD", text).encode("ascii", "ignore").decode().lower()); composers = {plain(c) for c in COMPOSERS}
    shares = {}
    if what == "chosen" or only == "alone":
        for line in open(folder + "shares.tsv"):
            f = line.rstrip("\n").split("\t")
            if len(f) == 9: shares[(f[0], f[1])] = (float(f[2]), float(f[3]), float(f[4]), float(f[7]), float(f[8]))   # the last two: from which second to which the piece sounds
    others = alone(candidates, shares); print("not in the score of their name:", len(others), "recordings of", len({c["piece"] for c in others}), "pieces")
    candidates = others if only == "alone" else candidates + others; only = "" if only == "alone" else only
    # What fits another number of its set better belongs there.
    named_ = collections.defaultdict(list); given = {(c["piece"], c["id"]) for c in candidates}
    for c in candidates: named_[c["id"]].append(c)
    moved = [dict(named_[i][0], piece=p) for p, i in shares if (p, i) not in given and i in named_] if what == "chosen" else []; candidates += moved
    if moved: print("moved to another number of the set:", len(moved), "recordings of", len({c["piece"] for c in moved}), "pieces")
    half = lambda piece: re.search(r"-(prelude|fugue)$", piece)
    raw = zipfile.ZipFile(folder + "raw.zip"); inside = {n.removeprefix("PianoCoRe/raw/"): n for n in raw.namelist() if n.endswith(".mid")} if os.path.exists(folder + "raw.zip") else {}
    majeppa = {os.path.basename(f)[:-4]: f for f in glob.glob(folder + "majeppa/**/*.mid", recursive=True)}
    pieces = collections.defaultdict(list)
    for c in candidates: pieces[c["piece"]].append(c)
    head, blobs, at, lost, first, notes_, much_ = [], [], 0, collections.Counter(), {}, [], {}
    for piece, all_ in sorted(pieces.items()):
        if not piece.startswith(only): continue
        # The same recording from two collections: one has the video, the other how much it is heard.
        groups = collections.defaultdict(list)
        for c in all_: groups[c["double"] or c["path"] or c["id"]].append(c)
        takes = []
        for group in groups.values():
            lead = next((c for c in group if c["video"]), None) or next((c for c in group if (piece, c["id"]) in shares), group[0]); known = [heard[c["id"]] for c in group if c["id"] in heard]
            player = next((c["player"] for c in group if c["player"]), "") or names.get(lead["video"] or "", "")
            years = [int(y) for y in [lead["year"]] + [k["year"] for k in known] if y and y.isdigit() and int(y) > 1900]
            takes.append(dict(lead, player=player, rank=max([k["rank"] or 0 for k in known], default=None), year=min(years, default=None), mates=[c for c in group if c["path"]], better=sorted((c for c in group if c["path"] and c is not lead and (c.get("exact") or 0) > (lead.get("exact") or 0) + 0.02), key=lambda c: -c["exact"]) if lead["path"] else [], named=lead["id"][:3] not in ("MAJ", "Gia", "Ari", "LON")))
        ranks = sorted(t["rank"] for t in takes if t["rank"]); middle = ranks[len(ranks) // 2] if ranks else 1
        # The best known pianists first: those who follow them, and how much the recording is heard, count alike. A name may belong to somebody else as well; then the recording is hardly heard.
        for t in takes:
            if plain(t["player"]) in composers: t["player"] = ""
            t["order"] = np.log1p(fans.get(t["player"], 0)) + np.log1p(t["rank"] if t["rank"] is not None else middle)
        # Among those that are followed and heard alike (to a tenth in the logarithm), the one of which more notes were found on the score.
        takes.sort(key=lambda t: (not t["named"], -round(float(t["order"]), 1), -round(shares.get((piece, t["id"]), (0,))[0], 2) if what == "chosen" else 0, not t["video"]))
        if what == "chosen":
            bare = piece.startswith("classical/")   # beside another recording, not beside a score: both have their mistakes
            fits = [t for t in takes if (shares.get((piece, t["id"]), (0, 0, 0))[0] >= (0.8 if bare else 0.85) and shares[(piece, t["id"])][1] >= 0.6 and (shares[(piece, t["id"])][2] >= 0.6 or not bare and not piece.startswith("own-")))]
            lead = [t for t in fits if bare and shares[(piece, t["id"])][:3] == (1, 1, 1)][:1]
            lost["does not fit"] += len(takes) - len(fits); once, takes = set(), []
            for t in fits:
                name = re.sub(r"[^a-z]", "", t["player"].lower())
                if t["player"]: takes.append(dict(t, again=name in once)); once.add(name)
            takes.sort(key=lambda t: t["again"])
            # Where fewer than three are known by name, recordings of players whom the source does not name.
            for number, t in enumerate([t for t in fits if not t["player"]][:max(0, (5 if piece.startswith("own-") else 3) - len(once))]): takes.append(dict(t, player="Pianist " + "ABCDE"[number], named=False, again=False))
            if lead and lead[0]["id"] not in {t["id"] for t in takes}: takes.append(dict(lead[0], player="Pianist", named=False, again=False))
            # The page opens with eight, five of them with a video where there are so many.
            seen = [t for t in takes if t["video"] and not t["again"]][:5]; ahead = sorted(seen + [t for t in takes if t not in seen][:8 - len(seen)], key=takes.index); takes = ahead + [t for t in takes if t not in ahead]
            takes.sort(key=lambda t: bool(lead) and t["id"] != lead[0]["id"])   # the one that all others lie on opens the page
        else:
            some = [t for t in takes if t["video"] or t["player"]]
            nameless = [t for t in takes if not t["video"] and not t["player"]]; nameless = [t for t in nameless if t.get("refined") or t["id"] == ground.get(piece)] or (nameless if piece.startswith("classical/") and not some else [])
            takes = some + (nameless[:40 if piece.startswith("own-") else 10] if len({t["player"] for t in some}) < 6 else [])
        begun = len(head)
        for t in takes:
            if t.get("file"): data = open(t["file"], "rb").read() if os.path.exists(t["file"]) else None
            elif t["id"].startswith("MAJEPPA_"): data = open(majeppa[t["id"][8:]], "rb").read() if t["id"][8:] in majeppa else None
            else: data = raw.read(inside[t["path"]]) if t["path"] in inside else None
            try: a = np.load(t["file"]) if t.get("file", "").endswith(".npy") else strokes(data, name=t["id"]) if data else None
            except Exception: a = None
            if a is None or len(a) < 20: lost["no notes"] += 1; continue
            if data:
                # The same recording is often there twice, written down by two programs: the notes of the one that finds more, in the seconds of the one that has the video.
                kept = t
                for c in t["better"]:
                    b = strokes(raw.read(inside[c["path"]]), name=c["id"]) if c["path"] in inside else None; b = beside(b, a) if b is not None and len(b) > 20 else None
                    if b is None: lost["better notes that do not meet"] += 1; continue
                    if c["id"] in unheard and t["id"] not in unheard: continue
                    a = b; kept = c; lost["better notes taken"] += 1
                    if c["id"] not in unheard: unheard.discard(t["id"])
                    break
                if what == "chosen" and len(t["mates"]) > 1:
                    cache = folder + "mixed/" + t["id"] + ".npy"
                    if not os.path.exists(cache):
                        others = []
                        for c in sorted((c for c in t["mates"] if c is not kept and c["id"] != kept["id"] and c["path"] in inside), key=lambda c: (c["id"].split("_")[0] == kept["id"].split("_")[0], -(c.get("exact") or 0)))[:3]:
                            b = strokes(raw.read(inside[c["path"]]), name=c["id"]); b = beside(b, a) if b is not None and len(b) > 20 else None
                            if b is not None: others.append((b, c["id"] not in unheard))
                        os.makedirs(folder + "mixed", exist_ok=True); np.save(cache, mixed(a, others) if others else a)
                    a = np.load(cache); lost["with the mean of several programs"] += 1
                if a[0, 0] < 0: t["start"] = (t.get("start") or 0) + float(a[0, 0]); a[:, 0] -= a[0, 0]
            # Prelude and fugue in one recording: the part that is asked for.
            if what == "chosen" and (half(piece) or t.get("part")) and shares[(piece, t["id"])][2] < 0.85:
                begin, end = shares[(piece, t["id"])][3:]; begin = max(0, begin - 0.5); a = a[(a[:, 0] >= begin) & (a[:, 0] <= end + 0.1)].copy(); a[:, 0] -= begin; t["start"] = (t.get("start") or 0) + begin
            blob = packed(a, 0); entry = dict(piece=piece, id=t["id"], player=t["player"] or KINDS.get(t.get("level"), ""), seconds=round(float((a[:, 0] + a[:, 3]).max()), 1), offset=at, length=len(blob))
            if t["year"]: entry["year"] = t["year"]
            if t["video"]: entry.update(video=t["video"], start=round(t.get("start") or 0, 1))
            if not t["named"]: entry["isNamed"] = False
            if t["id"] in unheard: entry["pedal"] = False
            first.setdefault(piece, a); notes_.append(a); head.append(entry); blobs.append(blob); at += len(blob)
        if piece.startswith("classical/") and len(head) > begun:
            own = head[begun:]; lead = 0
            if what == "all":
                rows_ = [grams(a) for a in notes_[-len(own):]]; agree = lambda i: sum(len(rows_[i] & r) > 0.1 * min(len(rows_[i]), len(r)) for r in rows_)
                lead = next((i for i in range(len(own)) if own[i]["id"] == ground.get(piece)), None) if ground else next((i for i in range(len(own)) if agree(i) > len(own) / 2 and own[i].get("pedal") is not False), max(range(len(own)), key=agree))
            much_[piece] = max((t["rank"] or 0 for t in takes), default=0)
            for e in own: e.update(piece=piece[10:], style="classical", **({} if e is own[lead] else {"ground": own[lead]["id"]}))
        notes_.clear()
    count = collections.Counter(e["piece"] for e in head if "style" not in e); order = sorted((p for p in count if count[p] > 1), key=lambda p: (levels.get(p, 99), p))
    tunes = {}
    if what == "chosen":
        import hard
        reckon = hard.learn(*hard.known(folder + "Candidates.data", levels, shares)[:2]); level = lambda a: round(float(reckon(hard.features(a))[0]), 1)
        for piece in order:
            if piece.startswith("own-"): levels[piece] = level(first[piece])
        graded = json.load(open(folder + "levels-none.json"))
        for piece, much in much_.items():
            levels[piece] = graded.get(piece, None) or level(first[piece]); tunes.setdefault("classical", []).append((int(levels[piece]), -much, piece[10:]))
        def add(style, title, player, video, a, name, start=0, **more):
            nonlocal at
            blob = packed(a, 0); head.append(dict(piece=title, id=name, player=player, seconds=round(float((a[:, 0] + a[:, 3]).max()), 1), offset=at, length=len(blob), style=style, **(dict(video=video, start=start) if video else {}), **({"pedal": False} if name in unheard else {}), **more)); blobs.append(blob); at += len(blob)
        tunes_, much = collections.defaultdict(list), collections.Counter()
        for title, player, video, start, path, number in jazz(folder):
            a = strokes(open(path, "rb").read(), name="PiJAMA_" + number)
            if a is not None: a = a[a[:, 0] > start - 0.5]   # its notes count from the video's beginning; before the start somebody speaks or claps
            if a is None or len(a) < 100: lost["jazz without notes"] += 1; continue
            tunes_[("jazz", title)].append((level(a), player, None if video in gone else video, a, "PiJAMA_" + number, 0))
        standard = {tuple(songs.words(title)): title for _, title in tunes_}; heard_ = {x["id"]: x["found"] for x in map(json.loads, open(folder + "standards.jsonl"))} if os.path.exists(folder + "standards.jsonl") else {}
        for _, title in tunes_: much[("jazz", title)] = max([rank for name, _, _, rank in heard_.get(title, []) if songs.words(re.sub(r"\s*[\(\[].*", "", name)) == songs.words(title)], default=0)
        # Recordings with the same rows of notes are one song, whatever the videos are called, and those of the same name are one.
        out = collections.Counter(); all_ = list(pop(folder, out)); print("PIAST", dict(out)); rows = [grams(a) for *_, a, _ in all_]; where = collections.defaultdict(list); group = list(range(len(all_)))
        # What a player begins or ends every video with is no part of the song.
        by_player = collections.defaultdict(set)
        for i, own in enumerate(rows):
            if all_[i][1]: [by_player[(all_[i][3], g)].add(tuple(songs.words(all_[i][1][0]))) for g in own]
        rows = [{g for g in own if len(by_player.get((all_[i][3], g), ())) < 3} for i, own in enumerate(rows)]; del by_player
        def root(i):
            while group[i] != i: i = group[i]
            return i
        for i, own in enumerate(rows): [where[g].append(i) for g in own]
        links = []
        for i, own in enumerate(rows):
            for j, n in collections.Counter(j for g in own for j in where[g] if j < i).items():
                # Two names stay two songs, unless it is the same arrangement; one without a name belongs to the named one that it shares most with.
                a, b = (j, i) if all_[i][1] else (i, j)
                if all_[b][1] and n > (0.5 if all_[a][1] else 0.12) * max(20, min(len(own), len(rows[j]))): links.append((n, a, b))
        joined = set()
        for n, a, b in sorted(links, reverse=True):
            if all_[a][1] or a not in joined: group[root(a)] = root(b); joined.add(a)
        same_name = {}
        for i, x in enumerate(all_):
            if x[1]: name = (tuple(songs.words(re.sub(r"^(?:the|an?) ", "", x[1][0], flags=re.I))), tuple(songs.words(x[1][1] or ""))); group[root(i)] = root(same_name.setdefault(name, i))
        # A name without its singer is the most heard song of this name, if the title says no more: "Mario - Peaches" is another one.
        titles = json.load(open(folder + "piast/titles.json"))
        def is_bare(i): return len(songs.words(songs.asked(titles[all_[i][4]][0]))) <= len(songs.words(all_[i][1][0]))
        for (name, artist), i in same_name.items():
            others = [(all_[j][2], j) for (n, singer), j in same_name.items() if n == name and singer] if not artist and is_bare(i) else []
            if others: group[root(i)] = root(max(others)[1])
        members = collections.defaultdict(list)
        for i in range(len(all_)): members[root(i)].append(i)
        # A jazz tune is as well known as its most heard recording, whoever is named beside it: "As Time Goes By, Herman Hupfeld"; and one that a known pianist has recorded is known.
        best = collections.Counter()
        for _, x, rank, *_ in all_:
            if x: best[tuple(songs.words(x[0]))] = max(best[tuple(songs.words(x[0]))], rank)
        for own in members.values():
            named = collections.Counter(all_[i][1] for i in own if all_[i][1])
            if not named: out["no known song"] += len(own); continue
            out["named by another recording with the same notes"] += sum(not all_[i][1] for i in own)
            style = max(("pop", "jazz"), key=lambda s: sum(all_[i][0] == s for i in own)); name, artist = max(named, key=lambda n: (named[n], n[1] is not None, max(all_[i][2] for i in own if all_[i][1] == n)))
            # The words ask for the most viewed. Deezer's rank stands in for that; it knows less of jazz.
            if style == "pop" and max(all_[i][2] for i in own if all_[i][1]) < 100000 or style == "jazz" and tuple(songs.words(name)) not in standard and best[tuple(songs.words(name))] < 20000: out["a song that is hardly heard"] += len(own); continue
            title = name + (", " + artist if artist else "")
            tune = standard.get(tuple(songs.words(name))) if style == "jazz" else None
            title = tune or title
            if title in {t for s, t in tunes_ if s != style}: title += " (" + style + ")"
            much[(style, title)] = max([much[(style, title)]] + [all_[i][2] for i in own if all_[i][1]])
            for i in own: tunes_[(style, title)].append((level(all_[i][5]), all_[i][3], all_[i][4], all_[i][5], all_[i][6], 0))
        tune_of = {own[4]: tune for tune, all_own in tunes_.items() for own in all_own}
        for x in inner:
            tune = tune_of.get(x["like"])
            if tune and (not x["player"] or x["player"] not in {own[1] for own in tunes_[tune]}):
                a = np.load(folder + "piast/cut/" + x["id"] + ".npy"); tunes_[tune].append((level(a), x["player"] or "Pianist", None if x["video"] in gone else x["video"], a, x["id"], x["start"])); out["found in long videos"] += 1
        print("PIAST", {k: out[k] for k in ("no known song", "a song that is hardly heard", "named by another recording with the same notes", "found in long videos")})
        more = json.load(open(folder + "same.json")) if os.path.exists(folder + "same.json") else {}
        for (style, title), own in tunes_.items():
            # Pop from the easiest arrangement on, jazz from the best known pianist on; a second recording by the same player behind all others.
            own.sort(key=lambda x: x[0]); easiest = own[0][0]
            if style == "jazz": own.sort(key=lambda x: -fans.get(x[1], 0))
            once = set(); again = [x for x in own if x[1] in once or once.add(x[1])]; own = [x for x in own if not any(x is y for y in again)] + again
            tunes.setdefault(style, []).append((int(easiest), -much[(style, title)], title)); levels[style + "/" + title] = easiest
            for lv, player, video, a, name, start in own:
                add(style, title, player, video, a, name, start, **({"isNamed": False} if player == "Pianist" else {}))
                for number, file in enumerate(more.get(name, [])[:4]):
                    b = strokes(open(folder + "aria/" + file + ".mid", "rb").read())
                    if b is not None: add(style, title, "Pianist " + "ABCD"[number], None, b, "Aria_" + file, ground=name, isNamed=False)
        order, taken = sorted((p for p in count if count[p] > 1), key=lambda p: (levels.get(p, 99), p)), []
        # Of several copies of a piece among the user's own scores one stands in the list, the one with the most recordings; the others keep theirs on their own page.
        same = {p: {e["id"] for e in head if e["piece"] == p} for p in order if p.startswith("own-")}
        for p in sorted(same, key=lambda p: (-len(same[p]), p)):
            if any(len(same[p] & same[q]) >= 0.5 * len(same[p]) for q in taken): order.remove(p)
            else: taken.append(p)
    rest = dict(order=order, levels={p: levels.get(p, 0) for p in order} | {p: level for p, level in levels.items() if "/" in p}, tunes={style: [title for *_, title in sorted(own)] for style, own in tunes.items()})
    text = lambda head: json.dumps(dict(performances=head, **rest), ensure_ascii=False, separators=(",", ":")).encode()
    files = [[]]; room = 95_000_000 - len(text(head)) * 11 // 10 if what == "chosen" else 1 << 40
    for e, blob in zip(head, blobs):
        if room < len(blob): files.append([]); room = 95_000_000
        room -= len(blob); files[-1].append(blob)
        if len(files) > 1: e.update(part=len(files)); e["offset"] = 95_000_000 - room - len(blob)
    base = 0
    for _ in range(4):   # the places in the first file depend on the length of the head
        top = text([e if "part" in e else dict(e, offset=e["offset"] + base) for e in head]); base = 8 + len(top)
    assert top == text([e if "part" in e else dict(e, offset=e["offset"] + base) for e in head])
    name = folder + ("Candidates" + part.replace("id:", "") if what == "all" else "Performances")
    for number, own in enumerate(files, 1):
        with open(name + ("-%d" % number if number > 1 else "") + ".data", "wb") as out: out.write(b"PRF1" + struct.pack("<I", len(top)) + top if number == 1 else b""); out.writelines(own)
    print(what, len(head), "performances of", len(count), "pieces and", {s: (len(v), sum(e.get("style") == s for e in head)) for s, v in tunes.items()}, "tunes and recordings without a score,", len(order), "with two or more,", sum(e.get("video") is not None for e in head), "with a video,", (base + at) // 1000, "kB in", len(files), "files; left out", dict(lost))
if __name__ == "__main__": main()
