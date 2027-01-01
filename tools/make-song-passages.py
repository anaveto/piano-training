#!/usr/bin/env python3 -I
"""Passages of tunes with chord symbols for Theory: which chord, where a dominant or ii–V leads, which scale goes with a chord outside the key; and the form of
whole tunes. The chords are those of the lead sheets, the form is found by comparing the parts of a tune with each other.
  make-song-passages.py Songs.passages NAME.leads... [--sources FOLDER.json] [--check IRB] [--counts OUT.json]
FOLDER.json: {tune id: MusicXML file}; from the words sung there come verse and chorus. IRB: the folder with the .jazz files of iRb, whose section letters tell how many
forms were found right. OUT.json: in how many of 1,000 tunes each thing is, for count-theory.py. The file: JSON, LZMA, {"chart": [...], "lead": [...], "aims": [...], "suits": [...], "returns": [...], "built": [...], "part": [...], "repeats": [...], "onward": [...], "between": [...], "chain": [...], "pattern": [...], "swap": [...]}, each entry a list
[tune id@first bar-end, level 1 to 10, minor, from, to, more, ...]; from and to in ticks of the passage; chords as letters and half steps from the tonic of the signature's major key."""
import sys, json, lzma, collections, re, os, glob, random, importlib.util, unicodedata
import xml.etree.ElementTree as ET, zipfile
MAJ = [0, 2, 4, 5, 7, 9, 11]; MOST = 80
def key(step, alter): octave, letter = divmod(step, 7); return 12 * (octave + 1) + MAJ[letter] + alter
def read(song):
    """Bar by bar as it is played: the notes (beat, key, length) and the chords (tick, ticks, letter, half steps, type, has another bass)."""
    whole = 1920 * song['time'][0] // song['time'][1]; bars, last, hold = [], None, False
    for i in song['order']:
        at, notes = 0, []
        for n in song['bars'][i]['n']:
            length = whole if n[2] == 0 else 1920 / n[2] * (2 - 0.5 ** n[3]) * n[5] / n[4]
            if n[0] >= 0:
                k = key(n[0], n[1])
                if not (hold and last == k): notes.append((at / 480, k, length / 480))
                last, hold = k, n[6] == 1
            else: hold = False
            at += length
        bars.append([notes, [(c[0], c[1], c[2], c[3], len(c) > 4) for c in song['bars'][i]['c']]])
    return bars, whole
# The names of chords in tunes, by half steps above the tonic and kind; those that the numerals of Theory have.
SEVENTH = {'maj': 'maj7', 'm': 'm7', '7': '7'}
MAJOR = {'': {0: 'I', 2: 'V/V', 4: 'V/vi', 5: 'IV', 7: 'V', 9: 'V/ii', 11: 'V/iii', 10: '♭VII', 8: '♭VI', 3: '♭III', 1: '♭II'},
         'maj7': {0: 'Imaj7', 5: 'IVmaj7', 8: '♭VImaj7', 3: '♭IIImaj7', 10: '♭VIImaj7', 1: '♭IImaj7'},
         'm': {2: 'ii', 4: 'iii', 9: 'vi', 5: 'iv', 7: 'v', 0: 'i'}, 'm7': {2: 'ii7', 4: 'iii7', 9: 'vi7', 5: 'iv7', 7: 'v7', 0: 'i7', 3: '♭iii7', 6: '♯iv7', 10: '♭vii7', 11: 'vii7'},
         '7': {7: 'V7', 2: 'V7/V', 9: 'V7/ii', 4: 'V7/vi', 11: 'V7/iii', 8: '♭VI7', 1: '♭II7', 3: '♭III7'},
         'm7♭5': {2: 'iiø7', 11: 'viiø7', 6: '♯ivø7', 4: 'iiiø7'}, 'dim7': {3: '♭iii°7', 6: '♯iv°7', 11: 'vii°7', 1: 'vii°7/ii', 8: 'vii°7/vi'}, 'dim': {11: 'vii°'}}
