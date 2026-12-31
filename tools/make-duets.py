#!/usr/bin/env python3
"""Music with a partner, for "Playing with others".   make-duets.py OUT.duets --songs LIEDER SONGS.json.gz Songs.scores [--hymns PARTS_FOLDER parts.json.gz Parts.scores]
[--duets FOLDER duets.json] [--timing SWD_FOLDER]

LIEDER: a copy of https://github.com/OpenScore/Lieder (CC0). PARTS_FOLDER: hymns and chorales, two voices on each staff.
duets.json: the scores with a piano, as {file: {"title", "composer", "source", "licence", "kind", "tempo", "partner": "the violin"}}; a file is looked for in FOLDER, or where its whole path says.
"kind": "duet" for four hands, "sonata" for one instrument and piano, "song" for a voice and piano, "trio" for a piano with two to four others. "id": where the piece has one of its own;
"begins": true where it was written for those who begin to play with another one. "known": it goes in only where some of it is no harder than this level.
SWD_FOLDER: ann_audio_measure of the Schubert Winterreise Dataset (https://zenodo.org/records/10839767, CC BY 3.0): when each bar begins in nine recordings.
OUT.duets: "DUE1", the length of the list, the list as JSON, then the parts of each score as MusicXML, packed with LZMA (xz) for iOS's own unpacker.

Of each piece the list says which bars go with a level, where the partner enters, rests, slows down and holds, and which notes both have at the same time:
the app chooses by it without a score being opened."""
import argparse, collections, glob, gzip, json, lzma, pathlib, re, struct, sys, zipfile
import xml.etree.ElementTree as ET

Q = 480
KEEP = {"note", "backup", "forward", "attributes", "direction", "sound"}

def opened(path):
    data = pathlib.Path(path).read_bytes()
    if data[:2] == b"PK":
        z = zipfile.ZipFile(path)
        name = next(e for e in ET.fromstring(z.read("META-INF/container.xml")).iter() if e.tag.endswith("rootfile")).get("full-path")
        data = z.read(name)
    return ET.fromstring(data)

# ---- What a part has in each bar

class Part:
    """The notes of a part in ticks, 480 to a quarter: onsets (tick, key), where it is silent, and its words."""
    def __init__(self, parts):
        self.bars, self.words, self.holds, self.tempo = [], [], [], None
        for number, part in enumerate(parts):
            div, chrom, metre = 1, 0, (4, 4)
            for index, m in enumerate(part.findall("measure")):
                while len(self.bars) <= index: self.bars.append(dict(notes=[], length=0, metre=metre, sharps=None))
                bar, now, last, longest = self.bars[index], 0.0, 0.0, 0.0
                for e in m:
                    d = float(e.findtext("duration") or 0) * Q / div
                    if e.tag == "attributes":
                        if e.findtext("divisions"): div = float(e.findtext("divisions"))
                        t = e.find("transpose")
                        if t is not None: chrom = int(t.findtext("chromatic") or 0) + 12 * int(t.findtext("octave-change") or 0)
                        if e.findtext("key/fifths") and number == 0: bar["sharps"] = int(e.findtext("key/fifths"))
                        b, u = e.findtext("time/beats"), e.findtext("time/beat-type")
                        if b and u and re.fullmatch(r"[\d+ ]+", b): metre = (sum(int(x) for x in b.split("+")), int(u))
                        bar["metre"] = metre
                    elif e.tag == "backup": now -= d
                    elif e.tag == "forward": now += d
                    elif e.tag in ("direction", "sound"):
                        s = e if e.tag == "sound" else e.find("sound")
                        t = s.get("tempo") if s is not None else None
                        text = " ".join((w.text or "").strip() for w in e.iter("words")).strip()
                        if t and self.tempo is None and index < 2: self.tempo = float(t)
                        if text or t: self.words.append((index, round(now), text.lower(), float(t) if t else None))
                    elif e.tag == "note":
                        if e.find("cue") is not None:
                            if e.find("chord") is None: now += d
                            continue
                        grace, chord = e.find("grace") is not None, e.find("chord") is not None
                        at = last if chord else now
                        p = e.find("pitch")
                        if p is not None and not grace:
                            key = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}[p.findtext("step")] + 12 * (int(p.findtext("octave")) + 1) + int(float(p.findtext("alter") or 0)) + chrom
                            stop = any(t.get("type") == "stop" for t in e.findall("tie"))
                            staff = number if len(parts) > 1 else int(e.findtext("staff") or 1) - 1
                            bar["notes"].append((round(at), key, round(d), stop, staff, bool(int(float(p.findtext("alter") or 0)))))
                        if e.find("notations/fermata") is not None: self.holds.append((index, round(at)))
                        if not chord and not grace: last, now = now, now + d
                    longest = max(longest, now)
                full = metre[0] * 1920 // metre[1]
                bar["metre"] = metre
                bar["length"] = max(bar["length"], round(longest)) or full

    def onsets(self, i): return {n[0] for n in self.bars[i]["notes"] if not n[3]} if i < len(self.bars) else set()
    def sounds(self, i): return bool(self.bars[i]["notes"]) if i < len(self.bars) else False

