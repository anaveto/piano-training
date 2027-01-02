#!/usr/bin/env python3 -I
"""Adds to the tunes of a .leads file the whole song as it is played, with its repeats, endings and jumps, and where its phrases begin.

    python3 -I make-songs.py FILE.leads OUT.leads LIST.json...      LIST: as for make-leads.py, whose extracts stay as they are

"song": {"time", "sharps", "bars": the bars that differ, "order": the way through them, "phrases": the ticks at which one begins}. A tune with a bar
that cannot be used, or with another metre or key within it, gets none; the reasons are counted.

The phrases: long notes and rests end one, and one is about as long as the next, 2, 4 or 8 bars. Measured on 1,177 folk songs of the Essen
collection in which editors marked them: 68 % of the beginnings found are right, and 77 % of the right ones are found."""
import collections, importlib.util, itertools, json, lzma, math, os, sys
spec = importlib.util.spec_from_file_location("leads", os.path.join(os.path.dirname(os.path.abspath(__file__)), "make-leads.py"))
leads = importlib.util.module_from_spec(spec); spec.loader.exec_module(leads)
Unfit, SCALE, place = leads.Unfit, leads.SCALE, leads.place


def endings(marks):
    """The groups of endings, one entry for each: its bars and the times at which it is played. What stands in files is not always right: a
    second ending may be called 3, two may both be called 2, and the repeat may be missing between them."""
    groups = []
    starts = [(i, next(m[1] for m in own if m[0] == "ending")) for i, own in enumerate(marks) if any(m[0] == "ending" for m in own)]
    for i, numbers in starts:
        last = groups[-1][-1] if groups else None
        turn = next((k for k in range(last[0], i) if any(m[0] == "back" for m in marks[k])), None) if last else None
        if last and (i - last[0] <= 8 or turn == i - 1) and not any("begin" in own for own in marks[last[0] + 1:i + 1]): last[1] = i - 1 if turn is None else turn; groups[-1].append([i, i, numbers])
        else: groups.append([[i, i, numbers]])
    for group in groups:
        first, _, _ = last = group[-1]
        last[1] = next((k for k in range(first, min(len(marks), first + 9)) if "ends" in marks[k]), first)
        names = [n for own in group for n in own[2]]
        if names != list(range(1, len(names) + 1)):
            for number, own in enumerate(group, 1): own[2] = (number,)
    return groups


def way(bars):
    """The bars in the order in which they are played: repeats and endings, then the jump back, without its repeats, to Fine or by the coda."""
    marks = [b["marks"] for b in bars]
    groups = [g for g in endings(marks) if len(g) > 1]
    lasts, back = {g[-1][1] for g in groups}, {i: next(m[1] for m in own if m[0] == "back") for i, own in enumerate(marks) if any(m[0] == "back" for m in own)}
    for group in groups:
        for _, end, numbers in group[:-1]: back[end] = max(numbers) + 1
        for own in group:
            for i in range(own[0], own[1]): back.pop(i, None)
        if back.get(group[-1][1], 0) and len(group[-1][2]) < 2: back.pop(group[-1][1])
    # A repeat at the very end without a beginning of its own leads back to the top for the solos, and a chorus is played once, with its last ending.
    begins = {i for i, own in enumerate(marks) if "begin" in own}
    for i in [i for i in back if i >= len(bars) - 3 and not any(end < b for b in begins for end in [max([k for k in back if k < i] + [e[1] for g in groups for e in g if e[1] < i] + [-1])])]:
        if not any(g[0][0] <= i <= g[-1][1] for g in groups): back.pop(i)
    codas = [i for i, own in enumerate(marks) if "coda" in own]
    # Two signs for the coda, as some files have them: the first leads there, the second is it.
    leave = next((i for i, own in enumerate(marks) if "tocoda" in own), codas[0] if len(codas) > 1 else None)
    coda = next((i for i in codas if leave is not None and i > leave), None)
    out, at, begin, times, jumped = [], 0, 0, 1, False
    while at < len(bars):
        if len(out) > 1000: raise Unfit("no way through it")
        own = marks[at]
        if "begin" in own and begin != at: begin, times = at, 1
        group = next((g for g in groups if g[0][0] == at), None)
        if group:
            # After the jump the last ending is taken, or the one with Fine or the way to the coda.
            wanted = next((e for e in group if any("fine" in marks[i] or i == leave for i in range(e[0], e[1] + 1))), group[-1]) if jumped else next((e for e in group if times in e[2]), group[-1])
            if wanted[0] != at:
                at = wanted[0]; own = marks[at]
        out.append(at)
        if jumped and "fine" in own: break
        if jumped and leave == at and coda is not None: at = coda; leave = None; continue
        if at in back and not jumped and times < back[at]:
            at, times = begin, times + 1
            continue
        inside = next((g for g in groups for e in g[:-1] if e[0] <= at <= e[1]), None)
        if inside and jumped and at == next(e[1] for e in inside if e[0] <= at <= e[1]): at = inside[-1][1] + 1; continue
        if at in back or at in lasts: begin, times = at + 1, 1
        if not jumped and ("dacapo" in own or "dalsegno" in own):
            if "dacapo" in own: at = 0
            else: at = next((i for i, m in enumerate(marks) if "segno" in m), None)
            if at is None: raise Unfit("a jump to a sign that is not there")
            jumped = True
            continue
        at += 1
    return out


