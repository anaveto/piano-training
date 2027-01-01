"""make-wholes.py SOURCES.json LEVELS.pkl MOVEMENTS APP WORK OUT.wholes: whole scores of the pieces that the extracts come from, as one file for Sight reading with whole pieces.

Needs scikit-learn (pip). SOURCES.json: a list of pieces as for make-extracts.py, {path, id, title, composer, style, collection, kind, source, licence, written} with the same words beside them (`sings`, `piano`,
`shared`, `free`, `original`, `keyboard`, `tune`); in place of `path` also `shelf` and `entry`, a score that a .pieces file of the app has already: its text stays there. `text`: an id whose text it shares.
LEVELS.pkl: the model for the level (levels.py). MOVEMENTS: movements.swift, built: the app's own reading of each score, its movements, their order and their length. APP: the folder with the .pieces files.
WORK: a folder for what is made, piece by piece: after a break the work goes on there. JOBS: how many processes (4). ONLY=read: no file yet; ONLY=pack: a file of what is read so far, the others are left out. ORDER: a file with
ids, JSON, in the order in which they are read, as far as it goes: with MOST=N the first N of them that are not read yet. The file is the same whatever the order.

Every piece whose score is there goes into the file, to be looked up by its id. A record for Sight reading gets each movement that is whole (`is_part`, `breaks_off`), for the piano by the rule of hands.py, and that no
better edition has beside it (`EDITIONS`, `doubles`). Its level in a key is the mean over its windows of four bars, each read as make-extracts.py reads an extract, all moved the same way.

The full tempo: what is printed; else what a person set behind a word; else the word on the page or in the title by MuseScore's table (WORDS); else the median of the marked pieces of the same style and metre. 120 and
80 that nobody printed are what programs write by themselves, and count as no mark. Such a tempo is written into the text, as a sound that no page shows, so that the app plays it; a score on a shelf stays as it is, and
has it in the names, `tempos`: {bar from 0: quarters a minute}, and so
has any text whose tempo changes inside without a sign that the app reads (`inside`): the app plays them as signs without words. `numbers` in the names: where the bar that an extract has by its number stands in the score, where it is not simply one less; `places`: {line: index} for those extracts that it does not lead there.

The file, little-endian: "SRW1", UInt32 number of movements, UInt32 offset of the names, UInt32 their length; 36 bytes for each movement (`record`); the texts, each LZMA (xz); the names as JSON, xz: a list of
{id, title, composer, style, collection, kind, source, licence, tune?, offset, length}, with `shelf` and `entry` where the text stands in another file, and both numbers 0. What does not fit into LARGEST goes into OUT-2, OUT-3.
"""
import base64, bisect, collections, copy, glob, importlib.util, itertools, json, lzma, os, pickle, re, statistics, struct, subprocess, sys, tempfile, time
os.environ.setdefault('OMP_NUM_THREADS', '1')
import xml.etree.ElementTree as ET
from multiprocessing import Pool
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path[:0] = [HERE, os.path.dirname(HERE)]
import clefs, extracts, features, hands, lean, same, titles


def tool(name):
    """A tool whose file name is no module's."""
    spec = importlib.util.spec_from_file_location(name.replace('-', '_'), f'{HERE}/{name}.py'); module = importlib.util.module_from_spec(spec); spec.loader.exec_module(module); return module


cutter = tool('make-extracts')
WINDOW, LARGEST = 4, 95_000_000
OFF = 255       # a level, where the movement does not lie on the keyboard in this key
ORDERS = {'dacapo', 'dalsegno', 'fine', 'tocoda', 'segno', 'coda', 'tempo'}


# The text

def told(part):
    """Of each bar what a song's first part says for all: [(ticks, direction)]: tempo, jumps and their signs, swing. Programs write these above the topmost staff alone."""
    out, unit = [], 1
    for bar in part.findall('measure'):
        own, now = [], 0; out.append(own)
        for e in bar:
            if e.tag == 'attributes' and e.findtext('divisions'): unit = int(e.findtext('divisions'))
            elif e.tag in ('note', 'forward') and e.find('chord') is None and e.find('grace') is None: now += int(e.findtext('duration') or 0) / unit
            elif e.tag == 'backup': now -= int(e.findtext('duration')) / unit
            elif e.tag == 'direction':
                sound = e.find('sound'); words = ' '.join(w.text or '' for w in e.iter('words'))
                if sound is not None and ORDERS & set(sound.attrib) or any(e.find('direction-type/' + tag) is not None for tag in ('metronome', 'segno', 'coda')) or re.search(r'swing|swung|straight', words, re.I) or word(words): own.append((now, copy.deepcopy(e)))
    return out


def whole(score):
    """The score as the app gets it: of a song the piano's part, with what the page says for all, and the singers' notes in `sung`."""
    source, first = score.root, score.root.find('part'); root = ET.Element('score-partwise', version=source.get('version', '4.0'))
    root.extend([e for e in source if e.tag in ('work', 'movement-title', 'identification')]); names = ET.SubElement(root, 'part-list')
    for own in score.parts: names.extend([p for p in source.iter('score-part') if p.get('id') == own.get('id')][:1])
    if first not in score.parts:
        unit, said = 1, lambda e: re.sub(r'\W', '', ''.join(e.itertext()))
        for bar, own in zip(score.parts[0].findall('measure'), told(first)):
            unit = int(bar.findtext('attributes/divisions') or unit); there = {said(d) for d in bar.findall('direction')}; place = 1 if len(bar) and bar[0].tag == 'attributes' else 0
            for at, e in reversed(own):
                if said(e) in there: continue
                for child in e.findall('staff') + e.findall('voice') + e.findall('offset'): e.remove(child)
                for x in reversed([move('forward', round(at * unit)), e, move('backup', round(at * unit))] if at else [e]): bar.insert(place, x)
    root.extend(score.parts)
    for note in root.iter('note'): note.attrib.pop('small', None)
    if score.staves > 2: fold(score.parts[0])
    if score.sung: root.set('sung', ' '.join(f'{key}:{a}:{b}' for key, a, b in sorted(score.sung, key=lambda n: n[1:])))
    return lean.lean(clock(root))


