"""Puts back the clefs that a score lost on its way to MusicXML, and tells music for two players from music for two hands.

clefs.py IN.musicxml|IN.mxl OUT.musicxml [ORIGINAL.mscz|ORIGINAL.mscx]

MuseScore's export leaves out a clef that is the first thing in a bar: all that follows then stands under the clef before it, a low left hand in
the treble clef. With the original beside it each of them is known. Without it the height of the notes on the page (`default-y`) tells it, which
the export writes for the clef that was there (`printed`). Where that cannot be read, and for a left hand that lies low in a treble clef of its
own, the ledger lines tell: whole bars that need several of them for each note, and hardly any under the other clef.
"""
import bisect, collections, re, statistics, sys, zipfile
import xml.etree.ElementTree as ET
from fractions import Fraction

STEPS = [0, 0, 1, 1, 2, 3, 3, 4, 4, 5, 5, 6]
SEMITONES = dict(C=0, D=2, E=4, F=5, G=7, A=9, B=11)
LOWEST = {'G': 30, 'F': 18, 'C': 28}        # step of the lowest line, counted from C0, with the clef on its usual line
USUAL = {'G': 2, 'F': 4, 'C': 1}
TREBLE, BASS = ('G', 2, 0), ('F', 4, 0)
# MuseScore's names of the clefs.
NAMES = {'G': TREBLE, 'G8vb': ('G', 2, -1), 'G8vbo': ('G', 2, -1), 'G15mb': ('G', 2, -2), 'G8va': ('G', 2, 1), 'G15ma': ('G', 2, 2), 'G8vbp': TREBLE, 'G1': ('G', 1, 0), 'F': BASS, 'F8vb': ('F', 4, -1), 'F15mb': ('F', 4, -2),
         'F8va': ('F', 4, 1), 'F15ma': ('F', 4, 2), 'F3': ('F', 3, 0), 'F5': ('F', 5, 0), 'C1': ('C', 1, 0), 'C2': ('C', 2, 0), 'C3': ('C', 3, 0), 'C4': ('C', 4, 0), 'C5': ('C', 5, 0)}
# The first MuseScore numbered them.
NAMES.update({str(number): NAMES[name] for number, name in {0: 'G', 1: 'G8va', 2: 'G15ma', 3: 'G8vb', 4: 'F', 5: 'F8vb', 6: 'F15mb', 7: 'F3', 8: 'F5', 9: 'C1', 10: 'C2', 11: 'C3', 12: 'C4', 15: 'C5', 16: 'G1', 17: 'F8va', 18: 'F15ma'}.items()})


def load(path):
    if path.endswith('.mxl'):
        z = zipfile.ZipFile(path)
        return ET.fromstring(z.read(next(n for n in z.namelist() if n.endswith(('.xml', '.musicxml')) and 'META' not in n)))
    return ET.parse(path).getroot()


