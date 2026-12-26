#!/usr/bin/env python3 -I
"""Counts how often each chord symbol stands in songs and in jazz charts, for the frequency order of chord training.

  count-chords.py CHORDONOMICON.csv REAL-BOOK.csv IRB_FOLDER ../PianoTraining/ChordTypes.swift ../PianoTraining/ChordOrder.swift

Songs: Chordonomicon, chordonomicon_v2.csv, 680,000 songs from chord sheets that users wrote (arXiv 2410.22046, CC BY-NC 4.0;
huggingface.co/datasets/Musictheory94/Chordonomicon).
Jazz, both with the same weight: the Real Books, partitions/real-book/choco/chord_stats.csv of ChoCo (github.com/smashub/choco);
the iRb corpus, 1,186 standards from iReal charts (zenodo.org/records/3546040, CC BY 4.0), its unpacked .jazz files.
Every place where a chord is written counts; roots of the same key (C sharp, D flat) are one.
Chordonomicon writes C6 as Cadd13 and C5 as Cno3d. It has no C7#9, but a "Cmajs9", mostly on E like the E7#9 of guitar
sheets: counted as 7#9, "majs911s" as 7#9#11. It does not tell Cdim7 and Cm7b5 apart (its table gives Cdim7 the notes of
Cm7b5): both get half.
A chord that no source has gets a place by its kind and its root: a hundredth of what both let expect.
"""
import collections, csv, glob, re, sys
csv.field_size_limit(1 << 30)
SONGS, BOOK, IRB, TABLE, OUT = sys.argv[1:]
kinds = [l.split('|')[0].strip() for l in open(TABLE).read().split('"""')[1].split('\n') if '|' in l]
STEPS = {'C': 0, 'D': 2, 'E': 4, 'F': 5, 'G': 7, 'A': 9, 'B': 11}
def key(name): return (STEPS[name[0]] + sum({'#': 1, 's': 1, 'b': -1, '-': -1}[c] for c in name[1:])) % 12

songs, jazz, book, irb = (collections.Counter() for _ in range(4))
other = {n: collections.Counter() for n in ('songs', 'book', 'irb')}

C = {'': '', 'min': 'm', 'dim': 'dim', 'aug': 'aug', 'no3d': '5', 'sus2': 'sus2', 'sus4': 'sus4', 'add13': '6', 'minadd13': 'm6', 'add9': 'add9',
     'minadd9': 'm(add9)', 'add11': 'add11', 'minadd11': 'm(add11)', '7': '7', 'maj7': 'maj7', 'min7': 'm7', 'minmaj7': 'm(maj7)', 'dimb7': 'dim7',
     '7sus4': '7sus4', '7sus2': '7sus2', 'maj7sus2': 'maj7sus2', 'maj7sus4': 'maj7sus4', 'augmaj7': 'maj7♯5', '9': '9', 'maj9': 'maj9', 'min9': 'm9',
     'minmaj9': 'm(maj9)', 'dim9': 'm9♭5', 'minb9': 'm7♭9', 'augmaj9': 'maj9♯5', '11': '11', 'min11': 'm11', 'maj11': 'maj11', 'dim11': 'm11♭5',
     '13': '13', 'maj13': 'maj13', 'min13': 'm13', '7b9': '7♭9', 'majs9': '7♯9', 'majs911s': '7♯9♯11', '11s': '9♯11', 'maj911s': 'maj9♯11',
     'maj1311s': 'maj13♯11', '13b': '9♭13', '13b9': '13♭9', '11b9': '7♭9sus4'}
rows = 0
for row in csv.DictReader(open(SONGS, newline='')):
    rows += 1
    for word in re.sub(r'<[^>]*>', ' ', row['chords']).split(): other['songs'][word] += 1
words, other['songs'] = other['songs'], collections.Counter()
for word, n in words.items():
    m = re.fullmatch(r'([A-G](?:s(?!us)|b)?)([^/]*)(?:/([A-G](?:s|b)?))?', word)
    if not m: other['songs'][word] += n; continue
    root = key(m[1]); bass = (key(m[3]) - root) % 12 if m[3] else 0
    if m[2] == 'dim7': songs[root, 'dim7', bass] += n / 2; songs[root, 'm7♭5', bass] += n / 2
    elif m[2] in C: songs[root, C[m[2]], bass] += n
    else: other['songs'][m[2]] += n