def written(bar, minor):
    """Its notes and chords as the app reads them."""
    return ([[*(n[0] or [-1, 0]), n[1], n[2], *n[3], int(n[4])] for n in bar["notes"]],
            [[c[0]] + place(*c[1], bar["sharps"], minor) + [c[2]] + (place(*c[3], bar["sharps"], minor) if c[3] else []) for c in bar["chords"]])


def song(bars, minor, hold=leads.HOLD):
    """The whole tune as it is played. Bars that a repeat cuts in two are joined, and rests stand before an upbeat."""
    order = way(bars)
    # A chorus that is played twice, with two endings, is the same music twice.
    for middle in range(24, len(order) - 23):
        if order[middle] <= 2 and order[middle] in order[:3] and len(order) - middle >= 24 and max(order[:middle]) >= len(bars) - 8: order = order[:order.index(order[middle])] + order[middle:]; break
    if len({(bars[i]["time"], bars[i]["sharps"]) for i in order}) > 1: raise Unfit("another metre or key within it")
    first = bars[order[0]]; whole = 1920 * first["time"][0] // first["time"][1]; beat = 720 if first["time"][1] == 8 else 480
    out, part = [], None
    for number, index in enumerate(order):
        bar = bars[index]
        if bar["ticks"] is None: raise Unfit("a bar: " + bar["unfit"])
        if any(c[1] is None for c in bar["chords"]): raise Unfit("bars without a chord")
        notes, chords = written(bar, minor)
        if not bar["full"]:
            if bar["ticks"] > whole: raise Unfit("a bar: too long")
            if part is None and number + 1 < len(order) and not bars[order[number + 1]]["full"]: part = notes, chords, bar["ticks"]; continue
            if part and part[2] + bar["ticks"] == whole: notes, chords = part[0] + notes, part[1] + [[c[0] + part[2]] + c[1:] for c in chords]
            elif part: raise Unfit("a bar: not full")
            else:
                gap = whole - bar["ticks"]
                rests = fill(gap)
                if number == 0: notes, chords = rests + notes, [[c[0] + gap] + c[1:] for c in chords]
                elif number == len(order) - 1: notes = notes + rests
                else: raise Unfit("a bar: not full")
        elif part: raise Unfit("a bar: not full")
        part = None
        out.append((notes, chords))
    if part: raise Unfit("a bar: not full")
    # A chord just before the beat belongs to the beat.
    for at, (_, chords) in enumerate(out):
        for c in chords:
            if c[0] % beat: c[0] = round(c[0] / beat) * beat if c[0] % beat * 2 != beat else c[0] + beat // 2
        late = [c for c in chords if c[0] >= whole]
        chords[:] = [c for c in chords if c[0] < whole]
        if late and at + 1 < len(out):
            out[at + 1][1][:] = [[0] + c[1:] for c in late] + out[at + 1][1]
    stood = 0
    for _, chords in out:
        chords[:] = [c for i, c in enumerate(chords) if c not in chords[:i]]
        if len({c[0] for c in chords}) < len(chords): raise Unfit("two chords on one beat")
        for at in [c[0] / whole for c in chords] + [1]:
            if stood + at > hold: raise Unfit("a symbol that stands for too many bars")
            stood = 1 + stood if at == 1 else -at
    played = [n for notes, _ in out for n in notes if n[0] >= 0]
    if not any(chords for _, chords in out[:3]): raise Unfit("no chord at the beginning")
    if len(played) < 1.5 * len(out): raise Unfit("hardly any notes")
    empty = max((len(list(g)) for k, g in itertools.groupby(out, lambda bar: all(n[0] < 0 for n in bar[0])) if k), default=0)
    if empty > 4: raise Unfit("bars without a tune")
    lift = 0
    while sum(12 * ((n[0] + lift) // 7 + 1) + SCALE[n[0] % 7] + n[1] for n in played) < 60 * len(played): lift += 7
    different, places = [], []
    for notes, chords in out:
        own = dict(n=[[n[0] + lift * (n[0] >= 0)] + n[1:] for n in notes], c=chords)
        if own not in different: different.append(own)
        places.append(different.index(own))
    different[places[-1]]["n"][-1][-1] = 0
    return dict(time=list(first["time"]), sharps=first["sharps"], bars=different, order=places, phrases=phrases(different, places, first["time"]))


def fill(ticks):
    """Rests of so many ticks."""
    out = []
    for kind in (2, 4, 8, 16):
        while ticks >= 1920 / kind: out.append([-1, 0, kind, 0, 1, 1, 0]); ticks -= 1920 // kind
    if ticks: raise Unfit("a bar: an upbeat of triplets")
    return out


def phrases(bars, order, time):
    """The ticks at which a phrase begins, the first note's among them: the best way through all notes, by the gap before each and by the length."""
    whole = 1920 * time[0] / time[1]
    notes, held = [], False
    for number, index in enumerate(order):
        at = number * whole
        for step, _, kind, dots, actual, normal, tied in bars[index]["n"]:
            ticks = whole if kind == 0 else 1920 / kind * (2 - 0.5 ** dots) * normal / actual
            if step >= 0:
                if held: notes[-1][1] += ticks
                else: notes.append([at, ticks])
            held = step >= 0 and bool(tied); at += ticks
    n = len(notes)
    # So many bars that about nine notes stand in them.
    long = min((2, 4, 8), key=lambda size: abs(math.log2(size * n / len(order) / 9)))
    steps = [b[0] - a[0] for a, b in zip(notes, notes[1:])]; usual = sum(steps) / len(steps)
    gap = [0.0] + [math.log2(max(0.1, (2 * (b[0] - a[0]) - a[1]) / usual)) for a, b in zip(notes, notes[1:])]
    where = [a[0] / whole for a in notes] + [sum(notes[-1]) / whole]
    best, back = [0.0] + [-1e9] * n, [0] * (n + 1)
    for j in range(1, n + 1):
        for i in range(max(0, j - 60), j):
            if j - i < 3 and not (i == 0 and j == n): continue
            size = where[j] - where[i]
            value = best[i] + (0.5 * gap[j] if j < n else 0) - math.log2(max(size, 0.2) / long) ** 2 - (2 * abs(size - round(size)) if i else 0)
            if value > best[j]: best[j], back[j] = value, i
    out, j = [], n
    while j > 0: j = back[j]; out.append(round(notes[j][0]))
    return out[::-1]


def main(path, out_path, *lists):
    works, left = json.loads(lzma.open(path).read()), collections.Counter()
    files = {entry["id"]: entry["file"] if os.path.isabs(entry["file"]) else os.path.join(os.path.dirname(name), entry["file"]) for name in lists for entry in json.load(open(name))}
    holds = {entry["id"]: entry["hold"] for name in lists for entry in json.load(open(name)) if "hold" in entry}
    for work in works:
        work.pop("song", None)
        if work["id"] not in files: left["no file"] += 1; continue
        try:
            bars = leads.read(files[work["id"]])
            # Extracts that were made before the strokes were known.
            trace = lambda notes: json.dumps([[n[0] % 7 if n[0] >= 0 else -1] + n[1:] for n in notes])  # in any octave
            strokes = {trace(written(b | {"notes": b["strokes"]}, work["minor"])[0]) for b in bars if "strokes" in b}
            own = [e for e in work["extracts"] if not any(trace(b["n"]) in strokes for b in e["bars"])]
            if len(own) < len(work["extracts"]): print(work["title"], len(work["extracts"]) - len(own), "of", len(work["extracts"]), "extracts were strokes")
            work["extracts"] = own
            work["song"] = song(bars, work["minor"], holds.get(work["id"], leads.HOLD))
        except Unfit as why: left[str(why)] += 1
    works = [w for w in works if w["extracts"]]
    data = json.dumps(works, ensure_ascii=False, separators=(",", ":")).encode()
    open(out_path, "wb").write(lzma.compress(data, preset=9))
    songs = [w["song"] for w in works if "song" in w]
    print(len(works), "tunes,", len(songs), "whole;", len(data), "bytes; bars played:", collections.Counter(len(s["order"]) for s in songs).most_common(6))
    print("phrases of a song:", sum(len(s["phrases"]) for s in songs) / max(1, len(songs))); print("left out:", left.most_common())


if __name__ == "__main__": main(*sys.argv[1:])