MINOR = {'': {0: 'I', 3: '♭III', 8: '♭VI', 10: '♭VII', 5: 'IV', 7: 'V', 1: '♭II', 2: 'V/V'}, 'maj7': {3: '♭IIImaj7', 8: '♭VImaj7', 1: '♭IImaj7'}, 'm': {0: 'i', 5: 'iv', 7: 'v', 2: 'ii'},
         'm7': {0: 'i7', 5: 'iv7', 7: 'v7', 2: 'ii7'}, '7': {7: 'V7', 0: 'V7/iv', 2: 'V7/V', 8: '♭VI7'}, 'm7♭5': {2: 'iiø7'}, 'dim7': {11: 'vii°7', 6: 'vii°7/V'}, 'dim': {2: 'ii°', 11: 'vii°'}}
def reaches(name, type_):
    """Whether a chord of this type is the one that is named: iii in C is E minor, and a tune that goes to E does not reach it."""
    return (kind(type_) in ('m', 'm7')) == name.lstrip('♭♯')[0].islower()
def kind(t):
    if t in ('', '6', '6/9', 'add9'): return ''
    if t in ('maj7', 'maj9', 'maj13', 'maj7♯11', 'maj9♯11'): return 'maj7'
    if t in ('m7', 'm9', 'm11', 'm13'): return 'm7'
    if t in ('m', 'm6', 'm(add9)', 'm6/9', 'm(maj7)'): return 'm'
    if t in ('m7♭5', 'm9♭5'): return 'm7♭5'
    if t in ('dim', 'dim7'): return t
    if t.startswith(('7', '9', '13')) and 'sus' not in t: return '7'
def named(chord, rest, minor):
    """'V7/V' for a chord and those after it (letter, half steps, type)."""
    own, r = kind(chord[2]), chord[1]; after = rest[0] if rest else None; goal = next((c for c in rest if c[1] != r), None)
    if own is None: return None
    if own == '7' and after:
        # What it is goes by where it leads, on the notes that can be both.
        falls = (after[1] - r) % 12 == 5
        if minor: r7 = {10: 'V7/♭III' if falls else '♭VII7', 5: 'V7/♭VII' if falls else 'IV7', 3: 'V7/♭VI' if falls else None}.get(r)
        else: r7 = {0: 'V7/IV' if falls else 'I7', 10: 'V7/♭III' if falls else '♭VII7', 5: 'V7/♭VII' if falls and after[1] == 10 else 'IV7', 3: 'V7/♭VI' if falls else '♭III7'}.get(r)
        if r7: return r7
    name = (MINOR if minor else MAJOR).get(own, {}).get(r)
    # The name after the slash is the chord that comes: a fourth above V, a half step above vii°.
    return name if not name or '/' not in name or goal and (goal[1] - r) % 12 == (1 if name.startswith('vii') else 5) else None
GOALS = {False: {0: 'I', 5: 'IV', 7: 'V', 2: 'ii', 9: 'vi', 4: 'iii'}, True: {0: 'i', 5: 'iv', 7: 'V', 3: '♭III', 8: '♭VI', 10: '♭VII'}}
def way(roots):
    """What the roots of a row of chords do, all of them the same."""
    steps = [(b - a) % 12 for a, b in zip(roots, roots[1:])]
    if len(steps) >= 3 and all(s in (5, 6) for s in steps) and steps.count(6) <= 1: return 'fifths'
    if len(steps) >= 3 and all(s in (8, 9) for s in steps): return 'thirds'
    if len(steps) >= 3 and all(s in (10, 11) for s in steps): return 'down'
    if len(steps) >= 3 and all(s in (1, 2) for s in steps): return 'up'
    if len(steps) >= 4 and roots[0] != roots[1] and all(a == b for a, b in zip(roots, roots[2:])): return 'between'
def chains(roots, least=4):
    """The longest rows of one way: (first, end, name)."""
    at = 0
    while at + least <= len(roots):
        end = next((e for e in range(min(len(roots), at + 9), at + least - 1, -1) if way(roots[at:e])), None)
        if end: yield at, end, way(roots[at:end]); at = end - 1
        else: at += 1
def repeated_pattern(bars, at, size):
    """By how many steps of the staff the next bars bring the notes of these again, all alike; a bar is a list of (on, length, step)."""
    a, b = ([[(on, length) for on, length, _ in bar] for bar in bars[k:k + size]] for k in (at, at + size))
    if a != b or sum(map(len, a)) < 3 * size + 1: return None
    off = {y[2] - x[2] for p, q in zip(bars[at:at + size], bars[at + size:at + 2 * size]) for x, y in zip(p, q)}
    return off.pop() if len(off) == 1 and len({n[2] for bar in bars[at:at + size] for n in bar}) > 2 else None
