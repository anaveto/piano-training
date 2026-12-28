#!/usr/bin/env python3 -I
"""Finds in the tunes of the .leads files short ideas to copy in Improvisation, the frequent ones first.

    python3 -I make-ideas.py ../../PianoTraining        reads *.leads (make-leads.py, make-songs.py) and Harmony.swift; writes Tunes.ideas

Two kinds of lines. An idea of one bar over one chord, as it can be moved to any other chord:

    bar | in how many tunes | beats | steps of the scale from its first note | end | place of the first note over the chord's root, in steps | a tune

and a phrase over all the chords of a progression, bar for bar:

    phrase | in how many tunes | id of the progression | notes as key.from.to, the key in half steps from the tonic | a tune

Only tunes in 4/4 and 2/2, only notes of the scale that goes with the chord. An idea is frequent when many tunes have it: the same rhythm and the same
steps, at whatever place of the scale; of the places the most frequent one is written."""
import collections, glob, json, lzma, os, re, sys
MAJOR, MINOR = (0, 2, 4, 5, 7, 9, 11), (0, 2, 3, 5, 7, 8, 10)
WHOLE = 1920


def pieces(folder):
    """Each tune with its bars as they are played: the whole song, else its extracts."""
    for path in sorted(glob.glob(os.path.join(folder, "*.leads"))):
        for tune in json.loads(lzma.decompress(open(path, "rb").read())):
            song = tune.get("song")
            for part in [dict(song, bars=[song["bars"][n] for n in song["order"]])] if song else tune["extracts"]:
                if part["time"] in ([4, 4], [2, 2]): yield tune, part["sharps"], part["bars"]


def length(n):
    return WHOLE if n[2] == 0 else 1920 / n[2] * (2 - .5 ** n[3]) * n[5] / n[4]


