#!/usr/bin/env python3 -I
"""Counts how many songs and jazz standards have each progression of PianoTraining/Harmony.swift, and writes the numbers into its table.

  count-progressions.py CHORDONOMICON.csv IRB_FOLDER ../PianoTraining/Harmony.swift

Sources as in count-chords.py. Songs: every fifth one of Chordonomicon; jazz: the 1,186 standards of the iRb corpus. Chords
that follow each other count, repeats of one chord as one, in songs within a section.
Rows of triads: in songs only, where jazz charts write sevenths; a seventh or another added note makes no difference; the place in the key
counts. The key of a song is the one whose usual chords it has most of, its first and last chord more. Rows of sevenths: in both; a
sixth chord or a triad may stand for the major or minor seventh, but not for a dominant one. Those that end on the tonic count in
whichever key they stand, the others by their place in the key of the piece. Of a blues a triad may stand for any chord, and it counts only where
all of a section is choruses of it, since the songs have no bar lines; of the jazz blues bars 5 to 10 are given. Of 29 songs that this takes among 939 with bar
lines (McGill Billboard, Rock Corpus) 27 are blues, and they have 32; the chords alone took 51.
Rows with a moving bass: in songs only, as triads, with the note under the stroke."""
import collections, csv, glob, re, sys
from multiprocessing import Pool
csv.field_size_limit(1 << 30)
STEPS = {'C': 0, 'D': 2, 'E': 4, 'F': 5, 'G': 7, 'A': 9, 'B': 11}
def key(name): return (STEPS[name[0].upper()] + sum({'#': 1, 's': 1, 'b': -1, '-': -1}[c] for c in name[1:])) % 12

def song_kind(q):
    """Major, minor, dominant, half and wholly diminished, augmented; x is minor with a major seventh."""
    if q in ('dim', 'dim7', 'dimb7'): return 'd'
    if q.startswith('dim'): return 'h'
    if q.startswith('minmaj'): return 'x'
    if q.startswith('min'): return 'm'
    if q.startswith('aug'): return '+'
    return 'D' if re.match(r'(7|9|11|13|majs9)', q) else 'M'

def jazz_kind(q):
    q = q.strip(':')
    if q.startswith('h') or q.startswith('min7b5'): return 'h'
    if q.startswith('o'): return 'd'
    if q.startswith('min:maj'): return 'x'
    if q.startswith('min'): return 'm'
    if q.startswith('+'): return '+'
    return 'M' if q == '' or q.startswith(('maj', '^', '6', 'add', '69', 'sus')) else 'D'

MAJOR = {(0, 'M'): 3, (7, 'M'): 2, (5, 'M'): 2, (9, 'm'): 1.5, (2, 'm'): 1.2, (4, 'm'): 1, (10, 'M'): .3, (5, 'm'): .1, (2, 'M'): .1, (11, 'd'): .5}
MINOR = {(0, 'm'): 3, (10, 'M'): 1.8, (8, 'M'): 1.8, (5, 'm'): 1.6, (7, 'M'): 1.4, (7, 'm'): 1.2, (3, 'M'): 1.5, (2, 'd'): 1, (5, 'M'): .4}
plain = lambda kind: {'D': 'M', 'h': 'd', 'x': 'm'}.get(kind, kind)

def tonic(chords):
    count, best = collections.Counter((r, plain(k)) for r, k in chords), None
    for home in range(12):
        for minor, table in ((False, MAJOR), (True, MINOR)):
            value = sum(n * table.get(((r - home) % 12, k), -1) for (r, k), n in count.items()) / len(chords)
            own = (home, 'm' if minor else 'M')
            value += .5 * ((chords[0][0], plain(chords[0][1])) == own) + .5 * ((chords[-1][0], plain(chords[-1][1])) == own)
            if best is None or value > best[0]: best = (value, home, minor)
    return best[1:]

def low(place, kind, sign, tone):
    """The note under a stroke: V/3 is the fifth degree over its third."""
    if tone is None: return place % 12
    above = {'3': 4 if kind == 'M' else 3, '5': 6 if kind == 'd' else 7, '7': 11 if 'maj7' in sign else 10}[tone]
    return (place + above) % 12

SMALL = {'': 'm', '7': 'm', '6': 'm', '9': 'm', 'ø7': 'h', '°': 'd', '°7': 'd', '(maj7)': 'x'}
def rows(path):
    group, out = '', []
    for line in open(path).read().split('private static let table = """')[1].split('"""')[0].split('\n'):
        line = line.strip()
        if line.startswith('#'): group = line[2:]
        elif '|' in line:
            chords, basses = [], []
            for word in line.split('|')[1].split():
                m = re.fullmatch(r'([♭♯]?)([ivIV]+)([^:/]*)(?:/(\d))?(?::.*)?', word)
                place = [0, 2, 4, 5, 7, 9, 11][['i', 'ii', 'iii', 'iv', 'v', 'vi', 'vii'].index(m[2].lower())] + {'♭': -1, '♯': 1, '': 0}[m[1]]
                kind = SMALL[m[3]] if m[2].islower() else 'M' if m[3] in ('', 'maj7', '6') else 'D'
                basses.append((place % 12, plain(kind), low(place, plain(kind), m[3], m[4])))
                if not chords or chords[-1] != (place % 12, kind): chords.append((place % 12, kind))
            triads = not re.search(r'[679ø]', line.split('|')[1])
            if group == 'blues':
                chords = [(p, plain(k)) for p, k in chords]
                chords = chords[:len(chords) - chords[::-1].index((0, chords[0][1]))] if not line.startswith('Jazz') else chords[3:8]
            if group == 'bass':
                out.append((line, basses, 'bass', basses[0][1] == 'm'))
                continue
            # How it is looked for: triads at their place, sevenths at their place, sevenths in any key, a blues in any key.
            way = 'triads' if triads else 'blues' if group == 'blues' else 'any' if chords[-1][0] == 0 else 'place'
            out.append((line, chords, way, group in ('minor', 'jazzMinor') or chords[0] == (0, 'm')))
    return out

