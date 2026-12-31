"""slurs.py SOURCES.json OUT_FOLDER FILE.scores...: reads the slurs of existing extracts again from the pieces they were cut from (extracts.py, Slurs).

SOURCES.json: as for make-extracts.py, {path, id}, `sings` for a song; an id may come several times, with other files of the same piece.
Each extract is looked up in its piece by its bar number and note for note: beginning, length, voice, staff and key. Only its slurs are written anew,
and only where they are others than before or where a number stands for two at once; everything else stays as it is, which is checked before OUT
is written. Where no source matches, a slur that leads into another voice of the other staff goes. LOG: a file for a line about each extract.
"""
import collections, json, lzma, os, struct, sys, time
import xml.etree.ElementTree as ET
from multiprocessing import Pool
sys.path[:0] = [os.path.dirname(os.path.abspath(__file__))]
import extracts


def written(root):
    """The notes of an extract as they stand: [(element, measure, begin, end, voice, staff, key or None, grace, chord)], and how long each measure is."""
    out, long, start = [], [], 0
    for number, bar in enumerate(root.find('part').findall('measure')):
        now = last = longest = 0
        for e in bar:
            if e.tag == 'note':
                length, chord, key = int(e.findtext('duration') or 0) if e.find('grace') is None else 0, e.find('chord') is not None, e.get('key')
                begin = last if chord else now
                if not chord: last, now = now, now + length
                out.append((e, number, start + begin, start + begin + length, e.findtext('voice') or '1', e.findtext('staff') or '1', key and int(key), e.find('grace') is not None, chord))
            elif e.tag in ('backup', 'forward'): now += int(e.findtext('duration')) * (-1 if e.tag == 'backup' else 1)
            longest = max(longest, now)
        long.append(longest); start += longest
    return out, long


def by_voice(notes):
    rows = collections.defaultdict(list)
    for n in notes: rows[n[4]].append(n)
    return rows


def read(notes, clock):
    """The slurs as they stand, as pairs of places in `notes`: by the clock, as extracts.py numbered them once, or in the order of the document,
    as the app and Verovio read them; there (place, None) where a number begins again before it has ended."""
    marks = [(n[2], not n[7], i, s.get('type') == 'start', s.get('number', '1')) for i, n in enumerate(notes) for s in n[0].findall('notations/slur')]
    open_, early, out = {}, {}, set()
    for _, _, i, begins, number in sorted(marks) if clock else sorted(marks, key=lambda m: m[2:4]):
        if begins and not clock and number in early and notes[early[number]][1] == notes[i][1]: out.add((i, early.pop(number)))
        elif begins:
            if number in open_ and not clock: out.add((open_[number], None))
            open_[number] = i
        elif number in open_: out.add((open_.pop(number), i))
        else: early[number] = i
    return out


def places(score, bar, long):
    """Where an extract with this number and these measures may begin in its piece."""
    for index, own in enumerate(score.bars):
        if (int(own['number']) if (own['number'] or '').isdigit() else index + 1) != bar: continue
        yield own['start']
        if long[0] < own['full']: yield own['start'] - long[0]


def found(score, notes, bar, long):
    """The slurs of the source for this extract, (pairs of places in `notes`, their numbers), or nothing where the notes are not the same."""
    rows = by_voice([(i,) + n[1:] for i, n in enumerate(notes)])
    for a in dict.fromkeys(places(score, bar, long)):
        b = a + sum(long); items = [i for i in score.items if a <= i.start < b]; own = collections.defaultdict(list); first = {}
        for item in items:
            for k, note in enumerate(item.notes):
                own[item.voice].append((item.start - a, item.end - a if not item.grace else item.start - a, note.findtext('staff') or '1', extracts.midi(note) if note.find('pitch') is not None else None, item.grace, k > 0, item))
        if set(own) != set(rows) or any([x[:6] for x in own[v]] != [(n[2], n[3], n[5], n[6], n[7], n[8]) for n in rows[v]] for v in own): continue
        for v in own:
            for x, n in zip(own[v], rows[v]):
                if not x[5]: first[id(x[6])] = n[0]
        return [(first[id(x)], first[id(y)], number) for x, y, number in score.curves(items, a, b)]


def without(root):
    for note in root.iter('note'):
        for marks in note.findall('notations'):
            for s in marks.findall('slur'): marks.remove(s)
            if len(marks) == 0: note.remove(marks)
    return ET.tostring(root, encoding='unicode')