SLOW = re.compile(r"\b(rit|rit\.|ritard|ritardando|riten|ritenuto|rall|rallentando|allarg|allargando|slent|slentando|calando|morendo|smorz|smorzando|perdendosi|stent|stentando|cédez|cedez|ralenti|ralentissez|retenu|retenez|zurückhaltend|verzögernd|langsamer|tardando|rilasciando)\b")
FAST = re.compile(r"\b(accel|accelerando|string|stringendo|affrett|affrettando|stretto|animando|animez|pressez|serrez|eilend|beschleunigend|drängend)\b")
BACK = re.compile(r"\b(a tempo|in tempo|tempo i|tempo 1|tempo primo|1° tempo|1er mouv|mouvt|mouvement|im tempo|im zeitma|erstes zeitma|tempo)\b")
SLOWER = re.compile(r"\b(meno mosso|più lento|plus lent|moins vite|etwas langsamer|poco meno|un peu retenu)\b")
FASTER = re.compile(r"\b(più mosso|più animato|plus vite|un poco animato|un peu animé|poco animato|bewegter|schneller|poco più)\b")

def changes(own, other, count):
    """[bar, tick, what]: slow, fast (both go on until the next one or the end of the bar after), slower, faster (from there on), back, hold."""
    out = {}
    for part in (own, other):
        for bar, tick, text, _ in part.words:
            if bar >= count or not text or text.startswith("non ") or "senza" in text: continue
            what = "slower" if SLOWER.search(text) else "faster" if FASTER.search(text) else "slow" if SLOW.search(text) else "fast" if FAST.search(text) else "back" if BACK.search(text) and "tempo di" not in text and "tempo giusto" not in text else None
            if what and not (what == "back" and bar == 0): out[bar, tick] = what
        for bar, tick in part.holds:
            if bar < count and part.bars[bar]["length"]: out.setdefault((bar, tick), "hold")
    return [[b, t, w] for (b, t), w in sorted(out.items())]

# ---- How hard

def features(part, i):
    """Of four bars from there on, or as many as there are."""
    bars = part.bars[i:i + 4]; notes = [(k, n) for k, b in enumerate(bars) for n in b["notes"]]
    if not notes: return None
    quarters = sum(b["length"] for b in bars) / Q or 1
    hands = [[(k, n) for k, n in notes if n[4] == h] for h in (0, 1)]
    out = [1.0]
    for hand in hands:
        moments = collections.defaultdict(list)
        for k, n in hand: moments[k, n[0]].append(n[1])
        order = [sorted(v) for _, v in sorted(moments.items())]
        out += [len(order) / quarters, sum(len(m) for m in order) / max(1, len(order)), sum(m[-1] - m[0] for m in order) / max(1, len(order)) / 12,
                sum(abs(b[0] - a[0]) for a, b in zip(order, order[1:])) / max(1, len(order)) / 12, len({k for m in order for k in m}) / 10]
    out += [sum(n[5] for _, n in notes) / len(notes), len({n[0] % Q for _, n in notes}) / 6, sum(1 for _, n in notes if n[2] % 60) / len(notes)]
    sharps = 0
    for b in part.bars[:i + 1]: sharps = b["sharps"] if b["sharps"] is not None else sharps
    return out + [abs(sharps) / 7, max(0, abs(sharps) - 3) / 4]

