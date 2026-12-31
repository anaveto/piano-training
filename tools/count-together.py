#!/usr/bin/env python3 -I
"""Counts chords and progressions by one measure: of a thousand songs and of a thousand jazz standards, so many have it. Writes PianoTraining/SongOrder.swift.

  count-together.py CHORDONOMICON.csv IRB_FOLDER ../PianoTraining

Sources as in count-chords.py and count-progressions.py, whose tables of names and whose way of looking for a progression are used. A chord
counts on its root; a progression in the key in which it stands, on the tonic of the app's fifteen major or minor keys that has the same
sound. Songs: every fifth one of Chordonomicon; jazz: the 1,186 standards of the iRb corpus."""
import collections, csv, glob, importlib.util, os, re, sys
from multiprocessing import Pool
csv.field_size_limit(1 << 30)
spec = importlib.util.spec_from_file_location('progressions', os.path.join(os.path.dirname(os.path.abspath(__file__)), 'count-progressions.py'))
p = importlib.util.module_from_spec(spec); spec.loader.exec_module(p)
text = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), 'count-chords.py')).read()
names = {}
for name in 'CI': exec(re.search(rf'^{name} = \{{.*?\}}$', text, re.M | re.S)[0].replace('\\', ''), names)
SONGS, IRB, FOLDER = sys.argv[1:] if len(sys.argv) > 1 else (None, None, None)

def places(seq, chords, way):
    """The tonics, 0 to 11, on which the progression stands in a list of (root, kind); `seq` holds the real roots."""
    if way == 'blues': return p.choruses(seq, chords)
    n, found = len(chords), set()
    if way == 'triads':
        # A seventh or another added note makes no difference, so that C and C7 after each other are one.
        plain = [(root, p.plain(kind)) for root, kind in seq]; seq = [c for i, c in enumerate(plain) if not i or c != plain[i - 1]]
    for i in range(len(seq) - n + 1):
        shift = (seq[i][0] - chords[0][0]) % 12
        if shift not in found and all((seq[i + j][0] - shift) % 12 == chords[j][0] and seq[i + j][1] == chords[j][1] for j in range(n)): found.add(shift)
    return found

def count(tunes, table, triads):
    chords, rows, n = collections.Counter(), collections.Counter(), 0
    for own, sections, home, minor in tunes:
        n += 1; chords.update(own)
        for index, (_, seq, way, small) in enumerate(table):
            if way == 'bass' or way == 'triads' and not triads: continue
            at = set().union(*[places(s, seq, way) for s in sections])
            # By its place in the key: only on the tonic of the song. Else in whichever key it stands.
            if way in ('triads', 'place'): at = at & {home} if small == minor else set()
            for tonic in at: rows[index, tonic] += 1
    return chords, rows, n

def songs(part):
    parts, number = part
    def tunes():
        for i, row in enumerate(csv.DictReader(open(SONGS, newline=''))):
            if i % 5 or i // 5 % parts != number: continue
            own, sections = set(), []
            for piece in re.split(r'<[^>]*>', row['chords']):
                seq = []
                for word in piece.split():
                    m = re.fullmatch(r'([A-G](?:s(?!us)|b)?)([^/]*)(?:/([A-G](?:s|b)?))?', word)
                    if not m: continue
                    root = p.key(m[1])
                    for kind in ('dim7', 'm7♭5') if m[2] == 'dim7' else (names['C'][m[2]],) if m[2] in names['C'] else (): own.add((root, kind, (p.key(m[3]) - root) % 12 if m[3] else 0))
                    c = (root, p.song_kind(m[2]))
                    if not seq or seq[-1] != c: seq.append(c)
                if seq: sections.append(seq)
            every = [c for s in sections for c in s]
            if len(every) < 4: continue
            home, minor = p.tonic(every); yield own, sections, home, minor
    return count(tunes(), p.rows(FOLDER + '/Harmony.swift'), True)

def jazz():
    for name in glob.glob(IRB + '/**/*.jazz', recursive=True):
        own, seq, home = set(), [], None
        for line in open(name, errors='replace'):
            m = re.match(r'\*([A-Ga-g][-#]?):', line)
            if m and not home: home = (p.key(m[1]), m[1][0].islower())
            m = re.match(r'[\d.%]+([A-G][-#]?)([^/;(\s]*)(?:/([A-G][-#]?))?', line)
            if not m: continue
            root, c = p.key(m[1]), (p.key(m[1]), p.jazz_kind(m[2]))
            if m[2] in names['I']: own.add((root, names['I'][m[2]], (p.key(m[3]) - root) % 12 if m[3] else 0))
            if not seq or seq[-1] != c: seq.append(c)
        if seq and home: yield own, [seq], *home

if __name__ == '__main__':
    table = p.rows(FOLDER + '/Harmony.swift'); chords, rows, total = collections.Counter(), collections.Counter(), 0
    with Pool(3) as pool:
        for c, r, n in pool.imap_unordered(songs, [(12, i) for i in range(12)]): chords.update(c); rows.update(r); total += n
    jazzChords, jazzRows, standards = count(jazz(), table, False)
    # From one in a thousand on; what is rarer comes after all progressions.
    def lines(a, b, name):
        out = [(name(k), 1000 * a[k] / total, 1000 * b[k] / standards) for k in set(a) | set(b)]
        out = sorted([(n, x, y) for n, x, y in out if x >= 1 or y >= 1], key=lambda o: (-o[1] - o[2], o[0]))
        words, line = [], ''
        for n, x, y in out:
            word = f'{n} {x:.1f} {y:.1f}'
            if len(line) + len(word) > 138: words.append(line); line = ''
            line += ('; ' if line else '') + word
        return len(out), '\n    '.join(words + [line])
    ident = lambda i: table[i][0].split('|')[1].strip().replace(' ', '-').replace(':', '*')
    n, first = lines(chords, jazzChords, lambda k: f'{k[0]}:{k[1]}' + (f'|{k[2]}' if k[2] else ''))
    m, second = lines(rows, jazzRows, lambda k: f'{ident(k[0])}:{k[1]}')
    print(total, 'songs,', standards, 'standards,', n, 'chords,', m, 'progressions in a key')
    open(FOLDER + '/SongOrder.swift', 'w').write(f'''/// Of a thousand songs and of a thousand jazz standards, so many have this chord: "0:m7|10" is Cm7 with B♭ in the bass.
/// Made by tools/count-together.py from {total:,} songs and {standards:,} standards; what fewer than one in a thousand has is left out.
let songsWithChord = """
    {first}
    """

/// The same for a progression in one key: "I-V-vi-IV:7" is it on G.
let songsWithProgression = """
    {second}
    """
''')
