"""Puts back the clefs that a score lost on its way to MusicXML, and tells music for two players from music for two hands.

clefs.py IN.musicxml|IN.mxl OUT.musicxml [ORIGINAL.mscz|ORIGINAL.mscx]

MuseScore's export leaves out a clef that is the first thing in a bar: all that follows then stands under the clef before it, a low left hand in
the treble clef. With the original beside it each of them is known. Without it the ledger lines tell: whole bars that need several of them for
each note, and hardly any under the other clef.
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

    def lost(self):
        """{bar: clef} by the ledger lines: where bars from one on stand many lines off their staff and the other clef holds them, up to the next clef that is there."""
        out, now, begun = {}, TREBLE, 0; runs = []       # (first bar, clef that holds, [(bar, its lines, the other's, notes)])
        for index in range(len(self.bars)):
            written = self.clefs[index]
            if written and written[0][0] == 0: now = [c for t, c in written if t == 0][-1]; runs.append((index, now, []))      # of two at one place the later one counts
            elif not runs: runs.append((index, now, []))
            until = next((t for t, _ in written if t > 0), None)
            here = [k for t, k in self.notes[index] if until is None or t < until]
            other = BASS if now[0] == 'G' else TREBLE
            runs[-1][2].append((index, sum(ledger(k, now) for k in here), sum(ledger(k, other) for k in here), len(here)))
            if until is not None: now = written[-1][1]; runs.append((index + 1, now, []))
        for _, clef, bars in runs:
            other = BASS if clef[0] == 'G' else TREBLE
            # The cheapest way through the bars, each change at a price.
            cost, way = {0: (0, []), 1: (PRICE, [bars[0][0]] if bars else [])}, None
            for index, mine, others, _ in bars:
                step = {}
                for side, here in ((0, mine), (1, others)):
                    stay, turn = cost[side], cost[1 - side]
                    best = stay if stay[0] <= turn[0] + PRICE else (turn[0] + PRICE, turn[1] + [index])
                    step[side] = (best[0] + here, best[1])
                cost = step
            changes = min(cost.values(), key=lambda c: c[0])[1]; side = clef
            for k, bar in enumerate(changes):
                side = other if side == clef else clef; stretch = [b for b in bars if bar <= b[0] < (changes[k + 1] if k + 1 < len(changes) else 1 << 30)]; n = max(1, sum(b[3] for b in stretch))
                if side == other and (sum(b[1] for b in stretch) < MANY * n or sum(b[2] for b in stretch) > FEW * n or n < 4): continue
                if side == other or out: out[bar] = side
        return out


PRICE, MANY, FEW = 20, 2, 1      # measured against 1,750 originals: finds 8 of 10 lost clefs, and changes 2 of 1,000 notes whose clef was the writer's own


def fill(element, clef):
    for e in list(element): element.remove(e)
    ET.SubElement(element, 'sign').text = clef[0]; ET.SubElement(element, 'line').text = str(clef[1])
    if clef[2]: ET.SubElement(element, 'clef-octave-change').text = str(clef[2])


def mend(root, original=None, free=False):
    """Writes the lost clefs into the score; how many they were. `free`: an arrangement, no edition, whose clefs count only where they can be read."""
    parts, known, count, number = root.findall('part'), None, 0, 0
    staves = [max([int(e.text) for e in p.iter('staves')] or [1]) for p in parts]
    if original:
        known, bars = firsts(original)
        if len(known) != sum(staves) or any(len(p.findall('measure')) != bars for p in parts): known = None
    for part, own in zip(parts, staves):
        for staff in range(1, own + 1):
            number += 1; here = Staff(part, staff); now = TREBLE
            wanted = known[number] if known is not None else here.lost()
            for index, bar in enumerate(here.bars):
                clef, written = wanted.get(index), here.clefs[index]; there = [c for t, c in written if t == 0]
                if clef and there:
                    # Another one stands in its place: that of the end of the bar before, or a first clef that was never typed.
                    if clef != there[-1] and (index > 0 if known is not None else index == 0 and clef == BASS):
                        fill([c for c in bar.iter('clef') if int(c.get('number') or 1) == staff][len(there) - 1], clef); count += 1; written = [w for w in written if w[0] > 0]; now = clef
                elif clef and clef != now and not (free and known is not None and here.worse(index, clef, now, wanted)):
                    head = next((e for e in bar if e.tag in ('attributes', 'note', 'backup', 'forward')), None)
                    if head is None or head.tag != 'attributes':
                        head = ET.Element('attributes'); bar.insert(next((i for i, e in enumerate(bar) if e.tag not in ('print', 'barline', 'sound')), len(bar)), head)
                    order = ('footnote', 'level', 'divisions', 'key', 'time', 'staves', 'part-symbol', 'instruments', 'clef')
                    new = ET.Element('clef', number=str(staff)); fill(new, clef); head.insert(sum(e.tag in order for e in head), new); count += 1; now = clef
                if written: now = written[-1][1]
    return count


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
