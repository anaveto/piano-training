"""Cuts piano pieces (MusicXML) into extracts of four bars at their phrases, as MusicXML of their own.

A phrase ends at a double bar, at the end of a slur, before a rest of both hands, after a long note of the melody. Where a
piece begins with an upbeat, extracts may begin with one too. No extract goes over a repeat sign or into a second ending. A bar that
is longer than its metre is divided where it can be, else it gets the metre that it has. Out go fingerings, words and harmony; slurs,
articulation, dynamics and pedal stay.
"""
import bisect, copy, re, sys, zipfile
import xml.etree.ElementTree as ET
from fractions import Fraction
import clefs, hands

QUARTER = 480
SEMITONES = dict(C=0, D=2, E=4, F=5, G=7, A=9, B=11)
FIFTHS = 'FCGDAEB'
SIGNS = {0: 'natural', 1: 'sharp', -1: 'flat', 2: 'double-sharp', -2: 'flat-flat'}
KEPT_NOTATIONS = {'tuplet', 'articulations', 'ornaments', 'arpeggiate', 'fermata'}


class Unfit(Exception): pass


def pitch(note):
    p = note.find('pitch')
    return p.findtext('step'), round(float(p.findtext('alter') or 0)), int(p.findtext('octave'))


def midi(note):
    step, alter, octave = pitch(note)
    return SEMITONES[step] + alter + 12 * (octave + 1)


class Item:
    """The notes of a chord, one note or a rest: where it begins and ends, in ticks of the piece."""
    def __init__(self, start, end, voice, notes, grace): self.start, self.end, self.voice, self.notes, self.grace = start, end, voice, notes, grace
    staff = property(lambda self: int(self.notes[0].findtext('staff') or 1))
    sounds = property(lambda self: self.notes[0].find('pitch') is not None)


class Clock:
    """The time in a bar, in quarters. A file with 480 parts of a quarter writes seven notes to a beat as 7 x 69 = 483 of them: there the kind of note says how long it is."""
    kinds = {k: Fraction(4, 2 ** i) for i, k in enumerate(('whole', 'half', 'quarter', 'eighth', '16th', '32nd', '64th', '128th'))}

    def __init__(self, division): self.division, self.now, self.wrong, self.known = division, Fraction(0), 0, {Fraction(0)}

    def length(self, note):
        said = Fraction(int(note.findtext('duration') or 0), self.division); kind = self.kinds.get(note.findtext('type'))
        if not kind or note.find('time-modification') is None: return said
        length = kind * (2 - Fraction(1, 2 ** len(note.findall('dot')))) * Fraction(int(note.findtext('time-modification/normal-notes')), int(note.findtext('time-modification/actual-notes')))
        return length if abs(length - said) * self.division < 1 else said

    def on(self, note, length):
        self.now += length; self.known.add(self.now); self.wrong += abs(length - Fraction(int(note.findtext('duration') or 0), self.division))

    def move(self, by):
        """`backup` and `forward`: after rounded notes to the place next to it where a note began or ended."""
        self.now += Fraction(by, self.division); near = min(self.known, key=lambda k: abs(k - self.now))
        if abs(near - self.now) <= min(self.wrong, Fraction(1, 16)): self.now = near


class Slurs:
    """Finds the two ends of each slur by their numbers, in the order of the document (as SlurReader in SheetSigns.swift). The same number
    may be open in both hands, and inside a bar an end may stand before its beginning."""
    def __init__(self): self.open, self.early, self.found = [], [], []

    def read(self, note, voice, staff, time, item):
        """`item`: what is written of the note, or nothing where it is hidden: its slur is none, but its number is taken."""
        for slur in sorted(note.findall('notations/slur'), key=lambda s: s.get('type') != 'stop'):
            number, own = slur.get('number', '1'), (slur.get('number', '1'), voice, staff, time, item)
            if slur.get('type') == 'start':
                end = next((x for x in reversed(self.early) if x[0] == number and (x[3] > time or x[3] == time and x[1] != voice)), None)
                if end: self.early.remove(end); self.found.append((item, end[4])); continue
                # The one before it with this number never ended.
                self.open = [x for x in self.open if (x[0], x[1]) != (number, voice)] + [own]
            elif slur.get('type') == 'stop':
                mine = [x for x in reversed(self.open) if x[0] == number and x[3] <= time]
                begun = next((x for x in mine if x[1] == voice), None) or next((x for x in mine if x[2] == staff), None) or (mine[0] if mine else None)
                if begun: self.open.remove(begun); self.found.append((begun[4], item))
                else: self.early.append(own)


