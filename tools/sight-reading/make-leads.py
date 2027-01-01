"""Makes NAME.leads from lead sheets: tunes with chord symbols, one voice, as in OpenEWLD.

    python3 -I make-leads.py LIST.json OUT.leads [OTHER.leads]      LIST: [{"file", "id", "title", "by", "year", "styles", "from", "licence"}]

Each tune is cut into eight bars, or four where its part is shorter, never across a repeat or an ending. Notes stay as they are written, chords
are stored by their place in the key, so that both can be moved into every key. A bar is left out where it is not full, where two notes sound
together, or where a chord has a kind that PianoTraining/ChordTypes.swift does not know; the reasons are counted. An entry may have "minor", true
or false, and "tune": of several files with the same one the first that gives an extract is taken. The levels are those of the scale that OTHER.leads has.
"""
import bisect, collections, json, lzma, re, sys, xml.etree.ElementTree as ET, zipfile

KINDS = {"major": "", "minor": "m", "augmented": "aug", "diminished": "dim", "dominant": "7", "major-seventh": "maj7", "minor-seventh": "m7", "diminished-seventh": "dim7",
         "augmented-seventh": "7♯5", "half-diminished": "m7♭5", "major-minor": "m(maj7)", "minor-major": "m(maj7)", "major-sixth": "6", "minor-sixth": "m6", "dominant-ninth": "9",
         "major-ninth": "maj9", "minor-ninth": "m9", "dominant-11th": "11", "minor-11th": "m11", "major-11th": "maj11", "dominant-13th": "13", "major-13th": "maj13", "minor-13th": "m13",
         "suspended-fourth": "sus4", "suspended-second": "sus2", "augmented-ninth": "9♯5", "maj69": "6/9", "power": "5"}
DEGREES = {("7", "add-1/9"): "7♭9", ("7", "add1/9"): "7♯9", ("7", "alt-1/5"): "7♭5", ("7", "alt1/5"): "7♯5", ("7", "add1/11"): "7♯11", ("7", "add-1/9 alt1/5"): "7♭9♯5", ("sus4", "add0/7"): "7sus4",
           ("sus4", "add0/7 add0/9"): "9sus4", ("m7", "alt-1/5"): "m7♭5", ("9", "add1/11"): "9♯11", ("9", "alt1/5"): "9♯5", ("9", "alt-1/5"): "9♭5", ("13", "alt-1/9"): "13♭9",
           ("m6", "add0/9"): "m6/9", ("m", "alt1/5"): "m(♯5)", ("m9", "alt-1/5"): "m9♭5",
           ("maj7", "add1/11"): "maj7♯11", ("maj7", "add1/4"): "maj7♯11", ("maj7", "alt1/5"): "maj7♯5", ("maj7", "alt-1/5"): "maj7♭5", ("maj7", "add0/13"): "maj13", ("maj9", "add1/11"): "maj9♯11",
           ("6", "add0/9"): "6/9", ("", "add0/9"): "add9", ("", "add1/11"): "add♯11", ("", "alt-1/5"): "(♭5)", ("m", "add0/9"): "m(add9)", ("m", "alt-1/5"): "dim", ("m", "add-1/7"): "m7",
           ("m7", "alt1/5"): "m7♯5", ("dim", "add0/6"): "dim7", ("7", "add0/9"): "9", ("7", "add1/4"): "7♯11", ("7", "add-1/13"): "7♭13", ("7", "add-1/13 add-1/9"): "7♭9♭13",
           ("7", "add1/9 alt1/5"): "7♯9♯5", ("7", "add-1/9 alt-1/5"): "7♭9♭5", ("7", "add1/9 alt-1/5"): "7♯9♭5", ("7", "add-1/9 add1/11"): "7♭9♯11", ("7♯5", "add-1/9"): "7♭9♯5", ("7♯5", "add1/9"): "7♯9♯5",
           ("7", "add-1/9 add1/5 add1/9 alt-1/5"): "7alt", ("13", "alt1/11"): "13♯11", ("13", "add1/11"): "13♯11", ("sus4", "add-1/9 add0/7"): "7♭9sus4", ("sus4", "add0/13 add0/7 add0/9"): "13sus4",
           ("sus4", "add0/11 add0/13 add0/7 add0/9"): "13sus4"}
TYPES = {"whole": 1, "half": 2, "quarter": 4, "eighth": 8, "16th": 16}
SCALE = [0, 2, 4, 5, 7, 9, 11]


class Unfit(Exception): pass