def line(bars, tonic):
    """Key in half steps from the tonic, start and end in beats; tied notes as one."""
    out, held = [], False
    for number, bar in enumerate(bars):
        at = number * WHOLE
        for n in bar["n"]:
            start, at = at, at + length(n)
            if n[0] < 0: held = False; continue
            key = 12 * (n[0] // 7) + MAJOR[n[0] % 7] + n[1] - tonic
            if held and out and out[-1][0] == key: out[-1][2] = at / 480
            else: out.append([key, start / 480, at / 480])
            held = n[6] == 1
    return out


def family(kind):
    if kind.startswith("m7♭5"): return "h"
    if kind.startswith("dim"): return "d"
    if kind.startswith("m") and not kind.startswith("maj"): return "m"
    if kind in ("", "6") or kind.startswith(("maj", "add", "sus", "(")): return "M"
    return "D" if kind[:1] in "791" and kind[:1] else "x"


def halves(bars):
    """The chord of each half bar: half steps from the tonic, letter from the tonic, family."""
    out, now = [], None
    for bar in bars:
        for half in (0, 1):
            here = [c for c in bar["c"] if half * WHOLE / 2 <= c[0] < (half + 1) * WHOLE / 2]
            if here: now = (here[0][2] % 12, here[0][1] % 7, family(here[0][3]))
            out.append(now)
    return out


def progressions(folder):
    text = open(os.path.join(folder, "Harmony.swift"), encoding="utf-8").read()
    steps, kinds = {"I": 0, "II": 2, "III": 4, "IV": 5, "V": 7, "VI": 9, "VII": 11}, {}
    for row in max(re.findall(r'"""(.*?)"""', text, re.S), key=lambda block: block.count("|")).split("\n"):
        parts = [part.strip() for part in row.split("|")]
        if len(parts) < 2 or not parts[1]: continue
        halves = []
        for chord in parts[1].split():
            sign, roman, kind = re.match(r"([♭♯]?)([IV]+|[iv]+)(.*)$", chord).groups()
            kind, _, beats = kind.partition(":"); kind = kind.split("/")[0]
            kind = "h" if kind[:1] == "ø" else "d" if kind[:1] == "°" else "m" if roman.islower() else "M" if kind in ("", "6") or kind.startswith(("maj", "(", "add", "sus")) else "D"
            halves += [((steps[roman.upper()] + {"♭": -1, "♯": 1, "": 0}[sign]) % 12, kind)] * round(2 * float((beats or "1").replace("½", ".5")))
        kinds[parts[1].replace(" ", "-").replace(":", "*")] = halves
    return kinds


def number(value): return f"{value:g}"


def main(folder):
    bars, phrases, known = collections.defaultdict(lambda: collections.defaultdict(set)), collections.defaultdict(set), progressions(folder)
    alike = {"M": "M", "D": "M", "m": "m", "h": "h", "d": "d"}
    for tune, sharps, own in pieces(folder):
        tonic = (sharps * 7 + (9 if tune["minor"] else 0)) % 12
        notes, chords, scale = line(own, tonic), halves(own), MINOR if tune["minor"] else MAJOR
        for n in range(len(own)):
            here = [note for note in notes if n * 4 <= note[1] < n * 4 + 4]
            chord = chords[2 * n]
            # One chord, two notes at least, all of them in the key, none held into the bar.
            if not chord or chord != chords[2 * n + 1] or not 2 <= len(here) <= 8 or any(note[1] < n * 4 < note[2] - .01 for note in notes): continue
            if any(note[0] % 12 not in scale for note in here) or chord[0] not in scale: continue
            places = [7 * (note[0] // 12) + scale.index(note[0] % 12) for note in here]
            beats = [number(note[1] - n * 4) for note in here]
            if any(value * 4 % 1 for note in here for value in note[1:]): continue
            key = (",".join(beats), ",".join(str(place - places[0]) for place in places), number(min(4, here[-1][2] - n * 4)))
            bars[key][(places[0] - scale.index(chord[0])) % 7].add(tune["id"])
        for name, want in known.items():
            if len(want) % 2: continue
            for n in range(0, len(chords) - len(want) + 1, 2):
                if not all(a and a[0] == b[0] and alike.get(a[2]) == alike.get(b[1]) for a, b in zip(chords[n:], want)): continue
                begin, end = 2 * n, 2 * n + 2 * len(want)
                here = [[key, start - begin, min(stop, end) - begin] for key, start, stop in notes if begin <= start < end]
                # What does not lie on a sixteenth does not go on the staff of the page.
                if any(value * 4 % 1 for note in here for value in note[1:]) or len(here) < len(want) / 2 or len(here) > 4 * len(want): continue
                low = min(note[0] for note in here) // 12 * 12
                phrases[(name, ";".join(f"{key - low}/{number(start)}/{number(stop)}" for key, start, stop in here))].add(tune["id"])
    rows, titles = [], {tune["id"]: tune["title"].replace("\t", " ") for tune, _, _ in pieces(folder)}
    for (beats, steps, end), places in bars.items():
        tunes = set().union(*places.values()); place = max(places, key=lambda p: (len(places[p]), -p))
        rows.append((-len(tunes), beats.count(","), f"bar\t{len(tunes)}\t{beats}\t{steps}\t{end}\t{place}\t{titles[min(places[place])]}"))
    order = {name: n for n, name in enumerate(known)}
    long = sorted((order[name], -len(tunes), notes.count(";"), f"phrase\t{len(tunes)}\t{name}\t{notes}\t{titles[min(tunes)]}") for (name, notes), tunes in phrases.items())
    # What one tune alone has is no frequent idea.
    rows = [row[2] for row in sorted(rows) if -row[0] >= 3]
    open(os.path.join(folder, "Tunes.ideas"), "w", encoding="utf-8").write("\n".join(rows + [row[3] for row in long]) + "\n")
    print(f"{len(rows)} ideas of one bar that at least three tunes have, of {len(bars)}; {len(long)} phrases over {len({row[0] for row in long})} of {len(known)} progressions")


if __name__ == "__main__": main(sys.argv[1])