def choruses(seq, chords):
    """The tonics, 0 to 11, on which all of a section is choruses of this blues, each with or without a turnaround and with or without the fourth in bar 2."""
    def write(seq, home): return ''.join(chr((65 if k == 'M' else 97 if k == 'm' else 200) + (r - home) % 12) for r, k in seq)
    if chords[0][0]: chords = [(0, 'M'), *chords]
    own = write(chords, 0); one = own[2:] if own[1:3] == own[3:5] else own; home, quick = one[0], one[1] + one[0]
    turn = f'(?:(?:{quick})?H{home})?' if one[-1] == home else f'(?:{home}|[Ae]JcH{home})'
    whole = re.compile(f'H?{home}(?:(?:{quick})?{one[1:]}{turn})*(?:{quick})?{one[1:]}(?:{turn}(?:{quick})?|(?:{quick})?H|[Ae]JcH)?')
    plains = [(r, plain(k)) for r, k in seq]; plains = [c for i, c in enumerate(plains) if not i or c != plains[i - 1]]
    return {h for h in {r for r, _ in plains} if whole.fullmatch(text := write(plains, h)) and own in text}

def has(seq, chords, way):
    if way == 'blues': return bool(choruses(seq, chords))
    simple, exact = way == 'triads', way in ('triads', 'place')
    n = len(chords)
    for i in range(len(seq) - n + 1):
        shift = 0 if exact else (seq[i][0] - chords[0][0]) % 12
        if all((seq[i + j][0] - shift) % 12 == chords[j][0] and (plain(seq[i + j][1]) if simple else seq[i + j][1]) == chords[j][1] for j in range(n)): return True
    return False

def songs(job):
    texts, table = job; count, number = collections.Counter(), 0
    for text in texts:
        sections, strokes = [], []
        for part in re.split(r'<[^>]*>', text):
            seq, under = [], []
            for word in part.split():
                m = re.match(r'([A-G](?:s(?!us)|b)?)([^/]*)(?:/([A-G](?:s|b)?))?', word)
                if m: under.append((key(m[1]), plain(song_kind(m[2])), key(m[3] or m[1])))
                if m and (not seq or seq[-1] != (key(m[1]), song_kind(m[2]))): seq.append((key(m[1]), song_kind(m[2])))
            if seq: sections.append(seq); strokes.append(under)
        chords = [c for s in sections for c in s]
        if len(chords) < 4: continue
        number += 1
        home, minor = tonic(chords)
        def merged(seq, kind=plain):
            out = []
            for r, k in seq:
                c = ((r - home) % 12, kind(k))
                if not out or out[-1] != c: out.append(c)
            return out
        simple, exact = [merged(s) for s in sections], [merged(s, lambda k: k) for s in sections]
        def over(seq):
            out = []
            for r, k, b in seq:
                c = ((r - home) % 12, k, (b - home) % 12)
                if not out or out[-1] != c: out.append(c)
            return out
        moving = [over(s) for s in strokes]
        for index, (_, own, way, small) in enumerate(table):
            if way == 'bass':
                if minor == small and any(s[i:i + len(own)] == own for s in moving for i in range(len(s) - len(own) + 1)): count[index] += 1
                continue
            if way in ('triads', 'place') and minor != small: continue
            if any(has(s, own, way) for s in (simple if way in ('triads', 'blues') else exact)): count[index] += 1
    return number, count

if __name__ == '__main__':
    SONGS, IRB, TABLE = sys.argv[1:]
    table = rows(TABLE); parts, part = [], []
    for i, row in enumerate(csv.DictReader(open(SONGS, newline=''))):
        if i % 5 == 0: part.append(row['chords'])
        if len(part) == 4000: parts.append((part, table)); part = []
    parts.append((part, table))
    total, found = 0, collections.Counter()
    with Pool(3) as pool:
        for number, count in pool.imap_unordered(songs, parts): total += number; found += count
    tunes, jazz = 0, collections.Counter()
    for name in glob.glob(IRB + '/**/*.jazz', recursive=True):
        seq, home = [], None
        for line in open(name, errors='replace'):
            m = re.match(r'\*([A-Ga-g][-#]?):', line)
            if m and not home: home = (key(m[1]), m[1][0].islower())
            m = re.match(r'[\d.%]+([A-G][-#]?)([^/;(\s]*)', line)
            if m and (not seq or seq[-1] != (key(m[1]), jazz_kind(m[2]))): seq.append((key(m[1]), jazz_kind(m[2])))
        if not seq or not home: continue
        tunes += 1; placed = [((r - home[0]) % 12, k) for r, k in seq]; simple = []
        for r, k in placed:
            if not simple or simple[-1] != (r, plain(k)): simple.append((r, plain(k)))
        for index, (_, own, way, small) in enumerate(table):
            if way not in ('triads', 'bass') and (way != 'place' or home[1] == small) and has(simple if way == 'blues' else placed, own, way): jazz[index] += 1
    text = open(TABLE).read()
    for index, (line, *_) in enumerate(table):
        new = '|'.join(line.split('|')[:2]).rstrip() + f' | {1000 * found[index] / total:.0f} {1000 * jazz[index] / tunes:.0f}'
        text = text.replace('        ' + line + '\n', '        ' + new + '\n'); print(new)
    open(TABLE, 'w').write(text); print(total, 'songs,', tunes, 'standards')