def place(step, alter, sharps, minor):
    """Letters and semitones above the tonic."""
    letter = "CDEFGAB".index(step)
    tonic, home = ((sharps * 4) % 7 + (5 if minor else 0)) % 7, (sharps * 7 + (9 if minor else 0)) % 12
    return [(letter - tonic) % 7, (SCALE[letter] + alter - home) % 12]


def read(path):
    if path.endswith(".mxl"):
        files = zipfile.ZipFile(path)
        name = next(n for n in files.namelist() if n.endswith(".xml") and not n.startswith("META"))
        root = ET.fromstring(files.read(name))
    else: root = ET.parse(path).getroot()
    parts = root.findall("part")
    if len(parts) != 1: raise Unfit("several parts")
    if any(not (e.text or "").isdigit() for e in root.iter("beats")): raise Unfit("a time that is no number")
    divisions, time, sharps, minor, bars, before = 1, (4, 4), 0, None, [], None
    for number, measure in enumerate(parts[0].findall("measure")):
        now, notes, chords, breaks, marks, strokes = 0, [], [], [False, False], jumps(measure), False
        try:
            for e in measure:
                if e.tag == "attributes":
                    divisions = int(e.findtext("divisions") or divisions)
                    if e.find("transpose") is not None: raise Unfit("written for another instrument")
                    if e.find("key/fifths") is not None: sharps, minor = int(e.findtext("key/fifths")), {"minor": True, "major": False}.get(e.findtext("key/mode"), minor)
                    if e.find("time/beats") is not None: time = (int(e.findtext("time/beats")), int(e.findtext("time/beat-type")))
                elif e.tag == "barline":
                    if e.find("repeat") is not None: breaks[e.find("repeat").get("direction") == "backward"] = True
                    if e.find("ending") is not None: breaks[e.find("ending").get("type") != "start"] = True
                    if e.findtext("bar-style") in ("light-light", "light-heavy") and e.get("location") != "left": breaks[1] = True
                elif e.tag == "harmony":
                    kind = e.findtext("kind") or "major"
                    if kind == "none": continue
                    own = KINDS.get(kind)
                    degrees = " ".join(sorted((d.findtext("degree-type") or "")[:3] + (d.findtext("degree-alter") or "0") + "/" + (d.findtext("degree-value") or "") for d in e.findall("degree")))
                    if degrees: own = DEGREES.get((own, degrees))
                    if own is None: raise Unfit(f"chord {kind} {degrees}")
                    def tone(word):
                        if e.findtext(f"{word}/{word}-step") is None: raise Unfit("a chord without a root")
                        return e.findtext(f"{word}/{word}-step"), int(float(e.findtext(f"{word}/{word}-alter") or 0))
                    chords.append([round(now * 480 / divisions), tone("root"), own, tone("bass") if e.find("bass") is not None else None])
                elif e.tag == "backup": raise Unfit("several voices")
                elif e.tag == "forward": raise Unfit("a gap")
                elif e.tag == "note":
                    if e.find("grace") is not None: continue
                    if e.find("chord") is not None: raise Unfit("two notes at once")
                    length, kind = int(e.findtext("duration") or 0), TYPES.get(e.findtext("type"))
                    whole = divisions * 4 * time[0] / time[1]
                    if e.find("rest") is not None and (kind is None or length == whole): kind, pitch, dots = 0, None, 0
                    else:
                        if kind is None: raise Unfit(f"length {e.findtext('type')}")
                        dots = len(e.findall("dot"))
                        pitch = None if e.find("rest") is not None else ["CDEFGAB".index(e.findtext("pitch/step")) + 7 * int(e.findtext("pitch/octave")), int(float(e.findtext("pitch/alter") or 0))]
                    many = e.find("time-modification")
                    ratio = [int(many.findtext("actual-notes")), int(many.findtext("normal-notes"))] if many is not None else [1, 1]
                    ticks = whole * 480 / divisions if kind == 0 else 1920 / kind * (2 - 0.5 ** dots) * ratio[1] / ratio[0]
                    if abs(ticks - length * 480 / divisions) > 1: raise Unfit("a length that does not fit its note")
                    tied = any(t.get("type") == "start" for t in e.findall("tie"))
                    notes.append([pitch, kind, dots, ratio, tied and pitch is not None])
                    # A stroke says only that somebody plays something here.
                    strokes |= (e.findtext("notehead") or "").startswith("slash")
                    now += length
            whole = divisions * 4 * time[0] / time[1]
            is_full = abs(now - whole) < 0.01
            own = dict(notes=notes, chords=chords, time=time, sharps=sharps, minor=minor, full=is_full, marks=marks, ticks=round(now * 480 / divisions))
            if strokes:
                bars.append(own | dict(notes=[[None, *n[1:4], False] for n in notes], strokes=notes, breaks=[True, True], unfit="strokes in place of notes"))
                continue
            # make-songs.py joins what a repeat cuts in two; an extract does without it.
            bars.append(own | (dict(breaks=breaks) if is_full or number == 0 else dict(breaks=[True, True], unfit="a bar that is not full")))
        except Unfit as why:
            if str(why) == "written for another instrument": raise
            bars.append(dict(notes=[], chords=[], time=time, sharps=sharps, minor=minor, breaks=[True, True], full=False, unfit=str(why), marks=marks, ticks=None))
    if not any(b["chords"] for b in bars): raise Unfit(next((b["unfit"] for b in bars if "unfit" in b), "no chords"))
    return bars


