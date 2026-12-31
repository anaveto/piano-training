"""make-bank.py BOOK OUT [GRADE...]: the exercises of a book in every key, engraved, as one file per grade for the app.

Needs verovio (pip). BOOK holds GRADE-NUMBER.musicxml and .json (title "D minor - BWV 40"); see read-exercises.ts.
Each exercise is written in the 15 keys of its mode, without fingerings, at most 7 semitones up or down: of two ways the
one that stays closer to the staves. Exercises of a grade that differ only in the key count once. Verovio engraves each to lines of equal width.

The file, little-endian: "SRB2", UInt32 number of records, UInt32 width of a line; per record UInt16 exercise,
UInt16 key (sharps + 7, minor + 15), UInt32 offset; then the records, all Int16. A staff space is 180 units,
a quarter note 48 ticks.
  record: beats, beat type, ticks before the first bar line, ticks in all, lines, notes
  note:   key (0 for a rest), start, end, staff, voice, touch (0 plain, 1 legato, 2 staccato)
  line:   first tick, end tick, height, top line of each staff (2), columns, glyphs, strokes, shapes
  column: tick, x;  glyph: owner, code - 0xE000, x, y;  stroke: owner, x, y, x, y, width
  shape:  owner, curve (1: a line, then cubic curves) or polygon (0), points, x and y of each
  owner:  number of the note that the sign belongs to, or -1
"""
import glob, json, os, re, struct, sys
import xml.etree.ElementTree as ET
from concurrent.futures import ProcessPoolExecutor
from fractions import Fraction

FIFTHS = 'FCGDAEB'
SEMITONES = dict(C=0, D=2, E=4, F=5, G=7, A=9, B=11)
SIGNS = {0: 'natural', 1: 'sharp', -1: 'flat', 2: 'double-sharp', -2: 'flat-flat'}
BEFORE_SIGN = {'chord', 'pitch', 'rest', 'duration', 'tie', 'voice', 'type', 'dot'}
SPACE, TICKS, WIDTH, MARGIN = 180, 48, 130, 500


def tonic(title):
    """The key named in the title, as sharps of its signature and whether it is minor. (The mode in the files is wrong.)"""
    letter, sign, mode = re.match(r'([A-G])(?:-(flat|sharp))? (major|minor) - ', title).groups()
    sharps = FIFTHS.index(letter) - 1 + {'flat': -7, 'sharp': 7, None: 0}[sign]
    return (sharps - 3 if mode == 'minor' else sharps), mode == 'minor'


def pitch(note):
    p = note.find('pitch')
    return p.findtext('step'), int(p.findtext('alter') or 0), int(p.findtext('octave'))


def midi(step, alter, octave):
    return SEMITONES[step] + alter + 12 * (octave + 1)


def timed(root):
    """(bar, start, duration, note) in score order; times are ticks from the start."""
    out, start, division, bars = [], 0, 1, []
    for bar in root.find('part').findall('measure'):
        division = int(bar.findtext('attributes/divisions') or division)
        length = lambda e: Fraction(int(e.findtext('duration')) * TICKS, division)
        now = longest = previous = 0
        for e in bar:
            if e.tag == 'note':
                begin = previous if e.find('chord') is not None else now
                if e.find('chord') is None:
                    previous, now = now, now + length(e)
                out.append((len(bars), start + begin, length(e), e))
            elif e.tag == 'backup': now -= length(e)
            elif e.tag == 'forward': now += length(e)
            longest = max(longest, now)
        bars.append((start, longest))
        start += longest
    assert all(int(x) == x for _, a, b, _ in out for x in (a, b))
    return out, bars, int(start)


def clean(root):
    for bar in root.iter('measure'):
        for tag in ('print', 'sound', 'direction'):
            for e in bar.findall(tag): bar.remove(e)
    for note in root.iter('note'):
        for marks in note.findall('notations'):
            for e in marks.findall('technical'): marks.remove(e)
            if len(marks) == 0: note.remove(marks)
        for e in note.findall('accidental'): note.remove(e)