def trim(root, starts=()):
    """Takes off the bars behind the last note of the piano, a page that was never filled or further verses for the singer alone, and says how many they were. The bar line at their end goes to the last bar. `starts`: where each bar begins, as `sung` counts."""
    parts = [p.findall('measure') for p in root.findall('part')]; last = max((i for p in parts for i, bar in enumerate(p) if bar.find('note/pitch') is not None), default=None)
    if last is None or last + 1 >= len(parts[0]): return 0
    for part, bars in zip(root.findall('part'), parts):
        line = next((e for e in bars[-1].findall('barline') if e.get('location', 'right') == 'right'), None)
        if line is not None and not any(e.get('location', 'right') == 'right' for e in bars[last].findall('barline')):
            for e in line.findall('ending'): line.remove(e)
            bars[last].append(line)
        for bar in bars[last + 1:]: part.remove(bar)
    if root.get('sung') and starts: root.set('sung', ' '.join(f'{key}:{a}:{min(int(b), starts[last + 1])}' for key, a, b in (n.split(':') for n in root.get('sung').split()) if int(a) < starts[last + 1]))
    return len(parts[0]) - 1 - last


FINEST, FARTHEST, PARTS = 1_000_000, 200, 720_720


def clock(root):
    """Lengths that the app takes: it reads at most FINEST parts of a quarter, and no move of more than some FARTHEST quarters. Some programs write finer parts, and moves to and fro between two notes that undo each other."""
    for part in root.findall('part'):
        unit, fine = 1, False
        for bar in part.findall('measure'):
            for e in bar.iter('divisions'):
                unit = int(e.text); fine = unit > FINEST
                if fine: e.text = str(PARTS)
            if any(int(e.findtext('duration')) > FARTHEST * unit for e in bar if e.tag in WAYS):
                first = None
                for e in list(bar):
                    if e.tag == 'note': first = None
                    elif e.tag in WAYS and first is None: first, way = e, WAYS[e.tag] * int(e.findtext('duration'))
                    elif e.tag in WAYS: way += WAYS[e.tag] * int(e.findtext('duration')); bar.remove(e); first.tag = 'forward' if way > 0 else 'backup'; first.find('duration').text = str(abs(way))
            if not fine: continue
            at, begin = 0, 0; near = lambda t: round(t * PARTS / unit)
            for e in bar:
                long = e.find('duration')
                if long is None: continue
                length = int(long.text); begin = begin if e.find('chord') is not None else at; end = begin + length * WAYS.get(e.tag, 1); long.text = str(abs(near(end) - near(begin))); at = at if e.find('chord') is not None else end
    return root


WAYS = {'forward': 1, 'backup': -1}


def move(tag, length): e = ET.Element(tag); ET.SubElement(e, 'duration').text = str(length); return e


def fold(part):
    """Three staves as two: the app reads two. The middle one goes, bar by bar, to the hand that has less far to reach then (extracts.reach)."""
    for bar in part.findall('measure'):
        staff = lambda n: int(n.findtext('staff') or 1); notes = [n for n in bar.findall('note') if n.find('pitch') is not None]
        keys = {s: [extracts.midi(n) for n in notes if staff(n) == s] for s in (1, 2, 3)}
        wide = lambda a, b: max(keys[a] + keys[b], default=0) - min(keys[a] + keys[b], default=0)
        to = {1: 1, 2: 1 if wide(1, 2) < wide(2, 3) else 2, 3: 2}
        for e in bar.iter('staff'): e.text = str(to.get(int(e.text), 2))
        for e in bar.iter('staves'): e.text = '2'
        for head in bar.findall('attributes'):
            for clef in head.findall('clef'):
                if clef.get('number') == '2': head.remove(clef)
                elif clef.get('number') == '3': clef.set('number', '2')


# The tempo

# The words that MuseScore offers and the quarters a minute that it sets for each (its palette, src/palette/internal/palettecreator.cpp, TempoPattern): the middle of the range that metronomes print for them.
WORDS = dict(grave=35, largo=50, lento=52.5, larghetto=63, adagio=71, andante=92, andantino=94, moderato=114, allegretto=116, allegro=144, vivace=172, presto=187, prestissimo=200)
# What stands for one of them in other words.
ALIKE = [(r'prestissimo', 'prestissimo'), (r'presto|sehr schnell|très vite|tres vite|so rasch', 'presto'), (r'allegretto|etwas bewegt|con moto|animé|anime\b|un peu vif', 'allegretto'),
         (r'(?:allegro|allo\.?) (?:ma )?(?:non troppo|moderato|maestoso|commodo|comodo)|mäßig schnell|mässig schnell', 'moderato'), (r'vivace|vivo\b|vivacissimo|lebhaft|\bvif\b|lively', 'vivace'), (r'allegro|\ball[eo]\b|schnell|rasch|geschwind|frisch|\bfast\b|\bbright', 'allegro'),
         (r'andantino', 'andantino'), (r'larghetto', 'larghetto'), (r'larg(?:o|amente)|breit', 'largo'), (r'adagi|sehr langsam|très lent|tres lent', 'adagio'), (r'\blent|langsam|\bslow|getragen', 'lento'), (r'grave\b', 'grave'),
         (r'moderato|mässig|mäßig|modéré|modere|\bmoderate', 'moderato'), (r'andant|ruhig|gehend|sostenuto', 'andante')]


def word(text):
    """Which word of WORDS a tempo mark or a title has; nothing for none, and none for the way back to the first tempo."""
    text = text.casefold()
    if re.search(r'\btempo (?:i|1|primo)\b|a tempo', text): return None
    found = [(m.start(), len(p), to) for p, to in ALIKE for m in [re.search(p, text)] if m]
    # The first word that stands there; of two at one place the longer way to say it.
    return min(found, key=lambda f: (f[0], -f[1]))[2] if found else None


UNITS = {'breve': 8, 'whole': 4, 'half': 2, 'quarter': 1, 'eighth': .5, '16th': .25}


def signs(bar, late):
    """The signs of a bar that stand before its first sounding note or beside it, or with `late` those behind it: a tempo is often printed behind the rests of an upbeat."""
    at, out, first = 0, [], None
    for e in bar:
        if e.tag in ('direction', 'sound'): out.append((at, e))
        elif e.tag == 'note' and e.find('rest') is None and e.find('chord') is None: first = at if first is None else min(first, at)
        if e.tag in ('note', 'forward') and e.find('chord') is None and e.find('grace') is None: at += int(e.findtext('duration') or 0)
        elif e.tag == 'backup': at -= int(e.findtext('duration'))
    return [e for at, e in out if (first is not None and at > first) == late]