def known(path):
    """The levels of the app's own passages: {piece: [(first bar, bars, level)]}, in the key in which they stand."""
    d = open(path, "rb").read(); n, end, size = struct.unpack("<III", d[4:16]); works = json.loads(lzma.decompress(d[end:end + size]))
    out = collections.defaultdict(list)
    for i in range(n):
        at = 16 + 28 * i; work, bar, _, _ = struct.unpack("<HHHH", d[at:at + 8])
        out[works[work]["id"]].append((bar, d[at + 8], list(d[at + 13:at + 28])))
    return out

def sharps_at(part, i):
    s = 0
    for b in part.bars[:i + 1]: s = b["sharps"] if b["sharps"] is not None else s
    return s

class Model:
    """The level of any four bars from what stands in them, by least squares over the passages whose level the app has."""
    def __init__(self): self.x, self.y, self.w = [], [], None
    def learn(self, part, levels, shift):
        for bar, count, own in levels:
            i = bar - 1 + shift
            if 0 <= i < len(part.bars) and (f := features(part, i)) and -7 <= sharps_at(part, i) <= 7: self.x.append(f); self.y.append(own[sharps_at(part, i) + 7] / 25)
    def fit(self):
        import numpy as np
        x, y = np.array(self.x), np.array(self.y); test = np.arange(len(y)) % 5 == 0
        x = self.wide(x); w, *_ = np.linalg.lstsq(x[~test], y[~test], rcond=None); off = np.abs(x[test] @ w - y[test])
        print(f"level: learned from {int((~test).sum())} passages; on {int(test.sum())} others it is off by {off.mean():.2f} on average, {np.quantile(off, .9):.2f} at nine of ten")
        self.w, *_ = np.linalg.lstsq(x, y, rcond=None)
    @staticmethod
    def wide(x):
        import numpy as np
        return np.hstack([x, x[:, 1:] ** 2])
    def level(self, part, i):
        f = features(part, i)
        if f is None: return 0
        import numpy as np
        return float(min(10, max(1, (self.wide(np.array([f])) @ self.w)[0])))

# ---- Which bars go with which step