B = {'maj': '', 'min': 'm', 'dim': 'dim', 'aug': 'aug', '(1,b3,b5)': 'dim', '(1,5)': '5', '(1,3,b5)': '(♭5)', 'min(s5,*5)': 'm(♯5)', 'sus4': 'sus4',
     'maj(2,*3)': 'sus2', 'sus4(b7)': '7sus4', 'sus4(b7,9)': '9sus4', '(1,4,5,b7,9,11,13)': '13sus4', 'sus4(b7,b9)': '7♭9sus4', 'maj6': '6', 'min6': 'm6',
     '6(9)': '6/9', 'min(6,9)': 'm6/9', '7': '7', 'maj7': 'maj7', 'min7': 'm7', 'min(7)': 'm(maj7)', 'hdim': 'm7♭5', 'hdim(9)': 'm9♭5', 'dim7': 'dim7', '7(b5,*5)': '7♭5',
     'aug(b7)': '7♯5', '7(s5,*5)': '7♯5', 'aug(7)': 'maj7♯5', 'min7(s5,*5)': 'm7♯5', '9': '9', 'maj9': 'maj9', 'min9': 'm9', '9(b5,*5)': '9♭5',
     '9(s5,*5)': '9♯5', 'aug(b7,9)': '9♯5', 'min(b7,9,11)': 'm11', 'maj(b7,9,11)': '11', '7(s11)': '7♯11', '7(#11)': '7♯11', '9(s11)': '9♯11',
     'maj9(#11)': 'maj9♯11', 'maj7(#11)': 'maj7♯11', 'maj7(s11)': 'maj7♯11', 'maj(b7,9,11,13)': '13', 'maj(7,9,11,13)': 'maj13', 'min(b7,9,11,13)': 'm13',
     'maj(b7,9,s11,13)': '13♯11', 'maj(7,9,s11,13)': 'maj13♯11', '(1,3,b5,b7,9,13)': '13♭5', '7(b9)': '7♭9', '7(s9)': '7♯9', '7(b13)': '7♭13',
     'maj(b7,b9,11,13)': '13♭9', 'maj(b7,b9,s11,13)': '13♭9♯11', '7(b5,*5,b9)': '7♭9♭5', '7(s5,*5,b9)': '7♭9♯5', '7(b5,*5,s9)': '7♯9♭5',
     '7(s5,*5,s9)': '7♯9♯5', '7(b9,s11)': '7♭9♯11', '7(b9,11,b13)': '7♭9♭13', '7(s9,s11,b13)': '7alt'}
DEGREE = {'1': 0, '2': 2, '3': 4, '4': 5, '5': 7, '6': 9, '7': 11, '9': 2, '11': 5, '13': 9}
for row in csv.DictReader(open(BOOK)):
    m, n = re.fullmatch(r'([A-G][b#]*):([^/]*)(?:/([b#s]*)(\d+))?', row['chord_str']), int(row['chord_cnt'])
    if not m or m[2] not in B: other['book'][m[2] if m else row['chord_str']] += n; continue
    # The Real Books write the seventh chord as a plain circle: read as "dim" in the source, as "dim7" by players; half each.
    bass = (DEGREE[m[4]] + sum(-1 if c == 'b' else 1 for c in m[3])) % 12 if m[4] else 0
    for kind in (('dim', 'dim7') if m[2] == 'dim' else (B[m[2]],)): book[key(m[1]), kind, bass] += n / (2 if m[2] == 'dim' else 1)

I = {'maj': '', '': '', ':maj': '', '^': '', ':min': 'm', 'o': 'dim', '+': 'aug', '5': '5', 'sus': 'sus4', '7sus': '7sus4', '9sus': '9sus4', '13sus': '13sus4',
     '7b9sus': '7♭9sus4', '7b13sus': '7♭13sus4', '6': '6', ':min6': 'm6', ':minb6': 'm♭6', '69': '6/9', ':min69': 'm6/9', 'add9': 'add9', 'maj#11': 'add♯11',
     '7': '7', ':maj7': 'maj7', 'maj7': 'maj7', ':min7': 'm7', 'min7': 'm7', ':min:maj7': 'm(maj7)', 'h7': 'm7♭5', 'h': 'm7♭5', ':min7b5': 'm7♭5', 'o7': 'dim7', '7b5': '7♭5',
     '7#5': '7♯5', ':maj7#5': 'maj7♯5', ':maj7b5': 'maj7♭5', ':min7#5': 'm7♯5', ':min#5': 'm(♯5)', '9': '9', ':maj9': 'maj9', '^9': 'maj9', ':min9': 'm9', ':min:maj9': 'm(maj9)',
     'h9': 'm9♭5', '9b5': '9♭5', '9#5': '9♯5', '11': '11', ':min11': 'm11', '7#11': '7♯11', '9#11': '9♯11', ':maj7#11': 'maj7♯11', 'maj7#11': 'maj7♯11',
     '^9#11': 'maj9♯11', '13': '13', '^13': 'maj13', ':maj13': 'maj13', ':min13': 'm13', '13#11': '13♯11', '7b9': '7♭9', '7#9': '7♯9', '7b13': '7♭13', '13b9': '13♭9', '13#9': '13♯9',
     '7b9b5': '7♭9♭5', '7b9#5': '7♭9♯5', '7#9b5': '7♯9♭5', '7#9#5': '7♯9♯5', '7b9#9': '7♭9♯9', '7b9#11': '7♭9♯11', '7#9#11': '7♯9♯11', '7b9b13': '7♭9♭13', '7alt': '7alt'}