def marks(part, index):
    """What a movement says of its tempo at its beginning: `printed`, a number of quarters that the page shows; `behind`, one that stands behind a word; `hidden`, one that no page shows; `words`.
    Where nothing stands before the first note, the first bar behind it counts and then the beginning of the second, as after an upbeat; a word there counts if it is a tempo, which "rit." is not."""
    bars, start = part.findall('measure')[index:index + 2], None
    for bar, late in ((0, False), (0, True), (1, False)):
        out = dict(printed=None, behind=None, hidden=None, words='')
        for e in signs(bars[bar], late) if bar < len(bars) else ():
            sound = e if e.tag == 'sound' else e.find('sound'); tempo = float(sound.get('tempo')) if sound is not None and re.fullmatch(r'[\d.]+', sound.get('tempo') or '') else None
            seen = [x for x in e.findall('direction-type/*') if x.get('print-object') != 'no' and e.get('print-object') != 'no']; words = ' '.join((x.text or '').strip() for x in seen if x.tag == 'words').strip()
            if start and words and not word(words): continue
            metronome = next((x for x in seen if x.tag == 'metronome' and len(x.findall('beat-unit')) == 1), None); number = re.search(r'\d+(?:\.\d+)?', metronome.findtext('per-minute') or '') if metronome is not None else None
            if number and float(number[0]) > 1: out['printed'] = out['printed'] or float(number[0]) * UNITS.get(metronome.findtext('beat-unit'), 1) * (2 - .5 ** len(metronome.findall('beat-unit-dot')))
            elif tempo and words: out['behind'] = out['behind'] or tempo
            elif tempo: out['hidden'] = out['hidden'] or tempo
            if words: out['words'] = (out['words'] + ' ' + words).strip()
        if marked(out) or word(out['words']): return out
        start = start or out
    return start


BY_PROGRAM = {120, 80}


def marked(own):
    """The tempo that a person gave, in quarters a minute, or nothing: what is printed, what was set behind a word, or what was set without a word. A number that a program writes by itself is none."""
    if own['printed']: return own['printed']
    if own['behind'] and own['behind'] not in BY_PROGRAM and abs(own['behind'] - WORDS.get(word(own['words']), 0)) > 1: return own['behind']
    return own['hidden'] if own['hidden'] and own['hidden'] not in BY_PROGRAM and not own['behind'] else None


# A change inside a movement counts from so many bars on, and from so much on: what is shorter is a player's freedom that somebody wrote down, as in a ritardando.
LASTS, OTHER = 4, 1.15
FIRM = re.compile(r'\b(?:prestissimo|presto|vivace|vivacissimo|allegro|allegretto|andante|andantino|adagio|larghetto|largo|lento|grave|moderato|langsam|schnell|rasch|lebhaft)\b', re.I)
THAN = re.compile(r"^\W*(?:pi[uù]|meno|(?:un )?poco|noch|etwas|nicht|quasi|l.istesso|stesso)\b", re.I)


def inside(part, own, begin):
    """{bar: quarters a minute} where the tempo changes inside a movement that begins at `begin`, and the app does not know it from a sign (`speeds` of movements.swift): a sound that no page shows, a word without a number, or
    the way back to the first tempo."""
    first, last = own['first'], own['first'] + own['bars']; raw, now = [], begin
    for i, bar in enumerate(part.findall('measure')[first:last]):
        at, later = 0, None
        for e in bar:
            if e.tag in ('note', 'forward') and e.find('chord') is None and e.find('grace') is None: at += int(e.findtext('duration') or 0)
            elif e.tag == 'backup': at -= int(e.findtext('duration'))
            if e.tag not in ('direction', 'sound') or i == 0 and at <= 0: continue
            sound = e if e.tag == 'sound' else e.find('sound'); tempo = float(sound.get('tempo')) if sound is not None and re.fullmatch(r'[\d.]+', sound.get('tempo') or '') else None
            words = ' '.join((w.text or '').strip() for w in e.iter('words')).strip()
            if not tempo and words: tempo = begin if re.search(r'\btempo (?:i|1|primo)\b', words, re.I) else WORDS[word(words)] * beat(own['unit']) if FIRM.search(words) and not THAN.search(words) and word(words) else None
            if not tempo or tempo < 10: continue
            if at > 0: later = tempo
            else: now = tempo
        raw.append(now); now = later or now
    # Short ones go with what is before them.
    held, start = list(raw), 0
    for i in range(1, len(raw) + 1):
        if i < len(raw) and raw[i] == raw[start]: continue
        if start and i - start < LASTS: held[start:i] = [held[start - 1]] * (i - start)
        start = i
    other = lambda a, b: max(a, b) > OTHER * min(a, b); signs = {int(bar): speed for bar, speed in own['speeds']}; out, have = {}, begin
    for i in range(1, len(raw)):
        have = signs.get(first + i, have)
        if other(raw[i], have) and other(held[i], have): out[first + i] = have = round(held[i])
    return out


# Which are whole

# A title that says that the score is a part: in one word, by its bars, in brackets or alone. A "theme from" something is mostly the whole arrangement.
PART = re.compile(r"\b(?:excerpts?|extracts?|snippets?|preview|teaser|unfinished|inach\w+|incomplete|abridged|shortened|wip|work in progress|draft|practice sheet)\b|\bshort ver(?:sion\b|\.)|\bvar(?:iation|\.) ?\d+\b|\b(?:bars?|measures?|mm?\.|takte?) ?\d+ ?(?:-|–|to|bis) ?\d+|"
                  r"\b(?:intro(?:duction)?|opening|beginning|ending|verse|bridge|section|first page|first part) (?:from|of|to)\b(?! act\b)|\bchorus from\b|\((?:[^()]* )?intro\)|\((?:chorus|refrain|verse|opening|ending|beginning|first part|part (?:\d|i{1,3}))\)|"
                  r"\b(?:intro|theme|opening|ending|chorus|refrain|verse|beginning|melody) only\b|\bpart (?:\d|i{1,3})$", re.I)


def is_part(title):
    """Whether its title says that it is a part of a piece and no whole: also one variation of a set, which is no movement."""
    if re.search(r'\b(?:variations|fantas\w+|paraphrase|rondo|capriccio) (?:\w+ )?(?:on|sur|über) ', title, re.I): return bool(re.search(r'\bvar(?:iation|\.) ?\d+\b', title, re.I))
    return bool(PART.search(title))


def breaks_off(bars, empty, sung):
    """Whether a movement plainly stops before its end: more `empty` bars stood behind it (`trim`) than it has, as in a page that was hardly begun, and no singer has verses there. Neither a few empty bars nor a last chord that
    is tied into nothing says so: whole pieces have both."""
    return empty > bars and not sung