class Score:
    def __init__(self, path, sings=False, piano=None, original=None, about=None, shared=False, piece=None):
        """`sings`: a song; the parts above the piano are not printed, but their notes go along for the app to play.
        `piano`: of several pianos the number of the one that is taken, from 0. `original`: the MuseScore file it was made from, for the clefs that got lost.
        `about`: title and composer, where the score may be for two players; nothing for a collection of keyboard music. `shared`: four voices, which the hands share.
        `piece`: its `title` and `composer`, and `written` where it is known what it was written for (hands.py)."""
        self.shared = shared; root = clefs.load(path); self.mended = clefs.mend(root, original, about is not None)
        parts = [p for p in root.findall('part') if p.find('.//note/pitch') is not None]
        staves = [max([int(e.text) for e in p.iter('staves')] or [1]) for p in parts]
        self.sung = []; self.staves = 2
        if piano is not None:
            two = [i for i, n in enumerate(staves) if n == 2]
            if piano >= len(two): raise Unfit(f'staves {staves}')
            parts, staves = [parts[two[piano]]], [2]
        # A line above or below the piano goes along, whatever it is called.
        elif not sings and len(staves) > 1 and staves.count(2) == 1 and staves.count(1) == len(staves) - 1:
            sings = True; at = staves.index(2); parts.append(parts.pop(at)); staves.append(staves.pop(at))
        if sings:
            if staves != [2] and (len(parts) < 2 or staves[-1] != 2 or set(staves[:-1]) != {1}): raise Unfit(f'staves {staves}')
            for part in parts[:-1]: self.sung += self.voice(part)
            parts, staves = parts[-1:], staves[-1:]
        if len(staves) == 1 and staves[0] > 2: self.staves = staves[0]
        elif staves not in ([2], [1, 1]): raise Unfit(f'staves {staves}')
        if about and clefs.PLAYERS.search(about) and clefs.TWO_VOICES.search(about): raise Unfit('two instruments by name')
        self.pair = staves == [1, 1] and about is not None
        if self.pair:
            names = {p.get('id'): p.findtext('part-name') or '' for p in root.iter('score-part')}
            try: parts = clefs.hands(parts, [names.get(p.get('id'), '') for p in parts], about)
            except clefs.TwoPlayers as e: raise Unfit(str(e))
        # The score as it was read and mended, and of its parts those of the piano, the right hand first.
        self.root, self.parts = root, parts
        self.bars, self.items, self.marks, self.clefs, self.keys, self.words, self.slurs = [], [], [], [], [], [], []
        for number, part in enumerate(parts): self.read(part, number if len(parts) == 2 else None)
        self.items.sort(key=lambda i: i.start)
        self.starting = [i.start for i in self.items]
        self.written = self.kind(root, staves, piece or {}, sings)
        if self.written not in hands.KINDS: raise Unfit('not for the piano: ' + self.written)

    def kind(self, root, staves, piece, sings):
        """What it was written for: what the list of pieces says, else what the score says of itself."""
        if piece.get('written'): return piece['written']
        if self.shared: return 'hymn'
        if sings: return 'arranged'
        if piece.get('keyboard'): return 'piano'
        played = [(i.staff - 1, i.start, i.end) for i in self.items if i.sounds and not i.grace for _ in i.notes]
        return hands.written(piece.get('title', ''), piece.get('composer', ''), [p.findtext('part-name') or '' for p in root.iter('score-part')], [''.join(c.itertext()).strip() for c in root.findall('credit/credit-words')], staves, played)

    def voice(self, part):
        """(key, start, end) of each note of a singer, those tied together as one."""
        division, start, move, out, open_ = 1, Fraction(0), 0, [], {}
        for bar in part.findall('measure'):
            clock, longest, last = Clock(division), Fraction(0), Fraction(0)
            for e in bar:
                if e.tag == 'attributes':
                    if e.find('divisions') is not None: division = clock.division = int(e.findtext('divisions'))
                    if e.find('transpose') is not None: move = int(e.findtext('transpose/chromatic') or 0) + 12 * int(e.findtext('transpose/octave-change') or 0)
                elif e.tag in ('backup', 'forward'): clock.move(int(e.findtext('duration')) * (-1 if e.tag == 'backup' else 1))
                elif e.tag == 'note' and e.find('grace') is None:
                    length = clock.length(e); begin = last if e.find('chord') is not None else clock.now
                    if e.find('chord') is None: last = clock.now; clock.on(e, length)
                    # Small notes are another version, for other words.
                    if e.find('pitch') is not None and e.find('cue') is None and not (e.find('type') is not None and e.find('type').get('size') in ('cue', 'grace-cue')):
                        key, a, b = midi(e) + move, round((start + begin) * QUARTER), round((start + begin + length) * QUARTER); kinds = {t.get('type') for t in e.findall('tie')}
                        if 'stop' in kinds and key in open_ and abs(out[open_[key]][2] - a) < 3: out[open_[key]][2] = b
                        else: open_[key] = len(out); out.append([key, a, b])
                        if 'start' not in kinds: open_.pop(key, None)
                longest = max(longest, clock.now)
            start += longest
        self.sings_until = round(start * QUARTER)
        return out

    def read(self, part, staff):
        """`staff`: the only one of this part, or nothing when the part has both."""
        division, start, metre, groups, fifths, slurs = 1, Fraction(0), (4, 4), None, 0, Slurs()
        for index, bar in enumerate(part.findall('measure')):
            longest = Fraction(0); last = None; double = repeat = ending = False
            if bar.find('attributes/divisions') is not None: division = int(bar.findtext('attributes/divisions'))
            clock = Clock(division)
            tick = lambda time: round(time * QUARTER)
            place = lambda e, at: (int(e.findtext('staff') or 1) if staff is None else staff + 1)
            for e in bar:
                if e.tag == 'note':
                    length = clock.length(e)
                    grace, begin = e.find('grace') is not None, clock.now
                    if grace: length = Fraction(0)
                    if e.find('chord') is not None: begin = last.begin if last else clock.now
                    elif not grace: clock.on(e, length)
                    longest = max(longest, clock.now)
                    # Small notes: they are not to be played, and most extracts have none (`cut`).
                    if not grace and (e.find('cue') is not None or e.find('type') is not None and e.find('type').get('size') in ('cue', 'grace-cue')): e.set('small', 'yes')
                    seen, own = e.get('print-object') != 'no', (e, e.findtext('voice') or '1', place(e, clock.now), tick(start + begin))
                    if not seen: slurs.read(*own, None); continue
                    e = copy.deepcopy(e)
                    if staff is not None:
                        if e.find('staff') is None: ET.SubElement(e, 'staff')
                        e.find('staff').text = str(staff + 1)
                    voice = (e.findtext('voice') or '1') if staff is None else f'{4 * staff + int(e.findtext("voice") or 1)}'
                    if e.find('chord') is not None and last is not None: last.notes.append(e)
                    else:
                        last = Item(tick(start + begin), tick(start + begin + length), voice, [e], grace); last.begin = begin
                        self.items.append(last)
                    slurs.read(*own, last)
                elif e.tag in ('backup', 'forward'):
                    clock.move(int(e.findtext('duration')) * (-1 if e.tag == 'backup' else 1)); longest = max(longest, clock.now)
                elif e.tag == 'attributes':
                    if e.find('time/beats') is not None:
                        # Also 4+2+3 eighths, as Bartók writes his dances.
                        beats = e.findtext('time/beats')
                        try: metre, groups = (sum(map(int, beats.split('+'))), int(e.findtext('time/beat-type'))), beats if '+' in beats else None
                        except ValueError: raise Unfit('metre ' + beats)
                    if e.find('key/fifths') is not None: fifths = int(e.findtext('key/fifths'))
                    for clef in e.findall('clef'):
                        self.clefs.append((tick(start + clock.now), staff + 1 if staff is not None else int(clef.get('number') or 1), clef))
                elif e.tag == 'direction':
                    at = start + clock.now + Fraction(int(e.findtext('offset') or 0), division)
                    for kind in e.findall('direction-type/*'):
                        if kind.tag == 'words': self.words.append((tick(at), kind.text or ''))
                        if kind.tag in ('dynamics', 'wedge', 'pedal', 'octave-shift'): self.marks.append((tick(at), place(e, clock.now), kind, e.get('placement')))
                elif e.tag == 'barline':
                    right = e.get('location', 'right') == 'right'
                    if e.find('repeat') is not None: repeat = repeat or (('right' if right else 'left'),)
                    if e.find('ending') is not None and e.find('ending').get('type') == 'start' and e.find('ending').get('number', '1')[:1] != '1': ending = True
                    if right and e.findtext('bar-style') in ('light-light', 'light-heavy'): double = True
            full = Fraction(4 * metre[0], metre[1])
            if staff in (None, 0):
                self.bars.append(dict(start=tick(start), length=tick(start + longest) - tick(start), full=round(full * QUARTER), metre=metre, groups=groups, fifths=fifths, double=double, number=bar.get('number'),
                                      left=bool(repeat) and 'left' in repeat or ending, right=bool(repeat) and 'right' in repeat))
            else:
                if index >= len(self.bars) or abs(self.bars[index]['length'] - tick(longest)) > 2: raise Unfit('parts of different length')
            start += longest
        self.slurs += [(a, b) for a, b in slurs.found if a and b]
        self.end = round(start * QUARTER)
        if staff in (None, 1): self.mend()
        if self.sung and abs(self.sings_until - self.end) > 2: raise Unfit('parts of different length')

    def mend(self):
        """The bars as they are counted: two parts of one bar become one, and a bar longer than its metre several, or one in the metre that it has."""
        # Where each bar of the file begins, before any is joined or divided.
        self.measures = [bar['start'] for bar in self.bars]
        joined = []
        for bar in self.bars:
            before = joined[-1] if joined else None
            if len(joined) > 1 and 0 < bar['length'] < bar['full'] and before['length'] + bar['length'] == bar['full'] and before['metre'] == bar['metre'] and before['fifths'] == bar['fifths'] and not (before['right'] or before['double'] or bar['left']):
                before.update(length=bar['full'], double=bar['double'], right=bar['right'])
            else: joined.append(bar)
        long = [b for b in joined if b['length'] > b['full'] + 2]
        if not long: self.bars = joined; return
        sounding, end = [], 0
        for a, b in sorted((i.start, i.end) for i in self.items if i.end > i.start and not (not i.sounds and i.notes[0].find('rest') is not None and i.notes[0].find('rest').get('measure') == 'yes')):
            sounding.append((a, b))
        starts = [a for a, _ in sounding]; widest = max((b - a for a, b in sounding), default=0)
        def crossed(time): return any(b > time for a, b in sounding[bisect.bisect_left(starts, time - widest):bisect.bisect_left(starts, time)])
        clean = {}
        for b in long:
            kind = (b['metre'], b['length']); inner = range(b['start'] + b['full'], b['start'] + b['length'], b['full'])
            clean[kind] = clean.get(kind, True) and b['length'] % b['full'] == 0 and not any(map(crossed, inner))
        self.bars = []
        for b in joined:
            if b['length'] <= b['full'] + 2: self.bars.append(b); continue
            if clean[b['metre'], b['length']]:
                for i in range(b['length'] // b['full']):
                    last = (i + 1) * b['full'] == b['length']
                    self.bars.append({**b, 'start': b['start'] + i * b['full'], 'length': b['full'], 'double': b['double'] and last, 'left': b['left'] and i == 0, 'right': b['right'] and last})
                continue
            unit = b['metre'][1]
            while unit < 16 and b['length'] * unit % (4 * QUARTER): unit *= 2
            if b['length'] * unit % (4 * QUARTER) == 0 and b['length'] * unit // (4 * QUARTER) < 256: b.update(metre=(b['length'] * unit // (4 * QUARTER), unit), groups=None, full=b['length'])
            self.bars.append(b)

    # Where to cut

    def nodes(self):
        """The times where an extract may begin or end, with how good a place it is; and those that none goes over."""
        upbeats, times, walls = set(), {}, set()
        for i, bar in enumerate(self.bars):
            times[bar['start']] = i
            before = self.bars[i - 1] if i else None
            if bar['length'] < bar['full'] and (i == 0 or before['right'] or before['double']): upbeats.add(bar['full'] - bar['length'])
            if bar['left'] or before and before['right']: walls.add(bar['start'])
        for i, bar in enumerate(self.bars):
            if bar['length'] == bar['full']:
                for offset in upbeats: times.setdefault(bar['start'] + offset, i)
        times[self.end] = len(self.bars); walls.add(self.end)
        slurs, ties, melody = self.slurs, [], []
        lengths = [i.end - i.start for i in self.items if i.sounds and not i.grace and i.staff == 1]
        usual = sorted(lengths)[len(lengths) // 2] if lengths else 1
        edges, sounding = set(), []
        for item in self.items:
            if item.sounds and not item.grace: sounding.append((item.start, item.end))
            if any(t.get('type') == 'start' for n in item.notes for t in n.findall('tie')): ties.append(item.end)
        covered, end = [], None
        for a, b in sorted(sounding):       # stretches with sound
            if covered and a <= covered[-1][1]: covered[-1][1] = max(b, covered[-1][1])
            else: covered.append([a, b])
        starts, ends = {a for a, _ in covered}, {b for _, b in covered}
        top = {}
        for item in self.items:
            if item.sounds and item.staff == 1 and not item.grace: top[item.end] = max(top.get(item.end, 0), item.end - item.start)
        out, ties = {}, set(ties)
        begins, stops, closing = sorted(a.start for a, _ in slurs), sorted(b.start for _, b in slurs), {b.end for _, b in slurs} | {a.start for a, _ in slurs}
        barlines = {b['start'] for b in self.bars}
        for time, bar in times.items():
            crossing = bisect.bisect_left(begins, time) - bisect.bisect_left(stops, time)
            score = 3 * (bar > 0 and self.bars[bar - 1]['double'] and (bar == len(self.bars) or self.bars[bar]['start'] == time)) + 1.5 * (time in starts or time in ends)
            score += (time in closing) if not crossing else -min(2, 1.5 * crossing)
            score += (-1.5 if time in ties else 0) + (1 if top.get(time, 0) >= 2 * usual else 0)
            out[time] = score
        # In the middle of a bar no note goes on, and no beam.
        for item in self.items:
            if item.grace: continue
            for offset in upbeats:
                bar = self.bar(item.start); cut = bar['start'] + offset
                if item.start < cut < item.end or item.start == cut and any(b.text in ('continue', 'end') for n in item.notes for b in n.findall('beam')): out.pop(cut, None) if cut not in barlines else None
        return out, walls

    def bar(self, time):
        if not hasattr(self, 'starts'): self.starts = [b['start'] for b in self.bars]
        return self.bars[max(0, bisect.bisect_right(self.starts, time) - 1)]

    def inside(self, a, b):
        first = self.bars.index(self.bar(a)); return [x for x in self.bars[first:first + 9] if a < x['start'] + x['length'] and x['start'] < b]

    def windows(self, bars=4, taken=(), wanted=()):
        """The best row of extracts that do not overlap. `taken`: stretches that extracts have already, (from, to); `wanted`: where one should begin."""
        scores, walls = self.nodes(); times = sorted(scores); where = {t: i for i, t in enumerate(times)}; place = {id(b): i for i, b in enumerate(self.bars)}
        taken = sorted(taken); wanted = set(wanted)
        best = [(0, None)] * (len(times) + 1)
        for i in reversed(range(len(times))):
            best[i] = (best[i + 1][0], None)
            a = times[i]
            if a == self.end: continue
            first = place[id(self.bar(a))]; offset = a - self.bars[first]['start']; inside = self.bars[first:first + bars]
            b = self.end if first + bars == len(self.bars) and not offset else self.bars[first + bars]['start'] + offset if first + bars < len(self.bars) else None
            if b not in where or any(a < w < b for w in walls) or any(x < b and a < y for x, y in taken): continue
            if any(abs(x['length'] - x['full']) > 2 for x in inside): continue
            changes = len({(x['metre'], x['fifths']) for x in inside}) > 1
            value = max(.3, 3 + scores[a] + scores[b] - 2 * changes + 2 * (a in wanted)) + best[where[b]][0]
            if value > best[i][0]: best[i] = (value, b)
        out, i = [], 0
        while i < len(times):
            if best[i][1] is None: i += 1
            else: out.append((times[i], best[i][1])); i = where[best[i][1]]
        return out

    def number(self, index):
        """The number of a bar as an extract gives it."""
        own = self.bars[index]['number'] or ''
        return int(own) if own.isdigit() else index + 1

    def around(self, wanted, had=()):
        """Where the extracts may stand that have one of the `wanted` things twice: {thing: a bar from 0 for each time}. The longest first, then those that have
        most, then those that have one only once; none that holds one of `had`, (number of the first bar, bars), or lies in one. The metre changes only for the thing "changing"."""
        scores, _ = self.nodes(); out = []; long = [None] + [b['full'] for b in self.bars] + [None]
        # One bar written as two, for an upbeat or a repeat: 3/4 and 1/4 among bars of 4/4.
        halves = {i + k for i in range(len(self.bars) - 1) if long[i + 1] + long[i + 2] in (long[i], long[i + 3]) for k in (0, 1)} | {i for i, b in enumerate(self.bars) if b['metre'][0] == 1}
        there = [(i, i + bars) for number, bars in had for i in range(len(self.bars)) if self.number(i) == number]
        # What an extract has twice already is not cut again a bar further on.
        for x, y in there: wanted = {thing: at if thing == 'changing' or sum(x <= i < y for i in at) < 2 else [i for i in at if not x <= i < y] for thing, at in wanted.items()}
        for bars in (4, 3, 2):
            for i in range(len(self.bars) - bars + 1):
                inside = self.bars[i:i + bars]; a, b = inside[0]['start'], inside[-1]['start'] + inside[-1]['length']; changes = len({x['metre'] for x in inside}) > 1
                if changes and halves & set(range(i, i + bars)): continue
                if any(x['length'] != x['full'] for x in inside) or any(x['right'] or y['left'] for x, y in zip(inside, inside[1:])): continue
                times = max(sum(i <= x < i + bars for x in at) if (thing == 'changing') == changes else 0 for thing, at in wanted.items())
                if times < 1 or changes and times < 2 or any(x <= i and i + bars <= y or i <= x and y <= i + bars for x, y in there): continue
                if times < 2 and not any(i <= x < i + bars and not any(y <= x < z for y, z in there) for thing, at in wanted.items() if thing != 'changing' for x in at): continue
                out.append((times < 2, -bars, -times, -scores.get(a, 0) - scores.get(b, 0), a, b))
        return [(a, b, -bars) for _, bars, _, _, a, b in sorted(out)]

    # An extract

    def cut(self, a, b):
        """The music from a to b as a score of its own; raises Unfit for what the app cannot judge. Its attribute `hands`: which one plays each staff, where there are three."""
        items = self.items[bisect.bisect_left(self.starting, a):bisect.bisect_left(self.starting, b)]
        ticks = lambda t: t - a
        bars = self.inside(a, b); items = self.lanes(self.held(items, bars, b))
        at = lambda n: int(n.findtext('staff') or 1)
        # Of more than two staves those that have notes here.
        own = {s: s for s in (1, 2)}
        if self.staves > 2:
            used = sorted({at(n) for i in items if i.sounds for n in i.notes})
            if len(used) == 1: used = used + [used[0] + 1] if used[0] < self.staves else [used[0] - 1] + used
            if len(used) > 3: raise Unfit('more than three staves')
            own = {s: k for k, s in enumerate(used, 1)}; items = [i for i in items if at(i.notes[0]) in own]
        staves = len(own)
        if staves == 2 and not self.shared:
            # One key for both hands now and then is struck by one of them; where it is so at half of the places, the left hand has nothing of its own.
            struck = {s: {} for s in own}
            for i in items:
                for n in i.notes:
                    if i.sounds and not i.grace and not any(t.get('type') == 'stop' for t in n.findall('tie')): struck[at(n)].setdefault(i.start, set()).add(midi(n))
            upper, lower = struck.values(); both = upper.keys() & lower.keys(); same = sum(bool(upper[t] & lower[t]) for t in both)
            if same >= 3 and 2 * same >= len(both): raise Unfit('both hands on the same keys')
        # Copies, without what does not belong here.
        copies = {}
        for item in items:
            for note in item.notes:
                n = copy.deepcopy(note); copies[id(note)] = n
                if note.get('small') and n.find('cue') is None: n.insert(0, ET.Element('cue'))
                if staves != 2 or own != {1: 1, 2: 2}:
                    if n.find('staff') is not None: n.find('staff').text = str(own[at(note)])
                for key in list(n.attrib): del n.attrib[key]
                for e in list(n):
                    if e.tag in ('lyric', 'accidental', 'play', 'listen', 'instrument', 'footnote', 'level', 'tie', 'notehead', 'notehead-text'): n.remove(e)
                    else:
                        for x in e.iter():
                            for key in list(x.attrib):
                                if key.startswith(('default-', 'relative-', 'bezier-', 'color', 'font', 'id')): del x.attrib[key]
                old = [x for marks in n.findall('notations') for x in marks if x.tag in KEPT_NOTATIONS]
                for marks in n.findall('notations'): n.remove(marks)
                marks = ET.SubElement(n, 'notations'); marks.extend(old)
                for x in marks.findall('ornaments'):
                    for y in list(x):
                        if y.tag == 'wavy-line': x.remove(y)       # it may end outside
                    if len(x) == 0: marks.remove(x)
        # Ties inside.
        by = {}
        for item in items:
            for note in item.notes:
                if note.find('pitch') is not None and not item.grace: by.setdefault((midi(note), item.start), []).append((item, note))
        for item in items:
            if item.grace: continue
            for note in item.notes:
                if not any(t.get('type') == 'start' for t in note.findall('tie')): continue
                after = [(i, n) for i, n in by.get((midi(note), item.end), []) if any(t.get('type') == 'stop' for t in n.findall('tie'))]
                after = [x for x in after if x[0].voice == item.voice] or after
                if not after: continue
                for n, kind in ((copies[id(note)], 'start'), (copies[id(after[0][1])], 'stop')):
                    if any(t.get('type') == kind for t in n.findall('tie')): continue
                    tie = ET.Element('tie', type=kind); n.insert(max(i for i, e in enumerate(n) if e.tag in ('grace', 'chord', 'pitch', 'duration', 'tie')) + 1, tie)
                    ET.SubElement(n.find('notations'), 'tied', type=kind)
        for first, last, number in self.curves(items, a, b):
            for item, kind in ((first, 'start'), (last, 'stop')): ET.SubElement(copies[id(item.notes[0])].find('notations'), 'slur', type=kind, number=str(number))
        for n in copies.values():
            if len(n.find('notations')) == 0: n.remove(n.find('notations'))
        root = ET.Element('score-partwise', version='4.0')
        ET.SubElement(ET.SubElement(ET.SubElement(root, 'part-list'), 'score-part', id='P1'), 'part-name')
        part = ET.SubElement(root, 'part', id='P1')
        marks = [(time, own[staff], kind, place) for time, staff, kind, place in self.directions(a, b) if staff in own]
        clefs = [(time, own[staff], clef) for time, staff, clef in self.clefs if staff in own]
        # Under an octave line the notes are written an octave off; `key` keeps what sounds. engrave.py draws the line.
        octaves, begun = [], {}
        for time, staff, kind, _ in marks:
            if kind.tag != 'octave-shift': continue
            if kind.get('type') in ('up', 'down'): begun[staff, kind.get('number', '1')] = (time, kind)
            elif (staff, kind.get('number', '1')) in begun:
                start, first = begun.pop((staff, kind.get('number', '1')))
                octaves.append((ticks(start), ticks(time), staff - 1, {'8': 1, '15': 2}.get(first.get('size', '8'), 3) * (1 if first.get('type') == 'down' else -1)))
        marks = [m for m in marks if m[2].tag != 'octave-shift']
        sung = [(key, max(a, x), min(b, y)) for key, x, y in self.sung if x < b and y > a]
        if sung: root.set('sung', ' '.join(f'{key}:{ticks(x)}:{ticks(y)}' for key, x, y in sorted(sung, key=lambda n: n[1])))
        if octaves: root.set('octaves', ' '.join(str(x) for line in octaves for x in line))
        for item in items:
            for note in item.notes:
                n = copies[id(note)]
                if n.find('pitch') is None: continue
                n.set('key', str(midi(n)))
                for start, stop, staff, up in octaves:
                    if start <= ticks(item.start) < stop and at(n) == staff + 1: n.find('pitch/octave').text = str(int(n.findtext('pitch/octave')) - up)
        fifths = bars[0]['fifths']
        for index, bar in enumerate(bars):
            begin, end = max(a, bar['start']), min(b, bar['start'] + bar['length'])
            measure = ET.SubElement(part, 'measure', number=str(index + 1))
            if end - begin < bar['full']: measure.set('implicit', 'yes')
            head = ET.SubElement(measure, 'attributes')
            if index == 0: ET.SubElement(head, 'divisions').text = str(QUARTER)
            if index == 0 or bar['fifths'] != fifths:
                fifths = bar['fifths']; ET.SubElement(ET.SubElement(head, 'key'), 'fifths').text = str(fifths)
            if index == 0 or (bar['metre'], bar['groups']) != (bars[index - 1]['metre'], bars[index - 1]['groups']):
                time = ET.SubElement(head, 'time'); ET.SubElement(time, 'beats').text, ET.SubElement(time, 'beat-type').text = map(str, bar['metre'])
                if bar['groups']: time.set('groups', bar['groups'])
            if index == 0:
                ET.SubElement(head, 'staves').text = str(staves)
                for staff in range(1, staves + 1):
                    clef = [c for t, s, c in clefs if s == staff and t <= a]
                    self.clef(head, clef[-1] if clef else None, staff)
            if len(head) == 0: measure.remove(head)
            now = begin
            def move(to):
                nonlocal now
                if to != now: ET.SubElement(ET.SubElement(measure, 'backup' if to < now else 'forward'), 'duration').text = str(abs(ticks(to) - ticks(now)))
                now = to
            voices = sorted({i.voice for i in items if begin <= i.start < end}, key=lambda v: (min(i.staff for i in items if i.voice == v and begin <= i.start < end), int(v) if v.isdigit() else 0))
            # A change of clef goes into the voice that has a note at that time.
            changes = {}
            for t, s, c in clefs:
                if not voices or not begin <= t < end or t == a: continue
                rows = {v: [i for i in items if i.voice == v and begin <= i.start < end] for v in voices}
                mine = [v for v in voices if rows[v] and own.get(rows[v][0].staff) == s] or voices
                # Best where the note before ends there: behind a gap it would stand too early.
                voice = next((v for v in mine if any(i.start == t for i in rows[v]) and any(i.end == t and not i.grace for i in rows[v])), None) or next((v for v in mine if any(i.start == t for i in rows[v])), next((v for v in mine if not any(i.start < t < i.end for i in rows[v])), mine[0]))
                changes.setdefault(voice, []).append((t, s, c))
            for voice in voices:
                move(begin)
                row = [i for i in items if i.voice == voice and begin <= i.start < end]
                turns = sorted(changes.get(voice, []), key=lambda c: c[0])
                for item in row:
                    while turns and turns[0][0] <= item.start:
                        time, staff, clef = turns.pop(0)
                        if time > now: move(time)
                        self.clef(ET.SubElement(measure, 'attributes'), clef, staff)
                    if item.start > now: move(item.start)
                    for k, note in enumerate(item.notes):
                        n = copies[id(note)]
                        if n.find('voice') is None: n.insert(max(i for i, x in enumerate(n) if x.tag in ('grace', 'chord', 'pitch', 'rest', 'duration', 'tie')) + 1, ET.Element('voice'))
                        n.find('voice').text = voice
                        if n.find('duration') is not None: n.find('duration').text = str(ticks(item.end) - ticks(item.start))
                        measure.append(n)
                    now = item.end if not item.grace else now
                if now > end: raise Unfit('longer than its bar')
                for time, staff, clef in turns:
                    if time > now: move(time)
                    self.clef(ET.SubElement(measure, 'attributes'), clef, staff)
            # A hand that has nothing in a bar, not even a rest that is seen, gets one.
            for staff in range(1, staves + 1):
                if any(own[at(n)] == staff for i in items if begin <= i.start < end for n in i.notes): continue
                move(begin); note = ET.SubElement(measure, 'note'); ET.SubElement(note, 'rest', measure='yes'); now = end
                for tag, value in (('duration', ticks(end) - ticks(begin)), ('voice', 40 + staff), ('staff', staff)): ET.SubElement(note, tag).text = str(value)
            for time, staff, kind, placement in marks:
                if not (begin < time <= end if kind.get('type') in ('stop', 'discontinue') else begin <= time < end): continue
                move(time)
                e = ET.SubElement(measure, 'direction', placement=placement or ('below' if staff == 1 or kind.tag == 'pedal' else 'below'))
                ET.SubElement(e, 'direction-type').append(kind); ET.SubElement(e, 'staff').text = str(staff)
            move(end)
            if bar['double'] and end < b:
                line = ET.SubElement(measure, 'barline', location='right'); ET.SubElement(line, 'bar-style').text = 'light-light'
        self.signs(part, fifths=bars[0]['fifths'])
        # The middle one of three staves goes to the hand that has less far to reach then.
        if staves > 2: root.set('hands', min(('0 0 1', '0 1 1'), key=lambda h: reach(root, h)))
        for e in root.iter(): e.tail = None; e.text = (e.text or '').strip() or None
        return root

    @staticmethod
    def held(items, bars, b):
        """The items, where one goes over the end of its bar as long as the bar goes on: a rest, or a note whose length can be written."""
        edges = [x['start'] for x in bars if x['start'] <= b] + [min(b, bars[-1]['start'] + bars[-1]['length'])]; out = []
        for item in items:
            end = edges[bisect.bisect_right(edges, item.start)] if item.start < edges[-1] else b
            if item.grace or item.end <= end: out.append(item); continue
            notes, length = [copy.deepcopy(n) for n in item.notes], Fraction(end - item.start, QUARTER); plain = next(((k, d) for k, x in Clock.kinds.items() for d in (0, 1, 2) if x * (2 - Fraction(1, 2 ** d)) == length), None)
            if item.sounds and (plain is None or any(n.find('time-modification') is not None for n in notes)): raise Unfit('note over the end')
            for n in notes:
                for e in n.findall('dot') + ([] if item.sounds else n.findall('type')) + n.findall('beam') + [e for e in n.findall('tie') if e.get('type') == 'start']: n.remove(e)
                if item.sounds: n.find('type').text = plain[0]
                if item.sounds or plain:
                    if n.find('type') is None: ET.SubElement(n, 'type').text = plain[0]
                    at = list(n).index(n.find('type')) + 1
                    for _ in range(plain[1]): n.insert(at, ET.Element('dot'))
            new = Item(item.start, end, item.voice, notes, False); new.whole = item; out.append(new)
        return out

    @staticmethod
    def lanes(items):
        """The items, each voice without anything over itself: what lies over the note before it has a voice of its own. A rest beside notes says nothing."""
        last, more, out = {}, {}, []
        for item in items:
            before = last.get(item.voice)
            if item.grace or not before or item.start >= before.end: pass
            elif not item.sounds: continue
            elif not before.sounds: out.remove(before)
            else:
                own = more.setdefault(item.voice, []); free = next((k for k, end in enumerate(own) if end <= item.start), len(own))
                own[free:free + 1] = [item.end]; new = Item(item.start, item.end, f'{50 + 10 * free + int(item.voice) % 10}', item.notes, False); new.whole = getattr(item, 'whole', item); out.append(new)
                continue
            if not item.grace: last[item.voice] = item
            out.append(item)
        return out

    def curves(self, items, a, b):
        """The slurs of an extract, [(first item, last item, number)]: what goes over an edge is cut there."""
        inside, spans, used, out = {id(getattr(i, 'whole', i)): i for i in items}, {}, [], []
        for x, y in self.slurs:
            x, y = inside.get(id(x), x), inside.get(id(y), y)
            if y.start < a or x.start >= b: continue
            # In the voice of the end that is inside; Verovio has no slurs at rests.
            here = [i in items for i in (x, y)]; voice = x.voice if here[0] or not here[1] else y.voice
            row = [i for i in items if i.voice == voice and i.sounds and (x.start, not x.grace) <= (i.start, not i.grace) and i.start <= y.start]
            first, last = (x if here[0] and x.sounds else row[0] if row else None), (y if here[1] and y.sounds else row[-1] if row else None)
            if first is None or last is None or first is last: continue
            # Among the small notes before a note, which have no time of their own, the file has the order.
            x, y = (first.start, not first.grace), (last.start, not last.grace)
            if x > y or x == y and not (first.grace and first.voice == last.voice): continue
            spans[first, last] = None
        bar = lambda item: self.bar(item.start)['start']
        for first, last in sorted(spans, key=lambda s: (s[0].start, not s[0].grace)):
            # The same number again only behind the slur before it, by the clock and in the order of the document: in a later bar, or in the same voice.
            alone = first.voice if first.voice == last.voice else None
            number = next((k for k, (end, voice) in enumerate(used) if bar(end) < bar(first) or voice and voice == alone and end.start < first.start), len(used))
            if number == len(used): used.append(None)
            used[number] = last, alone
            if number < 16: out.append((first, last, number + 1))
        return out

    @staticmethod
    def clef(head, clef, staff):
        new = copy.deepcopy(clef) if clef is not None else ET.fromstring('<clef><sign>%s</sign><line>%s</line></clef>' % (('G', 2) if staff == 1 else ('F', 4)))
        for key in list(new.attrib): del new.attrib[key]
        new.set('number', str(staff)); head.append(new)

    def directions(self, a, b):
        """Dynamics as they stand, with the one that holds at the beginning; hairpins, pedal and octave signs cut at the edges."""
        out, open_, dynamics = [], {}, {}
        def clean(kind, **new):
            k = copy.deepcopy(kind)
            for key in list(k.attrib):
                if key not in ('type', 'number', 'size', 'line', 'sign'): del k.attrib[key]
            for key, value in new.items(): k.set(key, value)
            for other in k.findall('other-dynamics'): k.remove(other)
            return k
        for time, staff, kind, placement in sorted(self.marks, key=lambda m: m[0]):
            if kind.tag == 'dynamics':
                if time <= a: dynamics[staff] = (time, kind, placement)
                elif time < b: out.append((time, staff, clean(kind), placement))
                continue
            number, how = (kind.tag, staff if kind.tag != 'wedge' else 0, kind.get('number', '1')), kind.get('type')
            if how in ('stop', 'discontinue'):
                if number not in open_: continue
                begin, where, first, side = open_.pop(number)
                x, y = max(a, begin), min(b, time)
                if x >= y: continue
                out += [(x, where, clean(first), side), (y, where, clean(kind), side)]
            elif how == 'change' and number in open_:
                begin, where, first, side = open_[number]; x, y = max(a, begin), min(b, time)
                if x < y: out += [(x, where, clean(first, type='start'), side), (y, where, clean(kind, type='stop'), side)]
                open_[number] = (time, staff, kind, placement)
            elif how in ('crescendo', 'diminuendo', 'start', 'up', 'down', 'change'): open_[number] = (time, staff, kind, placement)
        latest = max((t for t, *_ in dynamics.values()), default=None)
        for staff, (time, kind, placement) in dynamics.items():
            if time == latest or time == a: out.append((a, staff, clean(kind), placement))
        out = [m for m in out if m[2].tag != 'dynamics' or len(m[2])]
        order = {'dynamics': 1}
        return sorted(out, key=lambda m: (m[0], m[2].get('type') not in ('stop',), order.get(m[2].tag, 0)))

    @staticmethod
    def signs(part, fifths):
        """Accidentals by the usual rule: where the note last stood otherwise in the bar, or, as a reminder, in the bar before."""
        before, tied = {}, set()
        for bar in part.findall('measure'):
            if bar.find('attributes/key/fifths') is not None: fifths = int(bar.findtext('attributes/key/fifths'))
            signature = {letter: 0 for letter in FIFTHS}
            for i in range(abs(fifths)): signature[FIFTHS[i] if fifths > 0 else FIFTHS[6 - i]] = 1 if fifths > 0 else -1
            now, time, row, last = {}, 0, [], 0
            for e in bar:
                if e.tag == 'note':
                    length = int(e.findtext('duration') or 0)
                    begin = last if e.find('chord') is not None else time
                    if e.find('chord') is None: last, time = time, time + length
                    if e.find('pitch') is not None: row.append((begin, e.find('grace') is None, len(row), e))
                elif e.tag in ('backup', 'forward'): time += int(e.findtext('duration')) * (-1 if e.tag == 'backup' else 1)
            for *_, note in sorted(row, key=lambda r: r[:3]):
                step, alter, octave = pitch(note)
                if alter not in SIGNS: raise Unfit('sign')
                place = (note.findtext('staff'), step, octave)
                usual = now.get(place, signature[step])
                reminder = place not in now and before.get(place, alter) != alter
                # A tie carries its sign over the bar line, for itself only.
                if any(t.get('type') == 'stop' for t in note.findall('tie')): continue
                if alter != usual or reminder:
                    sign = ET.Element('accidental'); sign.text = SIGNS[alter]
                    note.insert(max(i for i, x in enumerate(note) if x.tag in ('grace', 'chord', 'pitch', 'duration', 'tie', 'voice', 'type', 'dot')) + 1, sign)
                now[place] = alter
            before = {**{(n.findtext('staff'), pitch(n)[0], pitch(n)[2]): pitch(n)[1] for *_, n in row}, **now}


def reach(root, hands=None, shared=False):
    """Half steps between the outer notes of the widest chord that one hand has to strike at once; one that is rolled is none. `shared`: four voices, which the
    hands share as they can."""
    hands = [int(h) for h in (hands or root.get('hands', '0 1')).split()]; chords, held, start = {}, [], 0
    for bar in root.find('part').findall('measure'):
        now = longest = last = 0
        for e in bar:
            if e.tag == 'note':
                length = int(e.findtext('duration') or 0); begin = last if e.find('chord') is not None else now
                if e.find('chord') is None: last, now = now, now + length
                if e.find('pitch') is None or e.find('grace') is not None or e.find('cue') is not None: continue
                chords.setdefault((hands[int(e.findtext('staff') or 1) - 1], start + begin), []).append((int(e.get('key')), e.find('notations/arpeggiate') is not None)); held.append((start + begin, start + begin + length, int(e.get('key'))))
            elif e.tag in ('backup', 'forward'): now += int(e.findtext('duration')) * (-1 if e.tag == 'backup' else 1)
            longest = max(longest, now)
        start += longest
    if not shared: return max((max(k for k, _ in keys) - min(k for k, _ in keys) for keys in chords.values() if not any(r for _, r in keys)), default=0)
    wide = 0
    for time in {a for a, *_ in held}:
        keys = sorted(k for a, b, k in held if a <= time < b)
        if len(keys) > 1: wide = max(wide, min(max(keys[i - 1] - keys[0], keys[-1] - keys[i]) for i in range(1, len(keys))))
    return wide


LETTERS, SEMITONES = 'CDEFGAB', dict(C=0, D=2, E=4, F=5, G=7, A=9, B=11)
MARKS = {'sharp': 1, 'flat': -1, 'natural': 0, 'double-sharp': 2, 'flat-flat': -2}


def along(step, alter, steps):
    """A note moved along the line of fifths, which keeps letter and sign right; with three signs it takes the next letter."""
    place = FIFTHS.index(step) + 7 * alter + steps
    while place // 7 > 2: place -= 12
    while place // 7 < -2: place += 12
    return FIFTHS[place % 7], place // 7


def places(root):
    """Of each note how many lines and spaces it stands above the lowest line of its staff, under the clef that holds there, and its key."""
    lines, clefs = [], {}
    for bar in root.iter('measure'):
        for e in bar:
            for clef in e.findall('clef') if e.tag == 'attributes' else ():
                sign, line, octave = clef.findtext('sign'), int(clef.findtext('line') or 0), int(clef.findtext('clef-octave-change') or 0)
                clefs[clef.get('number', '1')] = {'G': 32, 'F': 24, 'C': 28}.get(sign, 32) + 7 * octave - 2 * (line - 1)
            if e.tag == 'note' and e.find('pitch') is not None:
                step, _, octave = pitch(e); lines.append(LETTERS.index(step) + 7 * octave - clefs[e.findtext('staff') or '1'])
    return lines, [int(n.get('key')) for n in root.iter('note') if n.get('key')]


def way(lines, keys, steps):
    """How many half steps up or down the music goes that gets so many sharps more, by `places`: at most 7, and of two ways the one that stays closer to the staves. Where both leave the
    keyboard, the other way round, however far."""
    up = 7 * steps % 12
    def outside(shift):
        far = round(shift * 7 / 12)
        return sum(max(0, place + far - 9, -1 - place - far) for place in lines) + (10 ** 6 if max(keys) + shift > 108 or min(keys) + shift < 21 else 0)
    shift = min((up, up - 12), key=lambda s: (outside(s) >= 10 ** 6, abs(s) > 7, outside(s), abs(s)))
    if outside(shift) >= 10 ** 6: raise Unfit('off the keyboard')
    return shift


def in_key(root, sharps, shift=None):
    """The extract in the key with this signature. `shift`: so many half steps up, where it is a part of a longer piece that goes there as a whole (`way`). A signature inside moves along."""
    old = int(root.findtext('.//key/fifths')); steps = sharps - old
    if steps == 0: return root
    root = copy.deepcopy(root)
    if shift is None: shift = way(*places(root), steps)
    here = steps
    for note in root.iter():
        if note.tag == 'fifths':
            # With more than seven signs it is written in the other way.
            old = int(note.text); new = old + steps; new += -12 if new > 7 else 12 if new < -7 else 0; note.text = str(new); here = new - old
        if note.tag != 'note': continue
        for sign in note.findall('accidental'): note.remove(sign)
        if note.find('pitch') is None: continue
        step, alter, octave = pitch(note); sounding = midi(note) + shift; name, sign = along(step, alter, here); p = note.find('pitch')
        for mark in note.iter('accidental-mark'):       # the neighbour that an ornament goes to
            if mark.text not in MARKS: continue
            near = LETTERS[(LETTERS.index(step) + (-1 if mark.get('placement') == 'below' else 1)) % 7]
            mark.text = SIGNS[along(near, MARKS[mark.text], here)[1]]
        for e in list(p): p.remove(e)
        for tag, value in (('step', name), ('alter', sign), ('octave', (sounding - sign - SEMITONES[name]) // 12 - 1)): ET.SubElement(p, tag).text = str(value)
        assert midi(note) == sounding
        note.set('key', str(int(note.get('key')) + shift))
    for e in root.iter('key'):
        for mode in e.findall('mode'): e.remove(mode)
    Score.signs(root.find('part'), sharps)
    return root