def jumps(measure):
    """What tells the way through a tune: repeats, endings, and the words that lead back or on."""
    own = set()
    for e in measure.iter():
        if e.tag == "repeat": own.add(("back", int(e.get("times") or 2)) if e.get("direction") == "backward" else "begin")
        elif e.tag == "ending":
            numbers = tuple(int(n) for n in re.findall(r"\d+", e.get("number") or "1"))
            own.add(("ending", numbers) if e.get("type") == "start" else "ends")
        elif e.tag in ("segno", "coda"): own.add(e.tag)
        elif e.tag == "sound":
            for word in ("segno", "coda", "tocoda", "fine", "dacapo", "dalsegno"):
                if e.get(word): own.add(word)
        elif e.tag == "words":
            text = re.sub(r"[^a-z]", "", (e.text or "").lower())
            for start, word in (("dc", "dacapo"), ("dacapo", "dacapo"), ("ds", "dalsegno"), ("dalsegno", "dalsegno")):
                if text.startswith((start + "al", start + "to")) or text == start: own.add(word)
            if text == "fine": own.add("fine")
            if text == "tocoda": own.add("tocoda")
    return own


def is_minor(bars):
    """By the last chord where the file does not say it: many files call every key major."""
    last = next(b for b in reversed(bars) if b["chords"])
    _, (step, alter), kind, _ = last["chords"][-1]
    letters, semitones = place(step, alter, last["sharps"], False)
    return bool(last["minor"]) or (letters, semitones) == (5, 9) and kind.startswith("m") and not kind.startswith("maj")


def cut(bars):
    """Runs of bars that belong together, from full bar to full bar, in pieces of eight or four."""
    parts, now = [], []
    for index, bar in enumerate(bars):
        if (not bar["full"] or bar["breaks"][0] or now and (bars[now[-1]]["time"], bars[now[-1]]["sharps"]) != (bar["time"], bar["sharps"])) and now: parts.append(now); now = []
        if bar["full"]: now.append(index)
        if bar["breaks"][1] and now: parts.append(now); now = []
    if now: parts.append(now)
    for part in parts:
        at = 0
        while len(part) - at >= 4:
            size = 8 if len(part) - at >= 8 else 4
            yield part[at:at + size]
            at += size