def free_stems(root):
    """The way of the stems, and the side and height of what goes with them, belong to the places that the notes had. Where a staff has one voice they are
    left to the engraving; of two voices the upper one keeps its stems up and the lower one down. A voice that goes over both staves keeps its own."""
    for bar in root.iter('measure'):
        voices, staves = {}, {}
        notes = [n for n in bar.findall('note') if n.get('print-object') != 'no']
        for note in notes:
            staff, voice = note.findtext('staff') or '1', note.findtext('voice') or '1'
            voices.setdefault(staff, set()).add(voice); staves.setdefault(voice, set()).add(staff)
        for note in notes:
            rest = note.find('rest')
            if rest is not None:
                for e in list(rest): rest.remove(e)
            if note.find('grace') is not None or len(voices[note.findtext('staff') or '1']) > 1 or len(staves[note.findtext('voice') or '1']) > 1: continue
            for e in note.findall('stem'):
                if e.text in ('up', 'down'): note.remove(e)
            for sign in note.findall('notations/*') + note.findall('notations/articulations/*'):
                if sign.tag != 'fermata':
                    for own in ('placement', 'orientation'): sign.attrib.pop(own, None)


def transpose(root, steps):
    """Moves every note along the line of fifths, which keeps letter and sign right, and the signature with it."""
    up = 7 * steps % 12
    keys = [(note.findtext('staff'), midi(*pitch(note))) for note in root.iter('note') if note.find('pitch') is not None]
    ledgers = lambda shift: sum(max(0, key + shift - (79 if staff == '1' else 59), (62 if staff == '1' else 41) - key - shift) for staff, key in keys)
    shift = min((s for s in (up, up - 12) if abs(s) <= 7), key=lambda s: (ledgers(s), abs(s)))
    for note in root.iter('note'):
        if note.find('pitch') is None: continue
        step, alter, octave = pitch(note)
        place = FIFTHS.index(step) + 7 * alter + steps
        name, sign = FIFTHS[place % 7], place // 7
        sounding = midi(step, alter, octave) + shift
        p = note.find('pitch')
        for e in list(p): p.remove(e)
        for tag, value in (('step', name), ('alter', sign), ('octave', (sounding - sign - SEMITONES[name]) // 12 - 1)):
            ET.SubElement(p, tag).text = str(value)
        assert midi(*pitch(note)) == sounding
    for e in root.iter('fifths'): e.text = str(int(e.text) + steps)
    for e in root.iter('key'):
        for mode in e.findall('mode'): e.remove(mode)


def write_signs(root, notes, sharps):
    """Accidentals by the usual rule: where the note last stood otherwise in the bar, or, as a reminder, in the bar before."""
    signature = {letter: 0 for letter in FIFTHS}
    for i in range(abs(sharps)): signature[FIFTHS[i] if sharps > 0 else FIFTHS[6 - i]] = 1 if sharps > 0 else -1
    bar, now, before = None, {}, {}
    for number, start, _, note in sorted((n for n in notes if n[3].find('pitch') is not None), key=lambda n: n[:2]):
        if number != bar: bar, before, now = number, (now if bar == number - 1 else {}), {}
        step, alter, octave = pitch(note)
        place = (note.findtext('staff'), step, octave)
        tied = any(e.get('type') == 'stop' for e in note.findall('tie'))
        usual = now.get(place, signature[step])
        reminder = place not in now and before.get(place, alter) != alter
        if (alter != usual or reminder) and not tied:
            sign = ET.Element('accidental'); sign.text = SIGNS[alter]
            note.insert(max(i for i, e in enumerate(note) if e.tag in BEFORE_SIGN) + 1, sign)
        now[place] = alter


def touches(order, notes):
    """How each note is meant: 1 under a slur, when the slur goes on after it; 2 with a staccato dot or wedge; 0 otherwise,
    also for dots under a slur (portato; a dot on its last note alone is staccato). A sign on one note of a chord is for all of it."""
    open_, slurs, dots = {}, [], set()
    for _, start, _, note in order:
        place = (note.findtext('staff'), note.findtext('voice'))
        for kind in ('stop', 'start'):
            for slur in note.findall('notations/slur'):
                if slur.get('type') != kind: continue
                number = slur.get('number', '1')
                if kind == 'start': open_[number] = (place, start)
                else: slurs.append((*open_.pop(number), start))
        if any(note.find(f'notations/articulations/{sign}') is not None for sign in ('staccato', 'staccatissimo')): dots.add((place, start))
    assert not open_, 'a slur without an end'
    out = []
    for (_, start, _, note), (key, first, end, *_) in zip(order, notes):
        place = (note.findtext('staff'), note.findtext('voice'))
        slurred = any(place == where and a < end <= b for where, a, b in slurs)
        dotted = (place, start) in dots
        portato = dotted and (slurred or any(place == where and start == b and (where, a) in dots for where, a, b in slurs))
        out.append(0 if key == 0 or first == end or portato else 1 if slurred else 2 if dotted else 0)
    return out


def numbers(text): return [round(float(x)) for x in re.findall(r'-?\d+(?:\.\d+)?', text)]


def read_drawing(svg, notes, bars, total):
    """The lines of one drawing: signs, strokes and shapes with the note they belong to."""
    ns = '{http://www.w3.org/2000/svg}'
    root = ET.fromstring(svg)
    page = root.find(f'.//{ns}g[@class="page-margin"]')
    height = numbers(root.find(f'{ns}svg').get('viewBox'))[3]
    lines = []
    for system in page.iter(f'{ns}g'):
        if system.get('class') != 'system': continue
        glyphs, strokes, shapes, staves, columns, seen = [], [], [], [], {}, []
        def walk(e, owner, kind):
            name = e.get('class') or ''
            if 'placeholder' in name or 'tempo' in name or 'mNum' in name: return
            identity = e.get('id') or ''
            if name in ('note', 'rest') and identity in ids:
                owner = ids[identity]; seen.append(owner)
            tag = e.tag.replace(ns, '')
            if tag == 'use':
                code = int(e.get('{http://www.w3.org/1999/xlink}href')[1:5], 16)
                x, y, *scale = numbers(re.sub(r'scale.*', '', e.get('transform')))
                assert 'scale(0.72, 0.72)' in e.get('transform'), e.get('transform')
                glyphs.append((owner, code - 0xE000, x, y))
                if owner >= 0 and (kind == 'notehead' or name == 'rest' or kind == 'rest'):
                    tick = notes[owner][1]; columns[tick] = min(columns.get(tick, x), x)
            elif tag == 'path':
                d = e.get('d'); points = numbers(d); width = int(e.get('stroke-width') or 0)
                if 'C' in d: shapes.append((owner, 1, points))
                else:
                    assert len(points) == 4, d
                    if kind == 'staff': staves.append((points[1], points[0], points[2], width))
                    else: strokes.append((owner, *points, width))
            elif tag == 'polygon': shapes.append((owner, 0, numbers(e.get('points'))))
            elif tag == 'rect':
                x, y, w, h = (round(float(e.get(k))) for k in ('x', 'y', 'width', 'height'))
                strokes.append((owner, x + w // 2, y, x + w // 2, y + h, w))
            elif tag == 'ellipse':
                if name != 'dots' and kind != 'dots': raise ValueError('ellipse in ' + kind)
                cx, cy, r, _ = (round(float(e.get(k))) for k in ('cx', 'cy', 'rx', 'ry'))
                assert owner >= 0
                glyphs.append((owner, 0x1E7, cx - r, cy))     # an augmentation dot
            elif tag in ('text', 'tspan'): raise ValueError('text in ' + kind)
            for child in e: walk(child, owner, name or kind)
        ids = {f'n{i}': i for i in range(len(notes))}
        for child in system: walk(child, -1, '')
        rows = sorted({s[0] for s in staves})
        assert len(rows) == 10 and all(b - a == SPACE for a, b in zip(rows[:4] + rows[5:9], rows[1:5] + rows[6:])), rows
        for row in rows:
            mine = [s for s in staves if s[0] == row]
            strokes.append((-1, min(s[1] for s in mine), row, max(s[2] for s in mine), row, mine[0][3]))
        first = min(notes[i][1] for i in seen); end = max(notes[i][2] for i in seen)
        # The mark for the time runs to the end of the line's last bar.
        right = max(s[2] for s in staves)
        columns = sorted(columns.items()) + [(end, right)]
        assert all(a[1] < b[1] for a, b in zip(columns, columns[1:])), columns
        lines.append(dict(first=first, end=end, seen=seen, rows=(rows[0], rows[5]), columns=columns, glyphs=glyphs, strokes=strokes, shapes=shapes, right=right))
    assert sorted(i for line in lines for i in line['seen']) == list(range(len(notes)))
    assert lines[0]['first'] == 0 and lines[-1]['end'] == total and all(a['end'] == b['first'] for a, b in zip(lines, lines[1:]))
    if len(lines) == 1: tops = [(0, height - 2 * MARGIN)]
    else:       # Two lines share the page: the border lies halfway between their staves.
        cuts = [0] + [(a['rows'][1] + 4 * SPACE + b['rows'][0]) // 2 for a, b in zip(lines, lines[1:])] + [height - 2 * MARGIN]
        tops = list(zip(cuts, cuts[1:]))
    for line, (top, bottom) in zip(lines, tops):
        line['height'] = bottom - top
        line['rows'] = tuple(y - top for y in line['rows'])
        line['glyphs'] = [(o, c, x, y - top) for o, c, x, y in line['glyphs']]
        line['strokes'] = [(o, x1, y1 - top, x2, y2 - top, w) for o, x1, y1, x2, y2, w in line['strokes']]
        line['shapes'] = [(o, k, [v - top * (i % 2) for i, v in enumerate(p)]) for o, k, p in line['shapes']]
    return lines


toolkit = None

def engrave(job):
    """All 15 keys of one exercise: [(key, record)]."""
    global toolkit
    if toolkit is None:
        sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'verovio'))
        from library import library
        toolkit = library().toolkit()
        toolkit.setOptions(dict(pageWidth=(WIDTH * SPACE + 2 * MARGIN) // 10, pageHeight=6000, scale=40, adjustPageHeight=True, breaks='auto',
                                header='none', footer='none', svgViewBox=True, font='Bravura', minLastJustification=0.0, mnumInterval=0, staffLineWidth=0.22))
    path, sharps, minor = job
    out = []
    for target in range(-7, 8):
        root = ET.parse(path).getroot()
        clean(root)
        if target != sharps:
            transpose(root, target - sharps)
            free_stems(root)
        order, bars, total = timed(root)
        write_signs(root, order, target)
        for i, (_, _, _, note) in enumerate(order): note.set('id', f'n{i}')
        notes = []
        for _, start, length, note in order:
            key = 0 if note.find('pitch') is None else midi(*pitch(note))
            notes.append((key, int(start), int(start + length), int(note.findtext('staff')) - 1, int(note.findtext('voice'))))
        beats, unit = int(root.findtext('.//time/beats')), int(root.findtext('.//time/beat-type'))
        full = beats * 4 * TICKS // unit
        upbeat = 0 if bars[0][1] == full else int(bars[0][1])
        toolkit.loadData(ET.tostring(root, encoding='unicode'))
        assert toolkit.getPageCount() == 1
        lines = read_drawing(toolkit.renderToSVG(1), notes, bars, total)
        if len(lines) == 2:     # Verovio fills the first line; the break goes to the bar line nearest the middle.
            measures = root.findall('.//measure')
            middle = min(range(1, len(bars)), key=lambda i: abs(bars[i][0] - total / 2))
            measures[middle].insert(0, ET.Element('print', {'new-system': 'yes'}))
            toolkit.setOptions(dict(breaks='encoded'))
            toolkit.loadData(ET.tostring(root, encoding='unicode'))
            assert toolkit.getPageCount() == 1
            lines = read_drawing(toolkit.renderToSVG(1), notes, bars, total)
            toolkit.setOptions(dict(breaks='auto'))
            assert len(lines) == 2 and lines[1]['first'] == bars[middle][0]
        # A tied note is one key held: the first note gets the whole time, the others none.
        for i, (_, _, _, note) in enumerate(order):
            if any(e.get('type') == 'start' for e in note.findall('tie')) and not any(e.get('type') == 'stop' for e in note.findall('tie')):
                chain, j = [i], i
                while any(e.get('type') == 'start' for e in order[j][3].findall('tie')):
                    j = next(k for k, n in enumerate(notes) if n[0] == notes[j][0] and n[1] == order[j][1] + order[j][2] and n[3:] == notes[j][3:])
                    chain.append(j)
                notes[i] = (*notes[i][:2], int(order[j][1] + order[j][2]), *notes[i][3:])
                for k in chain[1:]: notes[k] = (notes[k][0], notes[i][1], notes[i][1], *notes[k][3:])   # start = end: belongs to the note before
        record = [beats, unit, upbeat, total, len(lines), len(notes)]
        for note, touch in zip(notes, touches(order, notes)): record += (*note, touch)
        for line in lines:
            record += [line['first'], line['end'], line['height'], *line['rows'], *(len(line[k]) for k in ('columns', 'glyphs', 'strokes', 'shapes'))]
            for part in ('columns', 'glyphs', 'strokes'):
                for entry in line[part]: record += entry
            for owner, kind, points in line['shapes']: record += [owner, kind, len(points) // 2, *points]
        out.append((target + 7 + 15 * minor, struct.pack(f'<{len(record)}h', *record), len(lines), max(line['height'] for line in lines), line['right']))
    return out


def shape_of(path):
    """What two exercises share that differ only in the key: metre, times, voices, and each pitch as distance from the first."""
    root = ET.parse(path).getroot()
    order, bars, total = timed(root)
    pitches = [None if n.find('pitch') is None else midi(*pitch(n)) for *_, n in order]
    first = next(p for p in pitches if p is not None)
    return (root.findtext('.//time/beats'), root.findtext('.//time/beat-type'), total, bars[0][1],
            tuple(sorted((int(s), int(d), n.findtext('staff'), n.findtext('voice'), None if p is None else p - first) for (_, s, d, n), p in zip(order, pitches))))


if __name__ == '__main__':
    book, out, *grades = sys.argv[1:]
    os.makedirs(out, exist_ok=True)
    for grade in map(int, grades or (2, 4, 6, 8, 10)):
        known, jobs = {}, []
        for number in range(1, 151):
            path = f'{book}/{grade}-{number}.musicxml'
            if not os.path.exists(path): print('missing', path); continue
            sharps, minor = tonic(json.load(open(path[:-9] + '.json'))['title'])
            written = int(ET.parse(path).getroot().findtext('.//key/fifths'))
            if written != sharps: print(f'{grade}-{number}: signature of {written} sharps, title says {sharps}')
            same = known.setdefault((minor, shape_of(path)), number)
            if same != number: print(f'{grade}-{number} is {grade}-{same} in another key'); continue
            jobs.append((number, (path, written, minor)))
        with ProcessPoolExecutor(6) as pool: results = list(pool.map(engrave, [job for _, job in jobs], chunksize=5))
        entries = [(number, key, record) for (number, _), lines in zip(jobs, results) for key, record, *_ in lines]
        offset, index = 12 + 8 * len(entries), b''
        for number, key, record in entries:
            index += struct.pack('<HHI', number, key, offset); offset += len(record)
        with open(f'{out}/Bach-{grade}.bank', 'wb') as f:
            f.write(b'SRB2' + struct.pack('<II', len(entries), WIDTH * SPACE) + index + b''.join(r for *_, r in entries))
        every = [line for lines in results for line in lines]
        print(f'grade {grade}: {len(jobs)} exercises, {len(entries)} records, {offset / 1e6:.1f} MB; two lines or more: {sum(l[2] > 1 for l in every)};',
              f'height {min(l[3] for l in every) / SPACE:.1f} to {max(l[3] for l in every) / SPACE:.1f} spaces; right end {min(l[4] for l in every) / SPACE:.1f} to {max(l[4] for l in every) / SPACE:.1f}')