def cuts(own, other, count, marks, level, whole):
    """[kind, from, to, level in tenths, how many]: "strict" bars in time with notes at the same time, "entry" bars that the player has alone before the partner,
    "wait" bars that the partner has alone, "change" with a written change, "turn" with two phrases of the partner, "whole"; at last the signs of the key."""
    out, shared = [], [len(own.onsets(i) & other.onsets(i)) for i in range(count)]
    def add(kind, a, b, n):
        levels = [level[i] for i in range(a, b) if level[i]]
        if levels: out.append([kind, a, b, round(10 * (0.5 * max(levels) + 0.5 * sum(levels) / len(levels))), n])
    def begins(i):
        """The partner begins a phrase in this bar, or with an upbeat to it: silent before for a quarter at least."""
        if not other.sounds(i): return False
        if i == 0: return True
        first, before = min(n[0] for n in other.bars[i]["notes"]), max([n[0] + n[2] for n in other.bars[i - 1]["notes"]] or [0])
        return first + other.bars[i - 1]["length"] - before >= Q - 5
    starts = [i for i in range(count) if begins(i)]
    marked = {b for b, _, _ in marks}
    last = -9
    for a in starts:
        for size in (8, 4):
            b = a + size
            if b > count or a < last + (4 if size == 8 else 0): continue
            if marked & set(range(a, b)) or any(own.bars[i]["metre"] != own.bars[a]["metre"] for i in range(a, b)): continue
            if sum(shared[a:b]) >= 2 * size and sum(other.sounds(i) for i in range(a, b)) >= size - 1 and all(own.sounds(i) for i in range(a, b)): add("strict", a, b, sum(shared[a:b])); last = a; break
    silent = 0
    for i in range(count):
        if other.sounds(i):
            if silent and sum(shared[i:i + 4]) >= 4 and i + 2 <= count:
                n = min(silent, 8)
                if all(own.sounds(k) for k in range(i - n, i)): add("entry", i - n, min(count, i + 4), n)
            silent = 0
        else: silent += 1
    silent = 0
    for i in range(count):
        if own.sounds(i):
            if silent and silent <= 16 and all(other.sounds(k) for k in range(i - silent, i)) and i + 2 <= count: add("wait", i - silent, min(count, i + 4), silent)
            silent = 0
        else: silent += 1
    last = -9
    for bar, _, what in marks:
        if what == "back" or bar < last + 4: continue
        a = max([s for s in starts if s <= bar - 1 and s >= bar - 6] or [max(0, bar - 3)]); b = min(count, max(bar + 3, a + 6))
        after = [m[0] for m in marks if m[0] > bar and m[0] <= bar + 5 and m[2] == "back"]
        if after: b = min(count, max(b, after[0] + 2))
        if b - a <= 12 and sum(shared[a:b]) >= b - a: add("change", a, b, sum(1 for m in marks if a <= m[0] < b)); last = bar
    last = -9
    for k, a in enumerate(starts):
        later = [s for s in starts[k + 1:] if 2 <= s - a <= 8]
        if a < last + 8 or not later: continue
        b = next((a + n for n in (8, 12, 16) if a + n <= count and sum(shared[a:a + n]) >= n), None)
        if b: add("turn", a, b, sum(1 for s in starts if a <= s < b)); last = a
    if whole and 8 <= count <= 80 and sum(shared) >= count: add("whole", 0, count, sum(other.sounds(i) for i in range(count)))
    return [c + [max(-7, min(7, sharps_at(own, c[1])))] for c in out]

# ---- The parts that are kept

def lean(part, ident):
    """Without what the app does not read."""
    out = ET.Element("part", id=ident)
    for m in part.findall("measure"):
        bar = ET.SubElement(out, "measure", number=m.get("number") or "")
        for e in m:
            if e.tag not in KEEP: continue
            e = ET.fromstring(ET.tostring(e))
            for parent in e.iter():
                for child in list(parent):
                    if child.tag in ("print", "lyric", "harmony", "stem", "footnote", "level", "staff-details", "midi-instrument", "accidental") or child.tag == "words" and not re.search("(?i)swing|straight", child.text or ""): parent.remove(child)
                for key in [k for k in parent.attrib if k.startswith(("default-", "relative-", "font-")) or k in ("width", "color", "placement", "bracket", "id")]: del parent.attrib[key]
                if parent.text and not parent.text.strip(): parent.text = None
                parent.tail = None
            if e.tag == "direction" and not any(len(t) for t in e.findall("direction-type")) and e.find("sound") is None: continue
            bar.append(e)
    return out

def alone(part, voice, ident):
    """One voice of a part, with its rests, on a staff of its own."""
    out = ET.Element("part", id=ident)
    for m in part.findall("measure"):
        bar, now, at = ET.SubElement(out, "measure", number=m.get("number") or ""), 0.0, 0.0
        for e in m:
            d = float(e.findtext("duration") or 0)
            if e.tag == "attributes": bar.append(e)
            elif e.tag == "backup": now -= d
            elif e.tag == "forward": now += d
            elif e.tag == "note":
                if (e.findtext("voice") or "1") == voice:
                    if now > at and e.find("chord") is None: f = ET.SubElement(bar, "forward"); ET.SubElement(f, "duration").text = f"{now - at:g}"
                    bar.append(e)
                    if e.find("chord") is None and e.find("grace") is None: at = now + d
                if e.find("chord") is None and e.find("grace") is None: now += d
    return out