def hardness(extract, minor):
    """What makes a tune with its chords hard, one number each: notes to a beat, short ones, off the beat, leaps, signs beside the key, chord changes, chord kinds."""
    beat = 720 if extract["time"][1] == 8 else 480
    beats = sum(1 for _ in extract["bars"]) * 1920 * extract["time"][0] / extract["time"][1] / beat
    scale = {(s + (9 if minor else 0)) % 12 for s in ([0, 2, 3, 5, 7, 8, 10, 11] if minor else SCALE)}
    keys, off, short, odd = [], 0, 0, 0
    for bar in extract["bars"]:
        now = 0.0
        for step, alter, kind, dots, actual, normal, _ in bar["n"]:
            ticks = 1920 * extract["time"][0] / extract["time"][1] if kind == 0 else 1920 / kind * (2 - 0.5 ** dots) * normal / actual
            if step >= 0:
                key = 12 * (step // 7 + 1) + SCALE[step % 7] + alter
                keys.append(key); off += now % beat > 1; short += ticks < 240 or actual != normal; odd += (key - 7 * extract["sharps"]) % 12 not in scale
            now += ticks
    chords = [c for bar in extract["bars"] for c in bar["c"]]
    leaps = sum(abs(a - b) > 7 for a, b in zip(keys, keys[1:]))
    return [len(keys) / beats, short / beats, off / beats, leaps / beats, 2 * odd / beats, 2 * len(chords) / beats, sum(c[3] not in ("", "m", "7") for c in chords) / max(1, len(chords)), len({c[3] for c in chords}) / 6]


def main(list_path, out_path, scale_path=None):
    left, works, count, kinds = collections.Counter(), [], collections.Counter(), collections.Counter()
    files, tunes = set(), set()
    for entry in json.load(open(list_path)):
        if entry["file"] in files or entry.get("tune") in tunes: continue
        files.add(entry["file"])
        try: bars = read(entry["file"])
        except Unfit as why: left[str(why).split(" ")[0] if str(why).startswith("chord") else str(why)] += 1; continue
        minor, extracts = entry["minor"] if entry.get("minor") is not None else is_minor(bars), []
        for bar in bars:
            if "unfit" in bar: left["bar: " + bar["unfit"]] += 1
        for own in cut(bars):
            # The chord that goes on from before stands at the beginning.
            before = next((None if "unfit" in b else b["chords"][-1] for b in reversed(bars[:own[0]]) if "unfit" in b or b["chords"]), None)
            first, out, why = bars[own[0]], [], None
            for number, index in enumerate(own):
                bar, whole = bars[index], 1920 * bars[index]["time"][0] // bars[index]["time"][1]
                chords = {c[0]: c for c in bar["chords"] if c[0] < whole}
                if number == 0 and 0 not in chords:
                    if before is None: why = "no chord at the beginning"; break
                    chords[0] = [0] + before[1:]
                beat = 720 if bar["time"][1] == 8 else 480
                if any(tick % beat for tick in chords): why = "a chord off the beat"; break
                written = []
                for tick, root, kind, bass in sorted(chords.values(), key=lambda c: c[0]):
                    written.append([tick] + place(*root, bar["sharps"], minor) + [kind] + (place(*bass, bar["sharps"], minor) if bass else []))
                    kinds[kind] += 1
                out.append(dict(n=[[*(n[0] or [-1, 0]), n[1], n[2], *n[3], int(n[4])] for n in bar["notes"]], c=written))
            if why: left["extract: " + why] += 1; continue
            if sum(n[0] >= 0 for bar in out for n in bar["n"]) < 1.5 * len(own): left["extract: hardly any notes"] += 1; continue
            # A tune lies above middle C; some are written an octave lower.
            sung = [n for bar in out for n in bar["n"] if n[0] >= 0]
            while sum(12 * (n[0] // 7 + 1) + SCALE[n[0] % 7] + n[1] for n in sung) < 60 * len(sung):
                for n in sung: n[0] += 7
            # A tie into the next extract has nothing to go to.
            out[-1]["n"][-1][-1] = 0
            extracts.append(dict(time=list(first["time"]), sharps=first["sharps"], bars=out))
        if extracts:
            if "tune" in entry: tunes.add(entry["tune"])
            count[len(extracts)] += 1
            works.append({k: entry[k] for k in ("id", "title", "by", "year", "styles", "from", "licence")} | dict(minor=minor, extracts=extracts))
    # The level, 1 to 10: the place among all by the sum of what makes it hard, each measured by how far it spreads.
    every = [(e, hardness(e, w["minor"])) for w in works for e in w["extracts"]]
    scale = [hardness(e, w["minor"]) for w in json.loads(lzma.open(scale_path).read()) for e in w["extracts"]] if scale_path else [h for _, h in every]
    spread = [max(1e-6, (sum((h[i] - sum(g[i] for g in scale) / len(scale)) ** 2 for h in scale) / len(scale)) ** 0.5) for i in range(8)]
    def hard(own): return sum(x / s for x, s in zip(own, spread))
    if scale_path:
        order = sorted(map(hard, scale))
        for extract, own in every: extract["level"] = round(1 + 9 * bisect.bisect(order, hard(own)) / len(order), 1)
    else:
        for place_, (extract, _) in enumerate(sorted(every, key=lambda own: hard(own[1]))): extract["level"] = round(1 + 9 * place_ / max(1, len(every) - 1), 1)
    data = json.dumps(works, ensure_ascii=False, separators=(",", ":")).encode()
    open(out_path, "wb").write(lzma.compress(data, preset=9))
    print(len(works), "tunes,", sum(len(w["extracts"]) for w in works), "extracts,", len(data), "bytes; in minor:", sum(w["minor"] for w in works))
    print("left out:", left.most_common()); print("chords:", kinds.most_common())


if __name__ == "__main__": main(*sys.argv[1:])