def tonic(song, minor): return (7 * song['sharps'] + 9 * minor) % 12
# MARK: The form
def tune(a, b, by=0):
    """How much of the tune of two bars is the same, 0 to 1: the notes in pairs at the same place. `by`: half steps between them."""
    if not a and not b: return None
    used, hit = set(), 0
    for x in a:
        best = None
        for j, y in enumerate(b):
            if j in used or abs(x[0] - y[0]) > 0.51: continue
            far = abs(x[1] + by - y[1]) % 12; far = min(far, 12 - far); value = (1 if far == 0 else 0.3 if far <= 2 else 0) * (1 - 0.4 * abs(x[0] - y[0]))
            if best is None or value > best[0]: best = value, j
        if best and best[0] > 0: used.add(best[1]); hit += best[0]
    return 2 * hit / (len(a) + len(b))
def likeness(bars, i, j, count, by=0):
    own = [x for x in (tune(bars[i + k][0], bars[j + k][0], by) for k in range(count) if i + k < len(bars) and j + k < len(bars)) if x is not None]
    return sum(own) / len(own) if own else 0
def harmony(bars, i, j, count):
    """How much of the time two parts have the same root."""
    def roots(first):
        now, own = next((c[2] for _, chords in reversed(bars[:first]) for c in reversed(chords)), None), []
        for _, chords in bars[first:first + count]:
            for half in (0, 960):
                now = next((c[2] for c in reversed(chords) if c[0] <= half), now); own.append(now)
        return own
    a, b = roots(i), roots(j); return sum(x == y for x, y in zip(a, b)) / max(1, min(len(a), len(b)))
def begin(bars, whole):
    """1 where the tune starts with an upbeat that has a bar of its own."""
    return 1 if len(bars) % 4 == 1 and len(bars) > 8 and (not bars[0][1] or bars[0][1][0][0] > 0 or not bars[0][0] or bars[0][0][0][0] >= 1) else 0