def score(parts):
    root = ET.Element("score-partwise", version="4.0")
    names = ET.SubElement(root, "part-list")
    for p in parts: ET.SubElement(ET.SubElement(names, "score-part", id=p.get("id")), "part-name")
    root.extend(parts)
    return lzma.compress(ET.tostring(root, encoding="utf-8"), format=lzma.FORMAT_XZ, preset=9)

TEMPI = [(r"largo|grave", 50), (r"larghetto", 60), (r"adagio|sehr langsam", 56), (r"lento|langsam|lent\b", 60), (r"andantino", 80), (r"andante|ruhig|mässig|modéré", 72), (r"moderato", 96), (r"allegretto", 104), (r"vivace|lebhaft|presto|schnell|vif|vite", 144), (r"allegro|animé", 126)]
def tempo(own, other):
    text = " ".join(w[2] for p in (own, other) for w in p.words if w[0] == 0)
    said = next((t for pattern, t in TEMPI if re.search(pattern, text)), None)
    return round(min(240, max(30, own.tempo or other.tempo or said or 80)))

def sound(root, part):
    """With which of the app's sounds a part is heard: by its program in General MIDI, else by its name."""
    head = next((p for p in root.iter("score-part") if p.get("id") == part.get("id")), None)
    if head is None: return "piano"
    program = next((int(e.text) for e in head.iter("midi-program") if (e.text or "").isdigit()), 0); name = " ".join(e.text or "" for t in ("part-name", "instrument-name") for e in head.iter(t)).lower()
    if any(s in name for s in ("voice", "sopran", "alto ", "tenor", "bariton", "vocal", "sing", "chant", "canto", "gesang")) and "sax" not in name or program in (53, 54, 55): return "singer"
    if 33 <= program <= 40 or program == 44 or "contrabass" in name or "double bass" in name: return "bass"
    if program in (42, 43, 58, 59, 61, 67, 68, 71) or any(s in name for s in ("cello", "viola", "bassoon", "horn")): return "cello"
    if 73 <= program <= 80 or "flute" in name or "recorder" in name: return "flute"
    return "violin" if program in (41, 49, 50, 57, 65, 66, 69, 70, 72) or any(s in name for s in ("violin", "clarinet", "oboe", "trumpet")) else "piano"

def entry(row, mine, theirs, model, levels=None, shift=0, whole=True, kind=None, **more):
    a, b = Part(mine), Part(theirs)
    count = max([i + 1 for i in range(min(len(a.bars), len(b.bars))) if a.sounds(i) or b.sounds(i)] or [0])
    if count < 4: return None
    level = [model.level(a, i) for i in range(count)]
    for bar, n, own_levels in levels or []:
        for i in range(bar - 1 + shift, min(count, bar - 1 + shift + n)):
            if i >= 0 and level[i]: level[i] = own_levels[sharps_at(a, i) + 7] / 25
    marks = changes(a, b, count); found = cuts(a, b, count, marks, level, whole)
    if not found: return None
    return dict(id=row["id"], title=row["title"], composer=row["composer"], kind=kind, tempo=tempo(a, b), bars=count, changes=marks, cuts=found, **more)