def again(root, first, last):
    """How often the same few bars come one behind the other from `first` up to `last`, by more than four in five of all bars: a broken conversion writes them without end."""
    parts = [p.findall('measure') for p in root.findall('part')]; bars = [tuple((extracts.midi(n), n.findtext('duration')) for p in parts if i < len(p) for n in p[i].findall('note') if n.find('pitch') is not None) for i in range(first, last)]
    return max((len(bars) / p for p in range(1, len(bars) // AGAIN + 1) if sum(a == b for a, b in zip(bars, bars[p:])) > .8 * (len(bars) - p)), default=1)


def is_minor(root, first, last, sharps, by_notes):
    """A movement ends on its keynote, in minor too where the last chord is a major one, or on the minor chord over its third; one that ends on neither keynote of its signature goes by the notes that sound longest."""
    for i in range(last - 1, first - 1, -1):
        keys = [extracts.midi(n) for p in root.findall('part') for bar in p.findall('measure')[i:i + 1] for n in bar.findall('note') if n.find('pitch') is not None]
        if not keys: continue
        home, bass, chord = 7 * sharps % 12, min(keys) % 12, {k % 12 for k in keys}; low = (home + 9) % 12
        return True if bass == low or bass == home and low in chord and (home + 7) % 12 not in chord else False if bass == home else by_notes
    return by_notes


# A piece

reader, model = None, None


def app(path, tempos={}):
    """What the app makes of a score (movements.swift), with tempos that its page does not show."""
    global reader
    if reader is None or reader.poll() is not None: reader = subprocess.Popen([sys.argv[3]], stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True, bufsize=1)
    reader.stdin.write(path + (f'\t{json.dumps(tempos)}' if tempos else '') + '\n'); reader.stdin.flush(); line = reader.stdout.readline()
    return json.loads(line) if line.strip() else dict(unread='the reader broke off')


def levels(rows):
    global model
    if model is None: model = pickle.load(open(sys.argv[2], 'rb'))
    return model.level(rows)


def windows(score, a, b):
    """[from, to] of each four bars, as the bars are counted (Score.mend)."""
    starts = [x['start'] for x in score.bars if a <= x['start'] < b]; return [(x, y) for x, y in zip(starts[::WINDOW], starts[WINDOW::WINDOW] + [b])]


def wrapped(sharps): return sharps - 12 if sharps > 7 else sharps + 12 if sharps < -7 else sharps


class Shape:
    """What the level needs of a window, read once: in another key the same notes stand elsewhere, with other signs before them. `rows(goal, shift)` is features.bars(extracts.in_key(root, goal, shift)), without a score of its own
    for each of the 15 keys, which took half of the time."""
    def __init__(self, root):
        self.root, self.own, self.fifths, self.bars = root, features.bars(root), [], []; self.old = int(root.findtext('.//key/fifths')); parts = root.findall('part'); self.plain = len(parts) == 1
        for bar in parts[0].findall('measure') if self.plain else ():
            first = latest = None; row, time, last, place = [], 0, 0, 0
            for e in bar:
                if e.tag == 'attributes':
                    if e.find('key/fifths') is not None: latest = len(self.fifths); first = latest if first is None else first
                    self.fifths += [int(f.text) for f in e.iter('fifths')]
                elif e.tag in ('backup', 'forward'): time += int(e.findtext('duration')) * (-1 if e.tag == 'backup' else 1)
                elif e.tag == 'note':
                    begin = last if e.find('chord') is not None else time
                    if e.find('chord') is None: last, time = time, time + int(e.findtext('duration') or 0)
                    if e.find('pitch') is None: continue
                    step, alter, octave = extracts.pitch(e); heard = e.find('cue') is None
                    row.append((begin, e.find('grace') is None, len(row), step, alter, 12 * (octave + 1) + extracts.SEMITONES[step] + alter, e.findtext('staff'), any(t.get('type') == 'stop' for t in e.findall('tie')), len(self.fifths) - 1, place if heard else None)); place += heard
            self.bars.append((first, latest, row, sorted(row, key=lambda r: r[:3]), place))

    def rows(self, goal, shift):
        steps = goal - self.old
        if steps == 0: return self.own
        if not self.plain: return features.bars(extracts.in_key(self.root, goal, shift))
        new = [f + steps - (12 if f + steps > 7 else -12 if f + steps < -7 else 0) for f in self.fifths]; here = [n - f for n, f in zip(new, self.fifths)] + [steps]; names, out, before, signature, shown = {}, [], {}, goal, 0
        for (first, latest, row, ordered, count), own in zip(self.bars, self.own):
            if first is not None: signature = new[first]
            if latest is not None: shown = new[latest]
            usual = {letter: 0 for letter in extracts.FIFTHS}; now, signs, there = {}, [False] * count, {}
            for i in range(abs(signature)): usual[extracts.FIFTHS[i] if signature > 0 else extracts.FIFTHS[6 - i]] = 1 if signature > 0 else -1
            for *_, number, step, alter, key, staff, tied, at, place in ordered:
                if (step, alter, at) not in names: names[step, alter, at] = extracts.along(step, alter, here[at])
                name, sign = names[step, alter, at]; spot = staff, name, (key + shift - sign - extracts.SEMITONES[name]) // 12 - 1; there[number] = spot, sign
                if tied: continue
                if place is not None: signs[place] = sign != now.get(spot, usual[name]) or spot not in now and before.get(spot, sign) != sign
                now[spot] = sign
            before = {**dict(there[n] for n in range(len(row))), **now}
            out.append([[(on, long, key + shift, staff, signs[i], grace, tie) for i, (on, long, key, staff, _, grace, tie) in enumerate(own[0])], own[1], shown, *own[3:]])
        return out


def measure(score, a, b, sharps, source, shared):
    """A movement by its windows: the level of each in every key, and what make-extracts.py says of an extract."""
    shown, out = set(), dict(windows=0, unread=collections.Counter(), flags=0, reach=0, apart=collections.Counter()); roots, notes, lines, keys, meetings = [], [], [], [], []
    for x, y in windows(score, a, b):
        out['windows'] += 1
        try: root = score.cut(x, y); own, _, _ = cutter.sounding(root)
        except extracts.Unfit as e: out['unread'][str(e)[:60]] += 1; continue
        if not own: continue
        out['flags'] |= cutter.difficulties(root, own); out['reach'] = max(out['reach'], extracts.reach(root, shared=shared)); meetings.append(hands.meeting(root)); shown |= {x for x in cutter.metres(root)[1] if x}
        why = hands.apart(root, score.written, source)
        if why: out['apart'][why] += 1
        high, all_ = extracts.places(root); lines += high; keys += all_; notes += own; roots.append(root)
    out.update(notes=len(notes), two=score.written != 'piano' and hands.for_two(meetings), crossed=sum(m[1] + m[2] for m in meetings), both=sum(m[0] for m in meetings), metres=len(shown) > 1, minor=cutter.is_minor(notes, sharps) if notes else False)
    table, shapes = [], [Shape(root) for root in roots]
    for goal in range(-7, 8):
        try: shift = extracts.way(lines, keys, goal - sharps) if goal != sharps else 0
        except (extracts.Unfit, ValueError): table.append(None); continue
        rows = [features.feats(shape.rows(wrapped(shape.old + goal - sharps), shift)) for shape in shapes]
        table.append([r for r in rows if r])
    flat = [r for rows in table if rows for r in rows]; found = iter(levels(flat)) if flat else iter(())
    out['levels'] = [None if rows is None else [round(float(next(found)), 3) for _ in rows] for rows in table]
    return out


def numbers(score):
    """Where the bars stand that an extract is named by: [[number, index], ...], from each number on one bar after another. A file counts them as its page does, with a 0 for an upbeat or without, and without a
    number of its own for the second half of a bar; an extract has the number, the app counts all from 0."""
    places = {}
    # Those that the file numbers go before those that are counted (Score.number).
    for i, bar in sorted(enumerate(score.bars), key=lambda b: not (b[1]['number'] or '').isdigit()): places.setdefault(score.number(i), bisect.bisect_right(score.measures, bar['start']) - 1)
    return [[n, k] for n, k in sorted(places.items()) if n - 1 not in places or places[n - 1] != k - 1]


def found_by(numbers, bar):
    """The place of the bar that an extract names, by `numbers`."""
    own = [pair for pair in numbers if pair[0] <= bar]; return own[-1][1] + bar - own[-1][0] if own else None


def alike(whole, k, cut):
    """How much of an extract's first two full bars stands in the score from bar k on, 0 to 1: the same names of notes at the same times. It may lie an octave away; an upbeat before them belongs to the bar before. Both by features.bars."""
    if len(cut) > 2 and cut[0][1] < cut[1][1] - .01 and not (k < len(whole) and abs(whole[k][1] - cut[0][1]) < .01): cut = cut[1:]
    def notes(bars, end=None):
        out, now = set(), 0.
        for own in bars:
            if end is not None and now >= end: break
            out |= {(round(now + n[0], 2), n[2] % 12) for n in own[0] if not n[5] and not n[6] and (end is None or now + n[0] < end - .01)}; now += own[1]
        return out, now
    need, end = notes(cut[:2]); have, _ = notes(whole[k:k + 12], end); return len(need & have) / max(1, len(need | have))


def places(root, numbers, rows, sure=True):
    """{line: index} of the extracts that `numbers` does not lead to their bar, by the notes: where a file counts from 1 again in each movement, or gives a bar no number. `rows`: [(line, bar, root of the extract)], by the line.
    `sure`: the extracts were cut from this very file; else its bars may have other numbers."""
    names = [m.get('number') or '' for m in root.find('part').findall('measure')]; plain = [n for n in names if n.isdigit()]
    if sure and len(plain) == len(names) == len(set(plain)): return {}
    whole, free, out, before = features.bars(root), [i for i, n in enumerate(names) if not n.isdigit()], {}, 0
    for line, bar, cut in rows:
        usual = found_by(numbers, bar); cut = features.bars(cut); own = {k: round(alike(whole, k, cut), 2) for k in {usual, *free, *(i for i, n in enumerate(names) if n == str(bar))} if k is not None and 0 <= k < len(whole)}
        if max(own.values(), default=0) < .8:
            far = {k: round(alike(whole, k, cut), 2) for k in range(len(whole))}
            if max(far.values()) >= .8: own = far
        if not own: continue
        # The same music at several places: the extracts stand in the order of the piece.
        best = max(own, key=lambda k: (own[k], k >= before, k == usual, -abs(k - (usual or 0)))); before = best
        if best != usual and own[best] >= .5: out[line] = best
    return out


def cuts(ids):
    """{id: (file, offset, length, [(line, bar)])}: the extracts of these works in the app's .scores files (make-extracts.py)."""
    out = {}
    for path in sorted(glob.glob(sys.argv[4] + '/*.scores')):
        with open(path, 'rb') as f: data = f.read()
        count, end, length = struct.unpack('<III', data[4:16]); names = json.loads(lzma.decompress(data[end:end + length])) if length else []; rows = collections.defaultdict(list)
        for i in range(count): work, bar, _, line = struct.unpack('<HHHH', data[16 + 28 * i:24 + 28 * i]); rows[work].append((line, bar))
        out.update({n['id']: (path, n['offset'], n['length'], sorted(rows[w])) for w, n in enumerate(names) if n['id'] in ids})
    return out


def extracts_of(cut):
    path, offset, length, rows = cut
    with open(path, 'rb') as f: f.seek(offset); lines = lzma.decompress(f.read(length)).split(b'\n')
    return [(line, bar, ET.fromstring(lines[line])) for line, bar in rows]


def chain(root, first, last):
    """A number for each two bars in a row, the same in every key: by these doubles are found."""
    read = [notes for notes, *_ in same.bars(root)][first:last]
    return [same.form(read[i:i + 2]) for i in range(len(read) - 1) if read[i] and read[i + 1]] or [same.form(read)]


def text_of(piece, shelves={}):
    """The XML of a score on one of the app's shelves."""
    name = piece['shelf']
    if name not in shelves: data = open(f'{sys.argv[4]}/{name}.pieces', 'rb').read(); shelves[name] = data, {e['id']: e for e in json.loads(data[8:8 + struct.unpack('<I', data[4:8])[0]])}
    data, entries = shelves[name]; e = entries[piece['entry']]; return lzma.decompress(data[e['offset']:e['offset'] + e['length']])


def mend(root, mends):
    """Puts right what is known to be wrong in a score, as the list of pieces has it in `mends`: {bar, key, to: [[step, alter, octave], ...]} gives the notes of this key other ones, or makes a rest of them where `to` is empty;
    {bar, staff, from, until, octaves} moves what begins between two quarters of a bar, as where a line of octaves was counted twice; {plain: true} takes the word that a part sounds in another octave away. Bars from 0."""
    for own in mends:
        for part in root.findall('part'):
            if own.get('plain'):
                for about in part.iter('attributes'):
                    for e in about.findall('transpose'): about.remove(e)
                continue
            bars, unit = part.findall('measure')[:own['bar'] + 1], 1
            for bar in bars: unit = int(bar.findtext('attributes/divisions') or unit)
            at = begin = 0
            for e in list(bars[-1]):
                long = 0 if e.find('grace') is not None or e.find('duration') is None else int(e.findtext('duration'))
                if e.tag == 'note': begin = begin if e.find('chord') is not None else at
                if e.tag == 'note' and e.find('pitch') is not None:
                    pitch = e.find('pitch')
                    if 'octaves' in own:
                        if (e.findtext('staff') or '1') == str(own['staff']) and own['from'] <= begin / unit < own['until']: pitch.find('octave').text = str(int(pitch.findtext('octave')) + own['octaves'])
                    elif extracts.midi(e) == own['key']:
                        for k, (step, alter, octave) in enumerate(own['to']):
                            note = copy.deepcopy(e) if k else e; new = note.find('pitch')
                            for x in list(new): new.remove(x)
                            for tag, value in (('step', step), ('alter', alter), ('octave', octave)):
                                if value != 0 or tag == 'octave': ET.SubElement(new, tag).text = str(value)
                            for x in note.findall('accidental'): note.remove(x)
                            if k: note.insert(0, ET.Element('chord')); bars[-1].insert(list(bars[-1]).index(e) + k, note)
                        if not own['to']: e.insert(list(e).index(pitch), ET.Element('rest')); e.remove(pitch)
                if e.find('chord') is None: at += long * WAYS.get(e.tag, 1)
    return root


def file_of(piece, path):
    """Where the score of a piece lies; one of a shelf, or one with mends, is written to PATH."""
    if 'shelf' not in piece and not piece.get('mends'): return piece['path']
    root = ET.fromstring(text_of(piece)) if 'shelf' in piece else clefs.load(piece['path'])
    open(path, 'wb').write(ET.tostring(mend(root, piece.get('mends', ())), encoding='utf-8')); return path


def ready(piece):
    """A score of a shelf as the app gets it here: with lengths that it reads, and without empty bars at the end; how many those were."""
    root = clock(mend(ET.fromstring(text_of(piece)), piece.get('mends', ()))); return root, trim(root)


def one(job):
    """All about one piece: {text?, movements} or {missing: why}."""
    index, piece = job; path = f'{tempfile.gettempdir()}/whole-{os.getpid()}.musicxml'
    try:
        score = extracts.Score(file_of(piece, path), piece.get('sings', False), piece.get('piano'), piece.get('original'), cutter.about(piece) if 'shelf' not in piece else None, piece.get('shared', False), {**piece, 'written': piece.get('written')})
        root, gone = ready(piece) if 'shelf' in piece else (whole(score), None); gone = trim(root, score.measures) if gone is None else gone; text = ET.tostring(root, encoding='utf-8'); open(path, 'wb').write(text)
        read = app(path)
        if 'unread' in read: return index, dict(missing='the app does not read it: ' + read['unread'][:60])
        out = dict(written=score.written, numbers=numbers(score), staves=score.staves, bars=read['bars'], movements=[], whole=hands.misplaced(root), clef=hands.clef(root), low=hands.low(root) if len(root.findall('part')) == 1 else False)
        if 'shelf' not in piece: out['text'] = lzma.compress(text, preset=6)
        if score.measures and len(score.measures) < read['bars']: return index, dict(missing='the app counts other bars')
        part = root.find('part')
        for own in read['movements']:
            a, last = score.measures[own['first']], own['first'] + own['bars']; b = score.measures[last] if last < len(score.measures) else score.end
            out['movements'].append({**own, 'mode': own['minor'], **measure(score, a, b, own['sharps'], piece['source'], piece.get('shared', False)), 'marks': marks(part, own['first']), 'empty': gone if last == read['bars'] else 0, 'sung': bool(root.get('sung')), 'again': again(root, own['first'], last), 'chain': chain(root, own['first'], last)})
            own = out['movements'][-1]; own['minor'] = is_minor(root, own['first'], last, own['sharps'], own['minor'])
        return index, out
    except extracts.Unfit as e: return index, dict(missing='left out: ' + str(e))
    except Exception as e: return index, dict(missing=f'not read: {type(e).__name__} {str(e)[:60]}')
    finally:
        if os.path.exists(path): os.remove(path)


def read_all(pieces, work, order=(), most=None):
    """{index: what `one` says}, kept in WORK/read.b64 under the piece's id. `order`: ids that are read first; `most`: how many are read now."""
    os.makedirs(work, exist_ok=True); kept, found, place = f'{work}/read.b64', {}, {p['id']: i for i, p in enumerate(pieces)}
    if os.path.exists(kept):
        data = open(kept, 'rb').read()
        if most != 0: os.truncate(kept, data.rfind(b'\n') + 1)      # A line that a break cut goes; where nothing is read now, another run may be writing it.
        for line in data.split(b'\n')[:-1]:
            ident, own = pickle.loads(base64.b64decode(line))
            if ident in place: found[place[ident]] = own
        print(len(found), 'pieces are done', file=sys.stderr, flush=True)
    jobs = [(i, p) for i, p in enumerate(pieces) if i not in found and ('path' in p or 'shelf' in p) and 'text' not in p]; began = time.time()
    rank = {ident: n for n, ident in enumerate(order)}; jobs = sorted(jobs, key=lambda j: rank.get(j[1]['id'], len(rank)))[:most]
    if not jobs: return found
    with Pool(int(os.environ.get('JOBS', 4)), maxtasksperchild=400) as pool, open(kept, 'ab') as keep:
        for number, (index, own) in enumerate(pool.imap_unordered(one, jobs, chunksize=1), 1):
            found[index] = own; keep.write(base64.b64encode(pickle.dumps((pieces[index]['id'], own))) + b'\n'); keep.flush()
            if number % 200 == 0: print(f'{number} of {len(jobs)} pieces, {time.time() - began:.0f} s', file=sys.stderr, flush=True)
    return found


# The full tempo of each

def beat(unit):
    """What a word's number is multiplied with. It counts quarters in every metre, in 6/8 as in 4/4: so do the marked pieces that have a word beside their number. Those in halves go faster, by a quarter in the middle."""
    return 1.25 if unit == 2 else 1


def medians(rows):
    """{(style, beats, unit): the middle tempo}, {style: ...} and so on, of [(style, (beats, unit), tempo)]; of fewer than FEW there is none."""
    of = collections.defaultdict(list)
    for style, metre, tempo in rows:
        for key in ((style, metre), style, metre, None): of[key].append(tempo)
    return {key: statistics.median(own) for key, own in of.items() if len(own) >= FEW or key is None}


FEW = 5


def usual(style, metre, middle): return next(middle[key] for key in ((style, metre), style, metre, None) if key in middle)


def full(own, title, style, middle):
    """(quarters a minute, where from) at the beginning of a movement: "marked", "word" or "median"."""
    given = marked(own['marks'])
    if given: return given, 'marked'
    said = word(own['marks']['words']) or word(own['name']) or word(title); metre = own['beats'], own['unit']
    return (WORDS[said] * beat(own['unit']), 'word') if said else (usual(style, metre, middle), 'median')


def played_at(root, tempos):
    """Writes into a score the tempos that it does not say, {bar: quarters a minute}, where the app reads them from it: at the very beginning, and behind a word. The others are given back."""
    part, left = root.find('part'), {}; bars = part.findall('measure')
    for first, tempo in tempos.items():
        bar, done, said = bars[first], False, f'{tempo:g}'
        for e in list(bar):
            if e.tag in ('note', 'forward', 'backup'): break
            if e.tag not in ('direction', 'sound'): continue
            sound = e if e.tag == 'sound' else e.find('sound'); words = ''.join(w.text or '' for w in e.iter('words')).strip()
            if first and not words: continue
            if sound is not None and sound.get('tempo'): sound.set('tempo', said); done = True
            elif first and not done and sound is None and word(words): ET.SubElement(e, 'sound', tempo=said); done = True
        if first == 0: bar.insert(0, ET.Element('sound', tempo=said))
        elif not done: left[first] = tempo
    return left


def finish(job):
    """A piece at its full tempo: its text, if it changed, the seconds of each movement, {first bar: (with repeats, without)}, the tempos that the app gets beside the text, how many it does not take, and `places`."""
    index, piece, own, begins, cut = job; path = f'{tempfile.gettempdir()}/whole-{os.getpid()}.musicxml'; root = ready(piece)[0] if 'shelf' in piece else ET.fromstring(lzma.decompress(own['text'])); part = root.find('part'); tempos = {}; other = places(root, own['numbers'], extracts_of(cut), 'shelf' not in piece) if cut else {}
    for m in own['movements']:
        begin = begins[m['first']]
        if abs(m['tempo'] - begin) > .5 + .01 * begin: tempos[m['first']] = round(begin)
        tempos.update(inside(part, m, begin))
    if not tempos: return index, lzma.compress(ET.tostring(root, encoding='utf-8'), preset=6) if 'shelf' in piece and piece.get('mends') else None, {m['first']: (m['played'], m['once']) for m in own['movements']}, {}, 0, other
    left = tempos if 'shelf' in piece else played_at(root, tempos)
    text = ET.tostring(root, encoding='utf-8'); open(path, 'wb').write(text); read = {m['first']: m for m in app(path, left)['movements']}; os.remove(path)
    return index, None if 'shelf' in piece and not piece.get('mends') else lzma.compress(text, preset=6), {first: (m['played'], m['once']) for first, m in read.items()}, left, sum(abs(m['tempo'] - begins[first]) > .5 + .01 * begins[first] for first, m in read.items()), other


# Which of them come

# The better edition of a piece that is there twice: an urtext or a typed edition, a hymnal, a file that was compared with what pianists play, then what somebody sent in.
EDITIONS = [r'DCML|craigsapp|Craig Sapp|Mozart-Ausgabe|TROMPA|Chopin Institute|Bach-Gesellschaft|first edition|Henle', r'OpenScore|BachScholar|openhymnal|Bach_chorale', r'compared with', r'.']


def edition(source): return next(i for i, pattern in enumerate(EDITIONS) if re.search(pattern, source))


def doubles(movements):
    """Of [(rank, chain)] the numbers of those that a better one is the same as, in whatever key: most of their pairs of bars are the same, or a good part of them in a piece of the same length, as where two editions write the ornaments otherwise. {number: the better one}"""
    index, gone = collections.defaultdict(list), {}
    def alike(own, other, n):
        most = max(len(set(own) - {None}), len(set(other) - {None}))
        return n >= ALIKE_PART * most or n >= max(6, AS_LONG_PART * most) and abs(len(own) - len(other)) <= max(1, .05 * max(len(own), len(other)))
    for number, (rank, own) in sorted(enumerate(movements), key=lambda m: (m[1][0], m[0])):
        pairs = {x for x in own if x is not None}; seen = collections.Counter(other for x in pairs for other in index[x])
        twin = next((other for other, n in seen.most_common(3) if alike(own, movements[other][1], n)), None)
        if twin is not None: gone[number] = twin; continue
        for x in pairs: index[x].append(number)
    return gone


ALIKE_PART, AS_LONG_PART, UNREAD_PART, AGAIN = .5, .3, .5, 32


def unfit(piece, own, m):
    """Why a movement does not come in Sight reading; nothing where it does."""
    if piece.get('exercise'): return 'an exercise'
    if is_part(piece['title']): return 'a part by its title'
    if own['whole']: return 'not for two hands: ' + own['whole']
    if m['two']: return 'not for two hands: both hands in one place'
    if own['low'] and any(s in piece['source'] for s in hands.SENT): return 'not for two hands: a low left hand under a treble clef'
    if breaks_off(m['bars'], m['empty'], m['sung']): return 'breaks off'
    if m['again'] >= AGAIN: return 'the same bars without end'
    if sum(m['unread'].values()) > UNREAD_PART * m['windows']: return 'bars that do not read: ' + m['unread'].most_common(1)[0][0]
    return None if m['levels'][m['sharps'] + 7] else 'too few notes'


def byte(level): return round(25 * min(10, max(.5, level)))


def beyond(m):
    """Whether a movement has notes that no piano has: then it is not asked for in its own key, and another edition of the piece comes before it."""
    return any(low < 21 or high > 108 for low, high in (m['right'], m['left']))


def record(work, piece, m, seconds):
    """The 36 bytes of a movement (docs/music-files.md)."""
    home, mean = sorted(m['levels'][m['sharps'] + 7]), [OFF if not own else byte(statistics.fmean(own)) for own in m['levels']]; tenths = lambda s: min(65535, max(1, round(10 * s)))
    if beyond(m): mean[m['sharps'] + 7] = OFF
    high = home[max(0, -(-9 * len(home) // 10) - 1)]; flags = m['flags'] & 0x3FF | m['swing'] << 13 | (m['changes'] or m['metres']) << 15
    return struct.pack('<HHHHHHBBBBBBBBB15B', work, m['first'], m['bars'], flags, *map(tenths, seconds), min(255, m['beats']), 0 if piece.get('free') else m['unit'], m['minor'] | min(127, m['reach']) << 1, m['sharps'] + 7, *m['right'], *m['left'],
                       min(255, max(0, round(25 * (high - statistics.fmean(home))))), *mean)


NAMED = 'id', 'title', 'composer', 'style', 'collection', 'kind', 'source', 'licence', 'tune', 'written', 'shelf', 'entry'


USUAL = [[1, 0]]


def pack(pieces, records, texts, target):
    """Writes the files: `records`: {index: [bytes without the work's number]}, `texts`: {index: (text, tempos)}; the paths and their sizes."""
    parts, size = [[]], 0
    for index, piece in enumerate(pieces):
        if index not in texts: continue
        length = len(texts[index][0] or b'') + 36 * len(records.get(index, ())) + 120
        if size + length > LARGEST: parts.append([]); size = 0
        parts[-1].append(index); size += length
    out = []
    for number, own in enumerate(parts, 1):
        place = {pieces[i]['id']: k for k, i in enumerate(own)}; table = b''.join(struct.pack('<H', k) + r[2:] for k, i in enumerate(own) for r in records.get(i, ())); offset, names, blocks, at = 16 + len(table), [], [], {}
        for i in own:
            text, tempos = texts[i]; piece = pieces[i]; name = {**{k: piece[k] for k in NAMED if k in piece}, 'offset': 0, 'length': 0, **({'tempos': tempos} if tempos else {}), **({'numbers': piece['numbers']} if piece.get('numbers', USUAL) != USUAL else {}), **({'places': piece['places']} if piece.get('places') else {})}
            if text: name.update(offset=offset, length=len(text)); name.pop('shelf', None); name.pop('entry', None); blocks.append(text); offset += len(text)
            names.append(name); at[piece['id']] = name
        for i, name in zip(own, names):
            if pieces[i].get('text') in at: name.update({k: at[pieces[i]['text']][k] for k in ('offset', 'length', 'shelf', 'entry', 'tempos', 'numbers') if k in at[pieces[i]['text']]})
        end = lzma.compress(json.dumps(names, ensure_ascii=False).encode(), preset=6); path = target if number == 1 else re.sub(r'(\.\w+)$', rf'-{number}\1', target)
        with open(path, 'wb') as f: f.write(b'SRW1' + struct.pack('<III', len(table) // 36, offset, len(end)) + table + b''.join(blocks) + end)
        out.append((path, len(names), len(table) // 36, offset + len(end)))
    return out


if __name__ == '__main__':
    pieces = json.load(open(sys.argv[1])); work = sys.argv[5]; order = json.load(open(os.environ['ORDER'])) if os.environ.get('ORDER') else ()
    found = read_all(pieces, work, order, 0 if os.environ.get('ONLY') == 'pack' else int(os.environ['MOST']) if os.environ.get('MOST') else None); place = {p['id']: i for i, p in enumerate(pieces)}
    good = {i: x for i, x in found.items() if 'missing' not in x}
    print(len(pieces), 'pieces,', len(good), 'read;', dict(collections.Counter(x['missing'] for x in found.values() if 'missing' in x).most_common(12)))
    if os.environ.get('ONLY') == 'read': sys.exit()
    for i in good: pieces[i]['numbers'] = good[i]['numbers']
    rows = [(i, m) for i in sorted(good) for m in good[i]['movements']]
    middle = medians((pieces[i]['style'], (m['beats'], m['unit']), marked(m['marks'])) for i, m in rows if marked(m['marks'])); tempos, kinds = collections.defaultdict(dict), {}
    for i, m in rows:
        tempo, kind = full(m, pieces[i]['title'] if len(good[i]['movements']) == 1 else '', pieces[i]['style'], middle); kinds[i, m['first']] = kind
        tempos[i][m['first']] = tempo
    cut = cuts({pieces[i]['id'] for i in good}); jobs = [(i, pieces[i], good[i], tempos[i], cut.get(pieces[i]['id'])) for i in sorted(good)]; texts, seconds, other = {}, {}, 0
    with Pool(int(os.environ.get('JOBS', 4))) as pool:
        for i, text, own, left, lost, by_line in pool.imap_unordered(finish, jobs, chunksize=4): texts[i] = text or good[i].get('text'), left; other += lost; pieces[i]['places'] = by_line; seconds.update({(i, first): s for first, s in own.items()})
    print('movements whose tempo the app reads otherwise:', other)
    for i, piece in enumerate(pieces):
        if place.get(piece.get('text')) in good: texts[i] = None, {}
    why = {(i, m['first']): unfit(pieces[i], good[i], m) for i, m in rows}; able = [(i, m) for i, m in rows if not why[i, m['first']]]
    # Of two in equal editions the first of the list stays.
    gone = doubles([((beyond(m), edition(pieces[i]['source']), i), m['chain']) for i, m in able])
    for number, twin in gone.items(): i, m = able[number]; why[i, m['first']] = 'the same piece in a better edition'; m['twin'] = pieces[able[twin][0]]['id'], able[twin][1]['first']
    records = collections.defaultdict(list)
    for i, m in rows:
        if not why[i, m['first']]: records[i].append(record(0, pieces[i], m, seconds[i, m['first']]))
    for path, names, count, size in pack(pieces, records, texts, sys.argv[6]): print(f'{os.path.basename(path)}: {names} works, {count} movements, {size / 1e6:.1f} MB')
    print(dict(collections.Counter(w or 'comes' for w in why.values()).most_common())); print('tempo of those that come:', dict(collections.Counter(kinds[k] for k, w in why.items() if not w)))
    # What it was made from, for a closer look: all but the texts.
    pickle.dump([dict(id=pieces[i]['id'], why=why[i, m['first']], kind=kinds[i, m['first']], full=tempos[i][m['first']], given=texts[i][1], seconds=seconds[i, m['first']], **{k: v for k, v in m.items() if k != 'chain'}) for i, m in rows], open(f'{work}/movements.pkl', 'wb'))