def piece(job):
    """The lines of one piece with their slurs: [(line or nothing where it stays, what became of it, slurs before, slurs now)]."""
    block, bars, sources = job; lines, out, scores = lzma.decompress(block).decode().split('\n'), [], []
    for source in sources:
        try: scores.append(extracts.Score(source['path'], source.get('sings', False), True))
        except (extracts.Unfit, OSError, ET.ParseError, KeyError, ValueError, StopIteration) as e: scores.append(f'{type(e).__name__} {e}'[:60])
    for line, text in enumerate(lines):
        root = ET.fromstring(text); assert ET.tostring(root, encoding='unicode') == text, 'written otherwise'
        notes, long = written(root); was, new = read(notes, True), None
        for score in scores:
            if isinstance(score, str) or line not in bars: continue
            new = found(score, notes, bars[line], long)
            if new is not None: break
        about = lambda pairs: sorted([*(notes[i][2] for i in p), *(notes[i][5] for i in p), *(notes[i][4] for i in p)] for p in pairs)
        kind = 'from the source'
        if new is None:
            kind = 'no source matches' if scores and not all(isinstance(s, str) for s in scores) else 'no source'
            left = sorted(p for p in was if notes[p[0]][5] == notes[p[1]][5] or notes[p[0]][4] == notes[p[1]][4]); new = [(x, y, k % 16 + 1) for k, (x, y) in enumerate(left)]
        now = {(x, y) for x, y, _ in new}
        if now == was == read(notes, False) and len(now) == sum(len(n[0].findall('notations/slur')) for n in notes) / 2: out.append((None, kind, about(was), about(now))); continue
        plain = without(ET.fromstring(text)); without(root)
        for x, y, number in new:
            for i, how in ((x, 'start'), (y, 'stop')):
                marks = notes[i][0].find('notations')
                if marks is None: marks = ET.SubElement(notes[i][0], 'notations')
                ET.SubElement(marks, 'slur', type=how, number=str(number))
        text = ET.tostring(root, encoding='unicode'); again = written(ET.fromstring(text))[0]
        assert without(ET.fromstring(text)) == plain and '\n' not in text and read(again, True) == read(again, False) == now, 'the slurs read otherwise'
        out.append((text, kind, about(was), about(now)))
    return out


if __name__ == '__main__':
    began, sources = time.time(), collections.defaultdict(list)
    for x in json.load(open(sys.argv[1])): sources[x['id']].append(x)
    log = open(os.environ['LOG'], 'w') if os.environ.get('LOG') else None
    for path in sys.argv[3:]:
        data = open(path, 'rb').read(); target = os.path.join(sys.argv[2], os.path.basename(path)); assert os.path.realpath(target) != os.path.realpath(path), 'the file as given is not written over'
        count, end, length = struct.unpack_from('<III', data, 4); names = json.loads(lzma.decompress(data[end:end + length])); table = data[16:16 + 28 * count]; bars = collections.defaultdict(dict)
        for i in range(count): work, bar, _, line = struct.unpack_from('<HHHH', table, 28 * i); bars[work][line] = bar
        jobs = [(data[n['offset']:n['offset'] + n['length']], bars[w], sources[n['id']]) for w, n in enumerate(names)]
        body, offset, seen = [], 16 + 28 * count, collections.Counter()
        with Pool(int(os.environ.get('JOBS', 2))) as pool:
            for w, (own, new) in enumerate(zip(names, pool.imap(piece, jobs, chunksize=4))):
                block = jobs[w][0]
                if any(text for text, *_ in new):
                    lines = [text or old for (text, *_), old in zip(new, lzma.decompress(block).decode().split('\n'))]; block = lzma.compress('\n'.join(lines).encode(), preset=6)
                for line, (text, kind, was, now) in enumerate(new):
                    a, b = ({tuple(p) for p in x} for x in (was, now)); seen['extracts ' + kind] += 1; seen['extracts written anew'] += text is not None; seen['extracts with other slurs'] += a != b
                    seen['slurs before'] += len(a); seen['slurs now'] += len(b); seen['slurs that stay'] += len(a & b); seen['across before'] += sum(p[2] != p[3] for p in a); seen['across now'] += sum(p[2] != p[3] for p in b)
                    if log: print(json.dumps([os.path.basename(path), own['id'], w, line, bars[w].get(line), kind, text is not None, was, now]), file=log)
                own['offset'], own['length'] = offset, len(block); offset += len(block); body.append(block)
        last = lzma.compress(json.dumps(names, ensure_ascii=False).encode(), preset=6)
        with open(target, 'wb') as f: f.write(b'SRB3' + struct.pack('<III', count, offset, len(last)) + table + b''.join(body) + last)
        print(os.path.basename(path), count, 'extracts', dict(seen), f'{time.time() - began:.0f} s', flush=True)