files = glob.glob(IRB + '/**/*.jazz', recursive=True)
for name in files:
    for line in open(name, errors='replace'):
        m = re.match(r'[\d.%]+([A-G][-#]?)([^/;(\s]*)(?:/([A-G][-#]?))?', line)
        if not m: continue
        if m[2] not in I: other['irb'][m[2]] += 1; continue
        irb[key(m[1]), I[m[2]], (key(m[3]) - key(m[1])) % 12 if m[3] else 0] += 1

for name, counter in (('songs', songs), ('book', book), ('irb', irb)):
    lost = sum(other[name].values()); total = sum(counter.values())
    print(f'{name}: {total:.0f} chords, {lost / (lost + total):.2%} of no known kind:', other[name].most_common(12))
    assert lost / (lost + total) < .02 and set(k for _, k, _ in counter) <= set(kinds), set(k for _, k, _ in counter) - set(kinds)
for source in (book, irb):
    total = sum(source.values())
    for chord, n in source.items(): jazz[chord] += n / total / 2

shares = []
for source in (songs, jazz):
    total = sum(source.values()); share = collections.Counter({c: n / total for c, n in source.items()})
    pair, roots = collections.Counter(), collections.Counter()
    for (r, k, b), x in share.items(): pair[k, b] += x; roots[r] += x
    shares.append((share, pair, roots))
# A bass note for a kind of chord: on all roots, when songs have it 500 times or jazz ten times in the 220,000.
number = sum(songs.values())
pairs = {p for p, x in shares[0][1].items() if p[1] and x * number >= 500} | {p for p, x in shares[1][1].items() if p[1] and x >= 10 / 220000}
chords = [(r, k, 0) for k in kinds for r in range(12)] + [(r, k, b) for k, b in sorted(pairs, key=lambda p: (kinds.index(p[0]), p[1])) for r in range(12)]
def value(source, chord):
    share, pair, roots = source; r, k, b = chord
    # Kinds that a source does not have at all keep the order of the table.
    return share[chord] + .01 * (pair[k, b] or 1e-8 / (1 + kinds.index(k)) / (1 + b)) * roots[r]
found = [{c: value(s, c) for c in chords} for s in shares]
word = lambda c: f'{c[0]}:{c[1]}' + (f'|{c[2]}' if c[2] else '')
NAMES = 'C D♭ D E♭ E F F♯ G A♭ A B♭ B'.split()
name = lambda c: NAMES[c[0]] + c[1] + (f'/{NAMES[(c[0] + c[2]) % 12]}' if c[2] else '')
for title, rank in (('songs', lambda c: -found[0][c]), ('jazz', lambda c: -found[1][c]), ('both', lambda c: -found[0][c] - found[1][c])):
    order = sorted(chords, key=rank); all_ = -sum(map(rank, chords)); print(title + ':', ' '.join(map(name, order[:60])))
    so_far = 0; marks = [.5, .8, .9, .95, .99, .999]
    for i, c in enumerate(order, 1):
        so_far -= rank(c) / all_
        while marks and so_far >= marks[0]: print(f'  {marks.pop(0):.1%} of all written chords: the first {i}', end=';')
    first = {}
    for i, c in enumerate(order, 1): first.setdefault(c[1] + (f'/{c[2]}' if c[2] else ''), i)
    print('\n  first place of each kind:', ' '.join(f'{k or "major"}={i}' for k, i in list(first.items())[:70]))
missing = [k for k in kinds if not any(s[1][k, 0] for s in shares)]
print(len(chords), 'chords,', len(kinds), 'kinds,', len(pairs), 'kinds with a bass note; in no source:', missing)
# Per thousand million, songs and jazz; sorted by both.
order = sorted(chords, key=lambda c: -found[0][c] - found[1][c])
lines, line = [], ''
for c in order:
    text = f'{word(c)} {found[0][c] * 1e9:.0f} {found[1][c] * 1e9:.0f}'
    if len(line) + len(text) > 138: lines.append(line); line = ''
    line += ('; ' if line else '') + text
lines.append(line)
open(OUT, 'w').write(f'''/// Every chord with its share of all chords written in {round(rows, -3):,} songs and in the jazz charts of the Real Books and of
/// {len(files):,} standards, in thousand-millionths; the most frequent in both first. "0:m7|10" is Cm7 with B♭ in the bass.
/// Made by tools/count-chords.py.
let chordShares = """
    ''' + '\n    '.join(lines) + '''
    """
''')