def main():
    p = argparse.ArgumentParser(); p.add_argument("out"); p.add_argument("--songs", nargs=3); p.add_argument("--hymns", nargs=3); p.add_argument("--duets", nargs=2); p.add_argument("--timing"); p.add_argument("--most", type=float, default=8.5)
    a = p.parse_args(); model, files, entries, left = Model(), [], [], collections.Counter()
    lieder, rows, levels = pathlib.Path(a.songs[0]), json.load(gzip.open(a.songs[1])), known(a.songs[2])
    songs = []
    for row in rows:
        path = lieder / ("scores/" + row["path"].split("/scores/")[1])
        if not path.exists(): left["song without a file"] += 1; continue
        root = opened(path); parts = root.findall("part"); staves = [max([int(s.text) for s in q.iter("staves")] or [1]) for q in parts]
        if staves != [1, 2]: left["song that is not one voice and piano"] += 1; continue
        shift = 1 if parts[1].find("measure").get("number") == "0" else 0
        songs.append((row, parts, shift)); model.learn(Part([parts[1]]), levels.get(row["id"], []), shift)
    model.fit()
    winter = {}
    if a.timing:
        for f in glob.glob(a.timing + "/*D911-*.csv"):
            number, who = re.search(r"D911-(\d+)_(\w+)\.csv", f).groups()
            winter.setdefault(int(number), {})[who] = [float(l.split(";")[0]) for l in open(f).read().split("\n")[1:] if l.strip()]
    for row, parts, shift in songs:
        more = {}
        if "Winterreise" in row["title"] and "Schubert" in row["composer"] and (n := re.search(r"(\d+)\.", row["title"].split(":")[-1])) and int(n.group(1)) in winter: more["timing"] = winter[int(n.group(1))]
        e = entry(row, [parts[1]], [parts[0]], model, levels.get(row["id"]), shift, kind="song", own=[1], other=[0], **more)
        if not e: left["song with no place for a step"] += 1; continue
        # A song that is hard all the way through is not there; the cycle with the real singers is.
        if not more and min(c[3] for c in e["cuts"]) > 10 * a.most: left["song that is too hard"] += 1; continue
        if more:
            # What is repeated was measured twice: the first time counts.
            bars = parts[0].findall("measure"); count = len(bars); begin = 0; twice = []
            for i, m in enumerate(bars):
                for r in m.iter("repeat"):
                    if r.get("direction") == "forward": begin = i
                    else: twice.append((begin, i + 1)); begin = i + 1
            full = {}
            for w, t in more["timing"].items():
                long = [y - x for x, y in zip(t, t[1:])]
                if len(long) > count: long = [y for i, y in enumerate(long) if not any(to <= i - sum(q - p for p, q in twice if q < to) < 2 * to - at for at, to in twice)]
                if abs(len(long) - count) <= 1: full[w] = long
            if not full: left["times that do not go with the bars"] += 1; print("times", row["title"], count, {w: len(t) for w, t in more["timing"].items()})
            e["timing"] = [[round(100 * x) for x in t] for t in full.values()]
        files.append(score([lean(parts[0], "P1"), lean(parts[1], "P2")])); e["file"] = len(files) - 1; entries.append(e)
    if a.hymns:
        folder, listed, known_hymns = pathlib.Path(a.hymns[0]), json.load(gzip.open(a.hymns[1])), known(a.hymns[2])
        for row in listed:
            path = folder / row["path"]
            if not path.exists(): left["hymn without a file"] += 1; continue
            parts = opened(path).findall("part")
            if len(parts) != 2 or any({n.findtext("voice") for n in q.iter("note")} != {"1", "2"} for q in parts): left["hymn that is not in four voices"] += 1; continue
            all_ = [lean(parts[0], "P1"), lean(parts[1], "P2")] + [alone(lean(parts[k], "x"), v, f"P{3 + 2 * k + int(v) - 1}") for k in (0, 1) for v in ("1", "2")]
            shift = 1 if parts[0].find("measure").get("number") == "0" else 0
            found = [e for e in (entry(row, all_[:2], [all_[2]], model, known_hymns.get(row["id"]), shift, kind="hymn", own=[0, 1], other=[2]),
                                 entry(dict(row, id=row["id"] + "/low"), all_[4:6], all_[2:4], model, kind="low", own=[4, 5], other=[2, 3])) if e]
            if not found: left["hymn with no place for a step"] += 1; continue
            files.append(score(all_))
            for e in found: e["file"] = len(files) - 1; entries.append(e)
    if a.duets:
        for name, row in json.load(open(a.duets[1])).items():
            root = opened(pathlib.Path(a.duets[0]) / name); parts = root.findall("part"); staves = [max([int(s.text) for s in q.iter("staves")] or [1]) for q in parts]
            row["id"] = row.get("id") or "pdmx_" + pathlib.Path(name).name.split(".")[0][-12:]; row.setdefault("composer", "")
            if row["kind"] == "duet":
                sides = [[0], [1]] if staves == [2, 2] else [[0, 1], [2, 3]] if staves == [1, 1, 1, 1] else None
                if not sides: left["duet of another shape"] += 1; print("shape", row["title"], staves); continue
                found = [entry(dict(row, id=row["id"] + s), [parts[i] for i in x], [parts[i] for i in y], model, whole=True, kind="duet", own=x, other=y, side=s[1:]) for s, x, y in (("/upper", sides[0], sides[1]), ("/lower", sides[1], sides[0]))]
            else:
                # The partners from the highest down.
                if sorted(staves) != [1, 2] and not (row["kind"] == "trio" and staves.count(2) == 1 and 3 <= len(staves) <= 5 and max(staves) == 2): left[row["kind"] + " of another shape"] += 1; print("shape", row["title"], staves); continue
                def height(i): keys = [n[1] for b in Part([parts[i]]).bars for n in b["notes"]]; return -sum(keys) / max(1, len(keys))
                # Drums have no pitches, and some parts only rest: they are no partner, and the app reads no part without notes.
                x = staves.index(2); y = sorted((i for i in range(len(staves)) if i != x and parts[i].find(".//pitch") is not None), key=height)
                if not y: left[row["kind"] + " without a partner"] += 1; continue
                found = [entry(row, [parts[x]], [parts[i] for i in y], model, kind=row["kind"], own=[x], other=y)]
                if found[0] and row["kind"] == "trio": found[0]["with"] = [sound(root, parts[i]) for i in y]
            found = [e for e in found if e and ("known" not in row or min(c[3] for c in e["cuts"]) <= 10 * row["known"])]
            if not found: left["duet with no place for a step"] += 1; continue
            files.append(score([lean(q, f"P{i + 1}") for i, q in enumerate(parts)]))
            for e in found:
                e["file"] = len(files) - 1; e["tempo"] = row.get("tempo") or e["tempo"]; entries.append(e)
                if row.get("partner"): e["by"] = row["partner"]
                if row.get("begins"): e["begins"] = True
    for row, e in ((None, e) for e in entries): e["cuts"] = [c for c in e["cuts"] if c[3] <= 10 * a.most or "timing" in e]
    entries = [e for e in entries if e["cuts"]]; used = sorted({e["file"] for e in entries}); place = {f: i for i, f in enumerate(used)}; files = [files[f] for f in used]
    at = 0; where = []
    for f in files: where.append([at, len(f)]); at += len(f)
    for e in entries: e["at"], e["size"] = where[place[e.pop("file")]]
    head = json.dumps(entries, ensure_ascii=False, separators=(",", ":")).encode(); packed = lzma.compress(head, format=lzma.FORMAT_XZ, preset=9)
    with open(a.out, "wb") as f: f.write(b"DUE1" + struct.pack("<I", len(packed)) + packed + b"".join(files))
    print(len(entries), "entries,", len(files), "scores,", pathlib.Path(a.out).stat().st_size, "bytes; list", len(packed))
    print("left out:", dict(left)); print("kinds:", dict(collections.Counter(e["kind"] for e in entries)))
    table = collections.defaultdict(collections.Counter)
    for e in entries:
        for c in e["cuts"]: table[c[0], c[4] if c[0] in ("entry", "wait") else ""][min(10, c[3] // 10)] += 1
    for k, v in sorted(table.items()): print(k, sum(v.values()), "by level", [v[i] for i in range(1, 11)])
    kinds = collections.Counter(m[2] for e in entries if e["kind"] == "song" for m in e["changes"]); print("changes in songs:", dict(kinds), "songs with one:", sum(1 for e in entries if e["kind"] == "song" and any(m[2] not in ("hold", "back") for m in e["changes"])))
main()