def letters(bars, first, size, count):
    """The parts of so many bars by letters: 'AABA'. None where it is not clear whether two are the same."""
    names, own = [], []
    for g in range(count):
        here = first + g * size; name = None
        for before, letter in names:
            like, whole = likeness(bars, before, here, size * 3 // 4), likeness(bars, before, here, size)
            # The endings differ. The same tune higher or lower, another one over the same chords, or about the same: no clear answer.
            if like >= 0.6 and whole >= 0.6: name = name or letter
            elif like > 0.4 or max(likeness(bars, before, here, size * 3 // 4, by) for by in range(1, 12)) > 0.7 or harmony(bars, before, here, size) > 0.75: return None
        if name is None: name = 'ABCDEFGH'[len({l for _, l in names})]
        names.append((here, name)); own.append(name)
    return ''.join(own)
def blues(song, bars, first):
    """Twelve bars that go I, IV in the fifth, I in the seventh, and V or ii in the ninth or tenth."""
    if (len(bars) - first) % 12 or len(bars) - first > 24: return False
    now, roots = None, []
    for _, chords in bars[first:first + 12]:
        now = next((c[2] for c in chords if c[0] == 0), now); roots.append(now)
        if chords: now = chords[-1][2]
    return roots[0] == 0 and roots[4] == 5 and roots[6] in (0, 4) and (roots[8] in (7, 2) or roots[9] in (7, 2))
def form(song, bars, whole):
    first = begin(bars, whole); n = len(bars) - first
    if blues(song, bars, first): return first, 4, 'blues'
    for size, least, most in ((8, 32, 36), (4, 16, 18), (16, 64, 68)):
        if least <= n <= most: return first, size, letters(bars, first, size, 4)
    return first, 0, None
# MARK: Verse and chorus, by the words
def root(path):
    if not path.endswith('.mxl'): return ET.parse(path).getroot()
    files = zipfile.ZipFile(path); return ET.fromstring(files.read(next(n for n in files.namelist() if n.endswith('.xml') and not n.startswith('META'))))
def sung(work, path, songs):
    """What is sung in each bar as it is played, and what the score calls it."""
    bars = songs.leads.read(path); order = songs.way(bars)
    for middle in range(24, len(order) - 23):
        if order[middle] <= 2 and order[middle] in order[:3] and len(order) - middle >= 24 and max(order[:middle]) >= len(bars) - 8: order = order[:order.index(order[middle])] + order[middle:]; break
    out, part = [], None
    for number, i in enumerate(order):
        if bars[i]['full']: out.append((i,)); continue
        if part is None and number + 1 < len(order) and not bars[order[number + 1]]['full']: part = i; continue
        out.append((part, i) if part is not None else (i,)); part = None
    if len(out) != len(work['song']['order']): return None
    lines, marks = [], []
    for m in root(path).findall('part')[0].findall('measure'):
        own = collections.defaultdict(list)
        for lyric in m.iter('lyric'):
            if lyric.findtext('text'): own[lyric.get('number') or '1'].append(re.sub(r'\W', '', lyric.findtext('text').lower()))
        lines.append({k: ' '.join(v) for k, v in own.items()})
        texts = ' '.join((e.text or '') for tag in ('words', 'rehearsal') for e in m.iter(tag)).lower()
        marks.append('chorus' if re.search(r'\b(chorus|refrain)\b', texts) and 'last' not in texts else 'verse' if re.search(r'\bverse\b', texts) else None)
    seen, words, names = collections.Counter(), [], []
    for own in out:
        text = []
        for i in own:
            seen[i] += 1; line = lines[i]; numbers = sorted(line, key=lambda k: (len(k), k))
            if numbers: text.append(line[numbers[min(seen[i], len(numbers)) - 1]])
        words.append(' '.join(text)); names.append(next((marks[i] for i in own if marks[i] and seen[i] == 1), None))
    return words, names
def chorus(bars, words, names, first):
    """The bar in which the chorus begins after something else: the score says so, or the tune comes back there with the same words, twenty bars or more."""
    named = [i for i, n in enumerate(names) if n == 'chorus' and i >= first + 7]
    if named: return named[0]
    n = len(bars)
    for lag in range(20, n - 12):
        i = first + 7
        while i < n - lag:
            k = i
            while k < n - lag and (tune(bars[k][0], bars[k + lag][0]) or 1) > 0.7: k += 1
            if k - i >= 20:
                a, b = (set(' '.join(words[s:s + k - i]).split()) for s in (i, i + lag))
                if a and len(a & b) >= 0.8 * len(a | b):
                    # It begins with its first full bar, on the grid of four from the beginning on.
                    at = next((x for x in range(i, i + 3) if (x - first) % 4 == 0), None)
                    return at if at is not None and at >= first + 8 else None
            i = max(k, i + 1)
    return None
def turns_of(w, path, songs, bars, whole):
    """Where the tune, as it is written, goes on with another bar than the next one on the page. For each such place: ticks on the page, name, which time, the bar
    that comes, the bars of the page by their numbers in the tune as it is played, and the signs [bar, name, text]."""
    written = songs.leads.read(path); order, own = songs.way(written), w['song']['order']; marks = [b['marks'] for b in written]; groups = [g for g in songs.endings(marks) if len(g) > 1]
    if len(order) != len(own) or any(own[i] != own[order.index(a)] for i, a in enumerate(order)): return
    leaves = [(i, a, b) for i, (a, b) in enumerate(zip(order, order[1:])) if b != a + 1]; begin = 0
    def named(a, b): return ('capo' if 'dacapo' in marks[a] and b == 0 else 'segno' if 'dalsegno' in marks[a] and 'segno' in marks[b] else 'back') if b <= a else 'coda' if 'coda' in marks[b] else 'ending'
    backs = [a for i, a, b in leaves if named(a, b) == 'back']
    def first(number):
        """The note with which a bar begins; none where one is held over or a rest hides that."""
        n = next((n for n in w['song']['bars'][own[number]]['n'] if n[0] >= 0), None); return bars[number][0][0][1] % 12 if n and bars[number][0] and bars[number][0][0][1] == key(n[0], n[1]) else None
    for i, a, b in leaves:
        name = named(a, b)
        if name == 'back': begin = b
        group = next((g for g in groups if g[0][0] - 1 <= a <= g[-1][1]), None)
        low, high = (0, len(written) - 1) if name in ('capo', 'segno', 'coda') else (begin, group[-1][1] if group else min(a + 1, len(written) - 1))
        if not low <= min(a, b) <= max(a, b) <= high or high - low + 1 not in range(3, 33) or any(k not in order for k in range(low, high + 1)) or backs.count(a) > 1 and name == 'back': continue
        page = [order.index(k) for k in range(low, high + 1)]; signs = []
        for k in range(low, high + 1):
            here = marks[k]; put = lambda sign, text='': signs.append([k - low, sign, text])
            if 'begin' in here: put('opens')
            if k in backs: put('closes')
            for g in groups:
                for start, end, numbers in g:
                    if start <= k <= end: put('ending', ', '.join(map(str, numbers)))
            if 'segno' in here: put('segno')
            if 'coda' in here: put('coda')
            if 'tocoda' in here: put('jump', 'To Coda')
            if 'fine' in here: put('jump', 'Fine')
            way = ' al Coda' if any('coda' in m for m in marks) else ' al Fine' if any('fine' in m for m in marks) else ''
            if 'dacapo' in here: put('jump', 'D.C.' + way)
            if 'dalsegno' in here: put('jump', 'D.S.' + way)
        goal, near = first(i + 1), first(order.index(a + 1)) if a + 1 in order else None
        if goal is None or goal == near: continue
        yield (a - low) * whole, (a - low + 1) * whole, name, order[:i + 1].count(a), b - low, page, signs
def main(out_path, *paths):
    sources, irb, counts = {}, None, None
    if '--counts' in paths: at = paths.index('--counts'); counts = paths[at + 1]; paths = paths[:at] + paths[at + 2:]
    if '--check' in paths: at = paths.index('--check'); irb = paths[at + 1]; paths = paths[:at] + paths[at + 2:]
    if '--sources' in paths: at = paths.index('--sources'); sources = json.load(open(paths[at + 1])); paths = paths[:at] + paths[at + 2:]
    spec = importlib.util.spec_from_file_location('songs', os.path.join(os.path.dirname(os.path.abspath(__file__)), 'sight-reading/make-songs.py')); songs = importlib.util.module_from_spec(spec); spec.loader.exec_module(songs)
    works = [w for p in paths for w in json.loads(lzma.open(p).read()) if w.get('song')]
    out, why, forms, known = collections.defaultdict(list), collections.Counter(), {}, letters_of(irb) if irb else {}
    for w in works:
        song, minor = w['song'], int(w['minor']); bars, whole = read(song); n = len(bars); home = (5, 9) if minor else (0, 0)
        level = round(sum(e['level'] for e in w['extracts']) / max(1, len(w['extracts'])), 1); first = begin(bars, whole)
        at = lambda c: ((c[0] + home[0]) % 7, (c[1] + home[1]) % 12)
        chords = [(number * whole + c[0], (c[1], c[2], c[3]), c[4]) for number, (_, own) in enumerate(bars) for c in own]
        chords = [c for i, c in enumerate(chords) if i == 0 or c[1:] != chords[i - 1][1:]]
        names = [named(c[1], [k[1] for k in chords[i + 1:i + 9]], minor) for i, c in enumerate(chords)]
        ends = [c[0] for c in chords[1:]] + [n * whole]; seen = set()
        def passage(bar, count=4):
            """The bars around it, from the grid of four on."""
            start = first + (bar - first) // 4 * 4; return max(0, min(start, n - count))
        def put(name, start, count, a, b, group, *more):
            here = (name, group, tuple(song['order'][start:start + count]))
            if here in seen or b > (start + count) * whole or a < start * whole or sum(len(x[0]) for x in bars[start:start + count]) < 4: return
            seen.add(here); out[name].append([f"{w['id']}@{start}-{start + count}", level, minor, a - start * whole, b - start * whole, *more])
        for i, (tick, own, other) in enumerate(chords):
            name = names[i]; bar = tick // whole; end = min(ends[i], tick + 2 * whole)
            if not name or other or end - tick < 480: continue
            start = passage(bar); limit = (start + 4) * whole; there = {(k[0] // whole) for k, m in zip(chords, names) if m == name and start * whole <= k[0] < limit}
            put('chart', start, 4, tick, min(end, limit), name, *at(own), own[2], name, bar - start + 1 if len(there) == 1 else 0)
            # A chord outside the key, and its scale.
            tones = {(own[1] + s) % 12 for s in {'': (0, 4, 7), '7': (0, 4, 7, 10), 'm': (0, 3, 7), 'm7': (0, 3, 7, 10), 'maj7': (0, 4, 7, 11), 'm7♭5': (0, 3, 6, 10), 'dim7': (0, 3, 6, 9), 'dim': (0, 3, 6)}[kind(own[2])]}
            if not tones <= ({0, 2, 3, 5, 7, 8, 10, 11} if minor else set(MAJ)): put('suits', start, 4, tick, min(end, limit), name, *at(own), own[2], name)
            if i + 1 >= len(chords): continue
            # The tune goes on with the next two or three chords, all of them on this page.
            for more in (2, 3):
                after = list(range(i + 1, i + 1 + more)); last = after[-1]
                if last >= len(chords) or any(not names[j] or chords[j][2] for j in after): continue
                begin_ = max(0, min(passage(chords[last][0] // whole), n - 4)); far = (begin_ + 4) * whole
                if tick < begin_ * whole or chords[last][0] >= far or ends[last - 1] - chords[i + 1][0] < 480 or chords[i + 1][0] - tick < 480: continue
                put('onward', begin_, 4, tick, chords[i + 1][0], str(more), str(more), min(ends[last], far) - begin_ * whole, [[*at(chords[j][1]), kind(chords[j][1][2]), names[j]] for j in after])
            # The dominant of the next chord fits in between, over the tune of the second half of this one.
            to, half = GOALS[bool(minor)].get(chords[i + 1][1][1]), (tick + ends[i]) // 2; begin_ = passage(bar)
            if to and reaches(to, chords[i + 1][1][2]) and kind(own[2]) in ('', 'maj7', 'm', 'm7') and kind(chords[i + 1][1][2]) in ('', 'maj7', 'm', 'm7') and names[i + 1] and not chords[i + 1][2] and 960 <= ends[i] - tick <= 2 * whole and ends[i] < (begin_ + 4) * whole and (chords[i + 1][1][1] - own[1]) % 12 not in (0, 5):
                five = (chords[i + 1][1][1] + 7) % 12; tones, clash = 0, False
                for number in range(half // whole, (ends[i] - 1) // whole + 1):
                    for beat, k, length in bars[number][0]:
                        a = max(half, number * whole + beat * 480); b = min(ends[i], number * whole + (beat + length) * 480)
                        if b - a >= 240: step = (k - tonic(song, minor) - five) % 12; tones += step in (0, 4, 7, 10); clash |= step in (5, 11)
                if tones and not clash:
                    after = chords[i + 1]; put('between', begin_, 4, tick, ends[i], to, to, min(ends[i + 1], after[0] + whole, (begin_ + 4) * whole) - begin_ * whole, [[*at(own), kind(own[2]), name], [*at((after[1][0] + 4, five)), '7', 'V7/' + to if to not in ('I', 'i') else 'V7'], [*at(after[1]), kind(after[1][2]), names[i + 1]]])
            goal, stop = chords[i + 1], chords[i + 1][0]; is_home = (goal[1][1] - own[1]) % 12 == 5 and kind(goal[1][2]) in ('', 'maj7', 'm', 'm7'); place = stop // whole
            if kind(own[2]) == '7' and is_home and '/' in name or name in ('V', 'V7') and is_home:
                start = max(0, min(passage(place) if (place - first) % 4 else place - 2, n - 4)); type_ = {'': '', 'maj7': 'maj7', 'm': 'm', 'm7': 'm7'}[kind(goal[1][2])]
                if tick >= start * whole: put('lead', start, 4, tick, stop, name, *at(goal[1]), type_, name, 0, min(ends[i + 1], stop + whole, (start + 4) * whole) - start * whole, *home, minor)
                # ii before it: where do both lead?
                before = chords[i - 1] if i else None; to = GOALS[bool(minor)].get(goal[1][1])
                if before and to and reaches(to, goal[1][2]) and (own[1] - before[1][1]) % 12 == 5 and kind(before[1][2]) in ('m', 'm7', 'm7♭5') and before[0] >= start * whole:
                    put('aims', start, 4, before[0], stop, to, *at(goal[1]), type_, to, 0, min(ends[i + 1], stop + whole, (start + 4) * whole) - start * whole, *home, minor)
        # Rows of chords that all move in one way.
        for a, b, name in chains([c[1][1] for c in chords]):
            tick, end = chords[a][0], ends[b - 1]; start = max(0, min(tick // whole, n - 8)); count = 4 if end <= (start + 4) * whole else 8
            if any(c[2] or kind(c[1][2]) is None for c in chords[a:b]) or end > (start + count) * whole or any(ends[j] - chords[j][0] < 480 for j in range(a, b)): continue
            put('chain', start, count, tick, end, name, name, [[*at(c[1]), kind(c[1][2]), c[0] - start * whole] for c in chords[a:b]])
        # Bars that come again right away, higher or lower.
        lines = []
        for i in song['order']:
            own, on = [], 0
            for x in song['bars'][i]['n']:
                length = whole if x[2] == 0 else 1920 / x[2] * (2 - 0.5 ** x[3]) * x[5] / x[4]
                if x[0] >= 0: own.append((round(on), round(length), x[0]))
                on += length
            lines.append(own)
        for bar in range(n - 1):
            for size in (4, 2, 1):
                off = repeated_pattern(lines, bar, size) if bar + 2 * size <= n else None
                if off and abs(off) <= 3:
                    count = 8 if size == 4 else 4; start = max(0, min(first + (bar - first) // 4 * 4, n - count)); start = min(start, bar) if bar + 2 * size <= start + count else min(bar, n - count)
                    put('pattern', start, count, bar * whole, (bar + size) * whole, *[('down' if off < 0 else 'up') + str(abs(off))] * 2, [(k - start) * whole + on for k in range(bar + size, bar + 2 * size) for on, _, _ in lines[k]][:4]); break
        # Chords that stand for others.
        for i in range(1, len(chords) - 1):
            (_, b, _), (tick, own, other), (after, c, _) = chords[i - 1:i + 2]; k = kind(own[2]); up = (c[1] - own[1]) % 12
            name = ('tritone' if k == '7' and up == 11 else 'backdoor' if k == '7' and not minor and own[1] == 10 and c[1] == 0 and kind(c[2]) in ('', 'maj7') else 'joins' if k in ('dim', 'dim7') and ((own[1] - b[1]) % 12, up) in ((1, 1), (11, 11))
                    else 'borrowed' if not minor and (own[1], k) in ((5, 'm'), (5, 'm7'), (8, 'maj7'), (8, '')) else 'dominant' if k == '7' and up == 5 and names[i] and '/' in names[i] and kind(c[2]) else None)
            start = passage(tick // whole)
            if name and not other and kind(c[2]) is not None and 480 <= ends[i] - tick and after < (start + 4) * whole: put('swap', start, 4, tick, ends[i], name, name, [*at(own), k], [*at(c), kind(c[2])])
        # The form of the whole tune.
        first, size, shape = form(song, bars, whole); forms[w['id']] = shape
        # Where iRb has another form for it, two people would not agree either.
        if known.get(plain(w['title']), shape) != shape: shape = None
        whole_id = f"{w['id']}@0-{n}"
        if shape and n <= 40:
            lines = [first + g * size for g in range(4 if shape != 'blues' else 3)]; ticks = lambda g: (lines[g] * whole, (lines[g] + size) * whole)
            if shape in ('AABA', 'ABAC', 'ABAB', 'AABC', 'AABB', 'ABCA', 'ABCD', 'blues'): out['built'].append([whole_id, level, minor, *ticks(0), shape, first, size])
            # Among fewer than eight lines there are not enough others to choose from.
            if 'A' in shape[1:] and size > 4: out['returns'].append([whole_id, level, minor, *ticks(0), 'first', first, size, lines[shape.index('A', 1)], shape])
            if shape == 'AABA' and size > 4: out['returns'].append([whole_id, level, minor, *ticks(0), 'bridge', first, size, lines[2], shape])
            if shape == 'AABA':
                for g, name in ((1, 'again'), (2, 'bridge'), (3, 'last')): out['part'].append([whole_id, level, minor, *ticks(g), name, first, size])
        if w['id'] in sources:
            try: out['repeats'] += [[whole_id, level, minor, *r] for r in turns_of(w, sources[w['id']], songs, bars, whole)]
            except Exception as e: why['repeats ' + type(e).__name__] += 1
            try: own = sung(w, sources[w['id']], songs)
            except Exception as e: why[type(e).__name__] += 1; own = None
            start = own and chorus(bars, *own, first)
            if start and (start - first) % 4 == 0 and start - first <= 32: out['returns'].append([f"{w['id']}@0-{min(n, start + 8)}", level, minor, first * whole, (first + 4) * whole, 'chorus', first, 4, start, ''])
    # Of each kind and group at most so many, over all levels and from as many tunes as there are.
    random.seed(37); group = dict(chart=8, suits=8, lead=8, aims=8, returns=5, built=5, part=5, repeats=5, onward=5, between=5, chain=5, pattern=5, swap=5)
    if counts:
        tunes = collections.defaultdict(set)
        for name, rows in out.items():
            for r in rows: tunes[f"{name}:{'minor' if r[2] else 'major'}:{r[group[name]]}"].add(r[0].split('@')[0])
        json.dump({k: round(1000 * len(v) / len(works), 1) for k, v in tunes.items()}, open(counts, 'w'), ensure_ascii=False, indent=0)
    kept = {}
    for name, rows in out.items():
        by = collections.defaultdict(list)
        for r in rows: by[r[2], r[group[name]]].append(r)
        kept[name] = []
        for rows in by.values():
            turns = collections.defaultdict(list); random.shuffle(rows)
            for r in rows: turns[r[0].split('@')[0]].append(r)
            some = [r for turn in range(max(map(len, turns.values()))) for r in (own[turn] for own in turns.values() if turn < len(own))][:MOST]
            kept[name] += sorted(some, key=lambda r: (r[1], r[0]))
    open(out_path, 'wb').write(lzma.compress(json.dumps(kept, ensure_ascii=False, separators=(',', ':')).encode(), preset=9))
    print(len(works), 'tunes;', {k: len(v) for k, v in kept.items()}, os.path.getsize(out_path), 'bytes', dict(why))
    for name, rows in kept.items(): print(name, collections.Counter(('minor ' if r[2] else '') + r[group[name]] for r in rows).most_common(60))
    print('forms:', collections.Counter(forms.values()).most_common(20))
    if irb: check(works, forms, known)
def plain(t):
    t = re.sub(r'\(.*?\)', '', unicodedata.normalize('NFKD', t).encode('ascii', 'ignore').decode().lower()).strip(); m = re.match(r'(.*), (the|a|an)$', t)
    return re.sub(r'[^a-z0-9]', '', re.sub(r'^(the|a|an) ', '', m[2] + ' ' + m[1] if m else t))
def letters_of(folder):
    """The form of each tune of iRb by its section letters, in parts of eight bars."""
    known, counts = {}, collections.Counter()
    for f in sorted(glob.glob(folder + '/*.jazz')):
        text = open(f, encoding='utf-8', errors='replace').read(); title, order = re.search(r'!!!OTL: *(.*)', text), re.search(r'^\*>\[(.*?)\]', text, re.M)
        if not title or not order: continue
        parts, now = collections.Counter(), None
        for line in text.split('\n'):
            m = re.match(r'\*>([^\[]\S*)$', line)
            if m: now = m[1]
            elif now and line.startswith('='): parts[now] += 1
        # Letter by bar; an ending that is as long as a part is one of its own. Sixteen bars under one letter say nothing of their halves.
        bars, last, is_open = [], '', False
        for p in order[1].split(','):
            if p.startswith('N'): last = last if parts[p] < 6 else p
            else: last = p[0] if re.match('[A-Z]\\d?$', p) else p
            is_open |= parts[p] > 12; bars += [last] * parts[p]
        shape = None
        if len(bars) in range(32, 37) and not is_open: names = []; four = [bars[g * 8] for g in range(4)]; [names.append(x) for x in four if x not in names]; shape = ''.join('ABCD'[names.index(x)] for x in four)
        elif len(bars) in (12, 24) and len(set(bars)) == 1: shape = 'blues'
        counts[shape] += 1
        if shape: known.setdefault(plain(title[1]), shape)
    print('forms in iRb, of', sum(counts.values()), ':', counts.most_common(12)); return known
def check(works, forms, known):
    """The forms that were found against those of iRb."""
    both = [(w['title'], forms[w['id']], known[plain(w['title'])]) for w in works if forms[w['id']] and plain(w['title']) in known]
    print('the same form in iRb:', sum(a == b for _, a, b in both), 'another:', [x for x in both if x[1] != x[2]])
if __name__ == '__main__': main(*sys.argv[1:])