def ledger(key, clef):
    """How many ledger lines a key needs under a clef."""
    step = 7 * (key // 12 - 1) + STEPS[key % 12] - LOWEST[clef[0]] - 2 * (USUAL[clef[0]] - clef[1]) - 7 * clef[2]
    return -step // 2 if step < -1 else (step - 8) // 2 if step > 9 else 0


def read(clef): return clef.findtext('sign'), int(clef.findtext('line') or USUAL.get(clef.findtext('sign'), 2)), int(clef.findtext('clef-octave-change') or 0)


def firsts(path):
    """Of a MuseScore file {staff: {bar: clef}}: the clefs that stand first in a bar, but the first bar; and how many bars it has."""
    if path.endswith('.mscz'):
        z = zipfile.ZipFile(path); names = [n for n in z.namelist() if n.endswith('.mscx')]
        root = ET.fromstring(z.read(min(names, key=lambda n: n.count('/'))))
    else: root = ET.parse(path).getroot()
    score, out, count = root.find('Score'), {}, 0
    if score is None: score = root
    for number, staff in enumerate(score.findall('Staff')):
        own = out[number + 1] = {}; bars = staff.findall('Measure'); count = max(count, len(bars))
        for index, bar in enumerate(bars):
            for voice in bar.findall('voice') or [bar]:
                for e in voice:
                    if e.tag in ('Chord', 'Rest', 'location', 'Tuplet', 'tick', 'move'): break
                    if e.tag == 'Clef' and index: own[index] = NAMES.get((e.findtext('concertClefType') or e.findtext('subtype') or 'G').split('_')[0])     # F_19C: how it was drawn then
    return out, count


class Staff:
    """One staff of a part: its notes and clefs by bar."""
    def __init__(self, part, number):
        self.notes, self.clefs = collections.defaultdict(list), collections.defaultdict(list)     # bar: [(time in the bar, key)], [(time in the bar, clef)]
        self.bars = part.findall('measure'); division = 1
        for index, bar in enumerate(self.bars):
            now = last = Fraction(0)
            for e in bar:
                if e.tag == 'attributes':
                    division = int(e.findtext('divisions') or division)
                    for clef in e.findall('clef'):
                        if int(clef.get('number') or 1) == number and clef.findtext('sign') in LOWEST: self.clefs[index].append((now, read(clef)))
                elif e.tag == 'note':
                    length = Fraction(int(e.findtext('duration') or 0), division); at = last if e.find('chord') is not None else now
                    if e.find('chord') is None: last, now = now, now + length
                    p = e.find('pitch')
                    if p is not None and int(e.findtext('staff') or 1) == number:
                        self.notes[index].append((at, 12 * (int(p.findtext('octave')) + 1) + SEMITONES[p.findtext('step')] + round(float(p.findtext('alter') or 0))))
                elif e.tag in ('backup', 'forward'): now += Fraction(int(e.findtext('duration')) * (-1 if e.tag == 'backup' else 1), division)
            self.clefs[index].sort(key=lambda c: c[0])

    def worse(self, bar, clef, now, wanted):
        """Whether a clef of the original costs its notes a ledger line each, as in some free arrangements; the clef before it is the better one to read."""
        notes = []
        for index in range(bar, len(self.bars)):
            until = next((t for t, _ in self.clefs[index]), None) if index > bar or self.clefs[index] else None
            if index > bar and wanted.get(index): break
            notes += [k for t, k in self.notes[index] if until is None or t < until]
            if until is not None: break
        n = len(notes)
        return n >= 4 and sum(ledger(k, clef) - ledger(k, now) for k in notes) >= n

    def lost(self, whole=False):
        """{bar: clef} by the ledger lines (`whole`: all that got lost are back already; only what lies low in a treble clef of its own): where bars from one on stand many lines off their staff and the other clef holds them, up to the next clef that is there."""
        out, now = {}, TREBLE; runs = []       # (the sign that begins it, clef that holds, [(bar, its lines, the other's, notes)])
        for index in range(len(self.bars)):
            written = self.clefs[index]
            if written and written[0][0] == 0: now = [c for t, c in written if t == 0][-1]; runs.append((written[0][1], now, []))      # of two at one place the later one counts
            elif not runs: runs.append((None, now, []))
            until = next((t for t, _ in written if t > 0), None)
            here = [k for t, k in self.notes[index] if until is None or t < until]
            other = BASS if now[0] == 'G' else TREBLE
            runs[-1][2].append((index, sum(ledger(k, now) for k in here), sum(ledger(k, other) for k in here), len(here)))
            if until is not None: now = written[-1][1]; runs.append((next(c for t, c in written if t > 0), now, []))
        for (_, clef, bars), after in zip(runs, runs[1:] + [(None,)]):
            if whole and clef[0] != 'G': continue
            other = BASS if clef[0] == 'G' else TREBLE
            # The same clef written once more: another one stood between and was lost.
            price, many, few = PROVED if after[0] == clef and not whole else (PRICE, MANY, FEW)
            # The cheapest way through the bars, each change at a price.
            cost = {0: (0, []), 1: (price, [bars[0][0]] if bars else [])}
            for index, mine, others, _ in bars:
                step = {}
                for side, here in ((0, mine), (1, others)):
                    stay, turn = cost[side], cost[1 - side]
                    best = stay if stay[0] <= turn[0] + price else (turn[0] + price, turn[1] + [index])
                    step[side] = (best[0] + here, best[1])
                cost = step
            changes = min(cost.values(), key=lambda c: c[0])[1]; side = clef
            for k, bar in enumerate(changes):
                side = other if side == clef else clef; stretch = [b for b in bars if bar <= b[0] < (changes[k + 1] if k + 1 < len(changes) else 1 << 30)]; n = max(1, sum(b[3] for b in stretch))
                if side == other and (sum(b[1] for b in stretch) < many * n or sum(b[2] for b in stretch) > few * n or n < 4): continue
                if side == other or out: out[bar] = side
        return out


def printed(root):
    """{(part, staff): {bar: clef}} for the staves of a piano, or of two parts, whose notes have their height on the page: the clefs that are missing at the beginning of a bar.
    A height is in tenths below the first staff of its system; how far the staves are apart stands in `staff-layout`, where a system begins."""
    parts = root.findall('part'); counts = [max([int(e.text) for e in p.iter('staves')] or [1]) for p in parts]; order = [(p, s) for p, n in enumerate(counts) for s in range(1, n + 1)]
    begins, apart, sizes, out = {0}, collections.defaultdict(dict), [], {}; end = max([len(p.findall('measure')) for p in parts] or [0])
    for p, part in enumerate(parts):
        seen = collections.Counter()        # how far one step is: 5 tenths, less on a small staff
        for index, bar in enumerate(part.findall('measure')):
            last = None
            for e in bar:
                if e.tag == 'print':
                    if 'yes' in (e.get('new-system'), e.get('new-page')): begins.add(index)
                    for l in e.findall('staff-layout'):
                        if l.findtext('staff-distance'): apart[p, int(l.get('number') or 1)][index] = float(l.findtext('staff-distance'))
                elif e.tag == 'note' and e.find('pitch') is not None and e.get('default-y') is not None:
                    here = 7 * int(e.findtext('pitch/octave')) + 'CDEFGAB'.index(e.findtext('pitch/step')), float(e.get('default-y')), e.findtext('staff')
                    if last and e.find('chord') is not None and last[2] == here[2] and last[0] != here[0] and last[1] != here[1]: seen[round((here[1] - last[1]) / (here[0] - last[0]), 2)] += 1
                    last = here
        sizes.append(seen.most_common(1)[0][0] if seen and seen.most_common(1)[0][1] > .5 * seen.total() else 5.0)

    def tops(part, staff):
        """(bar, time, step of the note less its height in steps, octave lines taken off)"""
        notes, lines, open_, division = [], [], {}, 1
        for index, bar in enumerate(parts[part].findall('measure')):
            now = last = Fraction(0)
            for e in bar:
                if e.tag == 'attributes': division = int(e.findtext('divisions') or division)
                elif e.tag == 'note':
                    length = Fraction(int(e.findtext('duration') or 0), division); at = last if e.find('chord') is not None else now
                    if e.find('chord') is None: last, now = now, now + length
                    if e.find('pitch') is not None and int(e.findtext('staff') or 1) == staff:
                        notes.append([index, at, None if e.get('default-y') is None else 7 * int(e.findtext('pitch/octave')) + 'CDEFGAB'.index(e.findtext('pitch/step')) - float(e.get('default-y')) / sizes[part]])
                elif e.tag in ('backup', 'forward'): now += Fraction(int(e.findtext('duration')) * (-1 if e.tag == 'backup' else 1), division)
                elif e.tag == 'direction' and int(e.findtext('staff') or 1) == staff:
                    for o in e.findall('direction-type/octave-shift'):
                        at = index, now + Fraction(int(e.findtext('offset') or 0), division); number = o.get('number', '1')
                        if o.get('type') in ('up', 'down'): open_[number] = at, {'8': 1, '15': 2}.get(o.get('size', '8'), 3) * (1 if o.get('type') == 'down' else -1)
                        elif number in open_: a, octaves = open_.pop(number); lines.append((a, at, octaves))
        for n in notes:
            if n[2] is not None: n[2] -= 7 * sum(octaves for a, b, octaves in lines if a <= (n[0], n[1]) < b)
        return notes

    for hands in [((p, 1), (p, 2)) for p, n in enumerate(counts) if n == 2] or ([tuple(order)] if len(order) == 2 else []):
        step = sizes[hands[0][0]]; notes = [tops(*h) for h in hands]; signs = [{}, {}]; read_ = [0, 0]
        # The top line of a clef, counted from C0: 38 in the treble, 26 in the bass; with what stands in the score.
        used = {LOWEST[c[0]] + 8 + 2 * (USUAL[c[0]] - c[1]) + 7 * c[2]: c[0] for p, s in hands for e in parts[p].iter('clef') if int(e.get('number') or 1) == s and e.findtext('sign') in LOWEST for c in [read(e)]} | {38: 'G', 26: 'F'}
        for a, b in zip(sorted(begins), sorted(begins)[1:] + [end]):
            here = [[n for n in notes[h] if a <= n[0] < b and n[2] is not None] for h in (0, 1)]; between = apart[hands[1]].get(a)
            if between is None or not here[0] + here[1]: continue
            y = 0        # where the staff of the right hand begins
            for k in order[1:order.index(hands[0]) + 1]: y = None if y is None or a not in apart[k] else y + apart[k][a] + 8 * sizes[k[0]]
            best = 0, 0, 0
            # Of two staves that are not shown both lie in one place; each hidden one above is a staff height more or less.
            for wide in ((8 * step + between) / step, between / step):
                rel = [n[2] - h * wide for h in (0, 1) for n in here[h]]; fit = lambda top: sum(min(abs(r - top - t) for t in used) < .07 for r in rel)
                tries = [] if y is None else [(fit((y + 8 * z * k) / step), -abs(k), (y + 8 * z * k) / step) for z in set(sizes) for k in range(-len(order), len(order) + 1)]
                if not tries or max(tries)[0] < .8 * len(rel):
                    # By the notes alone, where there is one way only.
                    tries = sorted(((fit(top), 0, top) for top in {round(r - t, 2) for r in rel for t in used}), reverse=True); tries = [] if any(abs(t[2] - tries[0][2]) > .1 for t in tries if t[0] == tries[0][0]) else tries[:1]
                if tries and max(tries)[0] >= .8 * len(rel) and max(tries)[0] > best[0]: best = max(tries)[0], max(tries)[2], wide
            if not best[0]: continue
            for h in (0, 1):
                for index, at, top in here[h]:
                    sign = next((c for t, c in used.items() if abs(top - h * best[2] - best[1] - t) < .07), None)
                    if sign: signs[h].setdefault(index, {}).setdefault(at, set()).add(sign); read_[h] += 1
        for h, (p, staff) in enumerate(hands):
            if not notes[h] or read_[h] < .9 * len(notes[h]): continue
            own, now, missing = Staff(parts[p], staff), 'G', {}
            for index in range(len(own.bars)):
                begin = [c[0] for t, c in own.clefs[index] if t == 0]; now = begin[-1] if begin else now; until = next((t for t, _ in own.clefs[index] if t > 0), None)
                here = [s for at, s in sorted(signs[h].get(index, {}).items()) if until is None or at < until]
                if here and len(here[0]) == 1 and here[0] != {now} and here[0] <= {'G', 'F'}: now = min(here[0]); missing[index] = TREBLE if now == 'G' else BASS
                if own.clefs[index]: now = now if not until else own.clefs[index][-1][1][0]
            out[p, staff] = missing
    return out


PROVED = 8, 1.5, 1               # price of a change, lines a note at least, under the other clef at most; where a clef that already holds is written again
PRICE, MANY, FEW = 20, 2, 1      # measured against 1,750 originals: finds 8 of 10 lost clefs, and changes 2 of 1,000 notes whose clef was the writer's own


def fill(element, clef):
    for e in list(element): element.remove(e)
    ET.SubElement(element, 'sign').text = clef[0]; ET.SubElement(element, 'line').text = str(clef[1])
    if clef[2]: ET.SubElement(element, 'clef-octave-change').text = str(clef[2])


def undone(part):
    """Takes out a clef at the end of a bar where the next bar begins with another: they would be drawn on top of each other. How many there were."""
    late, count = [], 0       # (clef, its attributes) at the end of the bar before
    for bar in part.findall('measure'):
        now, longest, clefs = 0, 0, []
        for e in bar:
            if e.tag == 'attributes': clefs += [(now, c, e) for c in e.findall('clef')]
            elif e.tag in ('note', 'backup', 'forward') and e.find('chord') is None: now += int(e.findtext('duration') or 0) * (-1 if e.tag == 'backup' else 1); longest = max(longest, now)
        begin = {c.get('number') for t, c, _ in clefs if t == 0}
        for c, attributes in late:
            if c.get('number') in begin: attributes.remove(c); count += 1
        late = [(c, e) for t, c, e in clefs if t == longest > 0]
    return count


def put(bar, staff, clef):
    """A clef at the beginning of a bar."""
    head = next((e for e in bar if e.tag in ('attributes', 'note', 'backup', 'forward')), None)
    if head is None or head.tag != 'attributes':
        head = ET.Element('attributes'); bar.insert(next((i for i, e in enumerate(bar) if e.tag not in ('print', 'barline', 'sound')), len(bar)), head)
    order = ('footnote', 'level', 'divisions', 'key', 'time', 'staves', 'part-symbol', 'instruments', 'clef')
    new = ET.Element('clef', number=str(staff)); fill(new, clef); head.insert(sum(e.tag in order for e in head), new)


def tidy(part, staff):
    """Clefs as a page for the piano has them: treble and bass alone, one at a time, each at its note and to be seen, none that holds already. A file with voices of its own for each
    clef names it twice, the second time where that voice goes on. How many were wrong."""
    def all_():
        out = []        # (bar, time, clef, the attributes it stands in)
        for index, bar in enumerate(part.findall('measure')):
            now = 0
            for e in bar:
                if e.tag == 'attributes': out += [(index, now, c, e) for c in e.findall('clef') if int(c.get('number') or 1) == staff]
                elif e.tag in ('note', 'backup', 'forward') and e.find('chord') is None and e.find('grace') is None: now += int(e.findtext('duration') or 0) * (-1 if e.tag == 'backup' else 1)
        return sorted(out, key=lambda c: c[:2])
    count = division = 0
    for bar in part.findall('measure'):
        now, first, beside = 0, {}, []
        for e in list(bar):
            if e.tag == 'attributes': division = int(e.findtext('divisions') or division); beside += [(now, e, c) for c in e.findall('clef') if int(c.get('number') or 1) == staff]
            elif e.tag == 'note' and e.find('chord') is None and int(e.findtext('staff') or 1) == staff: first.setdefault(now, e)
            if e.tag in ('note', 'backup', 'forward') and e.find('chord') is None and e.find('grace') is None: now += int(e.findtext('duration') or 0) * (-1 if e.tag == 'backup' else 1)
        # The lengths of a cadenza are rounded in each voice by itself: a clef a hair beside its note belongs to the note.
        for now, e, c in beside:
            near = min(first, key=lambda t: abs(t - now), default=now)
            if near >= 0 and 0 < abs(near - now) * 64 < division: e.remove(c); new = ET.Element('attributes'); new.append(c); bar.insert(list(bar).index(first[near]), new); count += 1
    own = all_()
    for this, after in zip(own, own[1:]):
        if this[:2] != after[:2]: continue
        # The first one stands where it has to, the last one holds.
        after[3].remove(after[2]); count += 1; fill(this[2], read(after[2])); own[own.index(after)] = (*after[:2], this[2], this[3])
    old = [c for c in all_() if read(c[2]) not in (TREBLE, BASS)]
    if old:
        notes, division, units = Staff(part, staff).notes, 1, []
        for bar in part.findall('measure'): division = next((int(d.text) for d in bar.iter('divisions')), division); units.append(division)
        places = [(index, Fraction(time, units[index]), c) for index, time, c, _ in all_()]
        for (index, time, c), end in zip(places, places[1:] + [(1 << 30, 0, None)]):
            if read(c) in (TREBLE, BASS): continue
            here = [k for bar in range(index, min(end[0] + 1, len(units))) for t, k in notes[bar] if (index, time) <= (bar, t) < end[:2]]
            fill(c, min((TREBLE, BASS) if staff == 1 else (BASS, TREBLE), key=lambda clef: sum(ledger(k, clef) for k in here))); count += 1
        for index, clef in Staff(part, staff).lost().items():
            bar = part.findall('measure')[index]; there = [c for i, t, c, _ in all_() if (i, t) == (index, 0)]
            if there: fill(there[-1], clef)
            else: put(bar, staff, clef)
    now = None
    for _, _, c, attributes in all_():
        if read(c) == now: attributes.remove(c); count += 1
        elif c.get('print-object') == 'no': del c.attrib['print-object']; count += 1
        now = read(c)
    return count


def mend(root, original=None, free=False):
    """Writes the lost clefs into the score; how many they were. `free`: an arrangement, no edition, whose clefs count only where they can be read."""
    parts, known, count, number = root.findall('part'), None, 0, 0
    staves = [max([int(e.text) for e in p.iter('staves')] or [1]) for p in parts]
    if original:
        known, bars = firsts(original)
        if len(known) != sum(staves) or any(len(p.findall('measure')) != bars for p in parts): known = None
    heights = printed(root) if known is None else {}
    for place, (part, own) in enumerate(zip(parts, staves)):
        for staff in range(1, own + 1):
            number += 1; high = heights.get((place, staff))
            # By the heights first; then by the ledger lines what lies low in a treble clef of its own.
            for sure in [True, False] if high is not None else [known is not None]:
                here = Staff(part, staff); now = TREBLE; wanted = (high if known is None else known[number]) if sure else here.lost(high is not None)
                for index, bar in enumerate(here.bars):
                    clef, written = wanted.get(index), here.clefs[index]; there = [c for t, c in written if t == 0]
                    if clef and there:
                        # Another one stands in its place: that of the end of the bar before, or without an original one that nobody can read there.
                        if clef != there[-1] and (index > 0 or not sure and clef == BASS):
                            fill([c for c in bar.iter('clef') if int(c.get('number') or 1) == staff][len(there) - 1], clef); count += 1; written = [w for w in written if w[0] > 0]; now = clef
                    elif clef and clef != now and not (free and sure and here.worse(index, clef, now, wanted)):
                        put(bar, staff, clef); count += 1; now = clef
                    if written: now = written[-1][1]
    return count + sum(undone(p) for p in parts) + sum(tidy(part, staff + 1) for part, own in zip(parts, staves) for staff in range(own))


PLAYERS = re.compile(r"\b(?:violin\w*|fiddles?|flute|flauto|piccolo|recorder|oboe|clarinet|trumpet|horn|sax\w*|trombone|bassoon|(?:violon)?cello|viola|viol|bass guitar|guitar|banjo|mandolin|continuo|ground bass)\b", re.I)
VOICES = re.compile(r"\b(?:descant|harmony|soprano|alto|tenor|segundo|secund[ao]|second[ao]|primo)\b", re.I)
DUET = re.compile(r"\bdu(?:o|os|et|ets|ett|etto|etts|ette)\b|\b(?:for|para|für|pour) (?:two|2|zwei|deux|dos) (?!hands)", re.I)
TWO_VOICES = re.compile(r"\b(?:2|two) voices\b", re.I)
# They wrote for beginners at the keyboard, with both hands in the treble clef.
KEYBOARD = re.compile(r"\b(?:Berens|Beyer|Czerny|K(?:ö|oe?)hler|Burgm(?:ü|ue?)ller|Gurlitt|Diabelli|T(?:ü|ue?)rk|Duvernoy|Lemoine|Hanon|Streabbog|Bart[óo]k|Gretchaninov|Kabalevsky|Schumann)\b", re.I)
HANDS = re.compile(r"\b(?:right|left) ?hand\b|\b[rl]\.?h\b|\bhand\b", re.I)


class TwoPlayers(Exception): pass


def hands(parts, names=('', ''), about=''):
    """Of two parts with one staff each those of the right and of the left hand, in this order; raises TwoPlayers where no one keyboard player has both.
    `names`: of the parts; `about`: title and composer. The clefs are mended before. A bass that was typed octaves too high comes down."""
    staves = [Staff(p, 1) for p in parts]; notes = [[k for bar in s.notes.values() for _, k in bar] for s in staves]
    def main(staff):
        now, seen = TREBLE, collections.Counter()
        for index in range(len(staff.bars)):
            if staff.clefs[index]: now = staff.clefs[index][-1][1]
            seen[now[0]] += len(staff.notes[index])
        return seen.most_common(1)[0][0] if seen else 'G'
    signs = [main(s) for s in staves]; middle = [statistics.median(n) for n in notes]
    # The bass stands above the tune: the parts in the wrong order, or octaves off.
    if signs == ['F', 'G'] and middle[0] < middle[1]: return hands(parts[::-1], names[::-1], about)
    if signs[1] == 'F' and middle[1] > 64:
        for octaves in (1, 2):
            if middle[1] - 12 * octaves <= 60 or octaves == 2:
                if min(notes[1]) - 12 * octaves < 28: raise TwoPlayers('a bass in more than one octave')
                for p in parts[1].iter('pitch'): p.find('octave').text = str(int(p.findtext('octave')) - octaves)
                return hands(parts, names, about)
    said = ' '.join(names)
    if HANDS.search(said): return parts
    if DUET.search(about + ' ' + said) or PLAYERS.search(said) or signs == ['G', 'G'] and VOICES.search(said): raise TwoPlayers('two instruments by name')
    struck = [{(index, t): {k for u, k in bar if u == t} for index, bar in s.notes.items() for t, _ in bar} for s in staves]
    both = set(struck[0]) & set(struck[1]); same = sum(bool(struck[0][t] & struck[1][t]) for t in both); crossed = sum(max(struck[1][t]) > min(struck[0][t]) for t in both)
    chords = sum(len(k) > 1 for k in struck[1].values()) / max(1, len(struck[1]))
    # Two high voices; but a tune over chords that keep out of its way is one player's.
    if signs == ['G', 'G'] and not KEYBOARD.search(about) and not (chords >= .3 and same + crossed <= .05 * len(both)): raise TwoPlayers('two high parts')
    if sum(min(struck[1][t]) > max(struck[0][t]) for t in both) >= .5 * max(4, len(both)): raise TwoPlayers('two parts in one place')
    return parts


if __name__ == '__main__':
    root = load(sys.argv[1]); print(mend(root, *sys.argv[3:4]), 'clefs put back'); ET.ElementTree(root).write(sys.argv[2], encoding='utf-8', xml_declaration=True)
