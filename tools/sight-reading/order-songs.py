#!/usr/bin/env python3 -I
"""Lists the whole songs of the .leads files for Improvisation, so that the app knows their order without opening them all when it starts.

    python3 -I order-songs.py ../../PianoTraining        reads *.leads (make-songs.py), SongOrder.swift and Harmony.swift; writes Whole.songs

A line for each song: id, title, key (MusicKey), bars from the first chord on, difficulty, whether its beginning can be varied, how often its
chords and progressions come (in songs, in jazz, in both), its chords, its progressions with their tonic, whether it is a blues of twelve bars.

How often: at each moment the chord that sounds and the most frequent progression that runs there have a share, of a thousand songs or
standards so many (count-together.py). The mean of their logarithms over the song, less one for each doubling of its length: a song of 64 bars
stands beside one of 32 whose chords are half as frequent."""
import glob, importlib.util, json, lzma, math, os, re, sys
here = os.path.dirname(os.path.abspath(__file__))
spec = importlib.util.spec_from_file_location("together", os.path.join(here, "..", "count-together.py"))
together = importlib.util.module_from_spec(spec); argv, sys.argv = sys.argv, sys.argv[:1]; spec.loader.exec_module(together); sys.argv = argv
KINDS = {"": "M", "maj": "M", "6": "M", "add": "M", "sus": "M", "(": "M", "m": "m", "m(maj7)": "x", "m7♭5": "h", "dim": "d", "aug": "+"}
RARE = 0.5


def kind(name):
    """As jazz_kind of count-progressions.py has it."""
    return next((KINDS[start] for start in sorted(KINDS, key=len, reverse=True) if start and name.startswith(start)), "M" if name == "" else "D")


def shares(text, name):
    rows = [row.split() for row in re.search(name + r' = """(.*?)"""', text, re.S)[1].replace("\n", ";").split(";") if row.strip()]
    return {row[0]: (float(row[1]), float(row[2]), float(row[1]) + float(row[2])) for row in rows}


def entry(tune, table, chords, progressions):
    song, bars = tune["song"], [tune["song"]["bars"][i] for i in tune["song"]["order"]]
    whole, home = 1920 * song["time"][0] // song["time"][1], (song["sharps"] * 7 + (9 if tune["minor"] else 0)) % 12
    changes = [(number * whole + c[0], (home + c[2]) % 12, c[3]) for number, bar in enumerate(bars) for c in bar["c"]]
    first = changes[0][0] // whole
    ends = [c[0] for c in changes[1:]] + [len(bars) * whole]
    spans = [(max(first * whole, start) if i else first * whole, end, root, name) for i, ((start, root, name), end) in enumerate(zip(changes, ends))]
    # The most frequent progression at each chord, by how often it comes.
    best, found = [(RARE,) * 3 for _ in spans], set()
    # A blues in major has a seventh on IV; without it its chords are those of many a folk tune.
    sevenths = {root for _, _, root, name in spans if kind(name) == "D"}
    for line, own, way, small in table:
        if way == "bass" or way in ("triads", "place") and small != tune["minor"]: continue
        ident, seq = line.split("|")[1].strip().replace(" ", "-").replace(":", "*"), []
        for index, (_, _, root, name) in enumerate(spans):
            chord = (root, together.p.plain(kind(name)) if way in ("triads", "blues") else kind(name))
            if seq and seq[-1][0] == chord: seq[-1][1].append(index)
            else: seq.append((chord, [index]))
        for i in range(len(seq) - len(own) + 1):
            tonic = (seq[i][0][0] - own[0][0]) % 12
            if way in ("triads", "place") and tonic != home or any(((seq[i + j][0][0] - tonic) % 12, seq[i + j][0][1]) != own[j] for j in range(len(own))): continue
            if way == "blues" and own[0][1] == "M" and (tonic + 5) % 12 not in sevenths: continue
            share = progressions.get(f"{ident}:{tonic}")
            if not share: continue
            found.add(f"{ident}:{tonic}")
            for j in range(len(own)):
                for index in seq[i + j][1]: best[index] = tuple(map(max, best[index], share))
    count = len(bars) - first; time = count * whole
    ranks = [sum((end - start) * (math.log2(max(RARE, chords.get(f"{root}:{name}", (0, 0, 0))[n])) + math.log2(best[i][n])) / 2 for i, (start, end, root, name) in enumerate(spans)) / time - math.log2(count / 32) for n in range(3)]
    # Its beginning, eight bars of it, is varied: with two notes and more in a bar the tune can be recognised.
    def notes(some): return sum(1 for bar in some for i, n in enumerate(bar["n"]) if n[0] >= 0 and not (i and bar["n"][i - 1][6] == 1 and bar["n"][i - 1][0] == n[0]))
    varies = count >= 8 and notes(bars[first:first + 4]) >= 8 and notes(bars[first + 4:first + 8]) >= 8
    # I in bars 1, 7 and 11, IV7 in bar 5, V or ii in bar 9.
    def at(number): return next((root - home) % 12 for start, end, root, _ in spans if start <= (first + number) * whole < end)
    blues = count == 12 and [at(n) for n in (0, 4, 6, 10)] == [0, 5, 0, 0] and at(8) in (7, 2) and (tune["minor"] or (home + 5) % 12 in sevenths)
    level = sum(e["level"] for e in tune["extracts"]) / len(tune["extracts"])
    return [tune["id"], tune["title"], song["sharps"] + (22 if tune["minor"] else 7), count, f"{level:.1f}", int(varies), " ".join(f"{r:.2f}" for r in ranks),
            " ".join(sorted({f"{root}:{name}" for _, _, root, name in spans})), " ".join(sorted(found)), int(blues)]


if __name__ == "__main__":
    folder = sys.argv[1]; text = open(folder + "/SongOrder.swift").read()
    chords, progressions, table = shares(text, "songsWithChord"), shares(text, "songsWithProgression"), together.p.rows(folder + "/Harmony.swift")
    tunes = [t for f in sorted(glob.glob(folder + "/*.leads")) for t in json.loads(lzma.decompress(open(f, "rb").read())) if t.get("song")]
    rows = sorted((entry(t, table, chords, progressions) for t in tunes), key=lambda r: (-float(r[6].split()[2]), r[0]))
    open(folder + "/Whole.songs", "w").write("\n".join("\t".join(map(str, r)) for r in rows) + "\n")
    print(len(rows), "songs,", sum(r[5] for r in rows), "whose beginning can be varied,", sum(r[9] for r in rows), "blues of twelve bars")
