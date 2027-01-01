#!/usr/bin/env python3
"""Takes out of the extracts what is there twice apart from its key.   same.py OUT_FOLDER FILE.scores... [FILE.leads...] [FILE.pieces...]

Extracts: the same keys at the same beats in the same metre, moved by any interval, also where all bars of a shorter one stand in a longer one. The
longer one stays; of two alike the one that is there already (in the environment: OLD, a folder with the files of before), the one with a singer, that also comes on more staves, that has a
composer, whose style has fewer extracts. Those with quarter tones, which a piano does not have, go, too, and those with a bar that is longer than its metre: the metronome
would count another bar than the printed one.
NEW=NAME.scores,... : only these lose extracts, also one of which all bars but one stand in another file; the rest stays as it is, with the lists that count its
extracts by number (Halves.list, Theory.passages).
Tunes (.leads): the same notes and chords; the one of the tune with more parts stays, and every part keeps its number.
Pieces: the same keys at the same beats from the first bar to the last; the one with more signs stays. The files as given are only read."""
import collections, json, lzma, os, re, struct, sys, time
import xml.etree.ElementTree as ET
from multiprocessing import Pool

STEP = dict(C=0, D=2, E=4, F=5, G=7, A=9, B=11)
SIGNS = {'staccato', 'accent', 'tenuto', 'strong-accent', 'staccatissimo', 'slur', 'wedge', 'pedal', 'words', 'fingering', 'fermata', 'repeat', 'trill-mark', 'mordent', 'inverted-mordent', 'arpeggiate'}


def bars(root):
    """Of each bar the set of (key, beat), a note held by a tie once more, how many quarters long it is, and how many its metre has; the parts together."""
    out = []
    for part in root.findall('part'):
        unit, full = 1, 4
        for number, bar in enumerate(part.findall('measure')):
            if number == len(out): out.append([set(), 0, full])
            now = last = 0
            for e in bar:
                if e.tag == 'attributes' and e.findtext('divisions'): unit = int(e.findtext('divisions'))
                if e.tag == 'attributes' and e.findtext('time/beats'): full = out[number][2] = 4 * sum(map(int, e.findtext('time/beats').split('+'))) / int(e.findtext('time/beat-type'))
                if e.tag == 'note' and e.find('grace') is None:
                    begin = last if e.find('chord') is not None else now
                    if e.find('chord') is None: last, now = now, now + int(e.findtext('duration') or 0) / unit
                    pitch = e.find('pitch')
                    if pitch is not None:
                        # `key`: what sounds, also under an octave line.
                        key = e.get('key') or 12 * int(pitch.findtext('octave')) + STEP[pitch.findtext('step')] + int(float(pitch.findtext('alter') or 0))
                        out[number][0].add((int(key), round(begin, 4)))
                elif e.tag in ('backup', 'forward'): now += int(e.findtext('duration')) / unit * (-1 if e.tag == 'backup' else 1)
                out[number][1] = max(out[number][1], now)
    return out


def form(bars):
    """The same for the same bars in another key; None without notes."""
    low = min((key for bar in bars for key, _ in bar), default=None)
    return low is not None and hash(tuple(tuple(sorted((key - low, at) for key, at in bar)) for bar in bars)) or None


def forms(job):
    """Of each extract of a piece the forms of all its runs of bars, {(first, bars): form}, by how many quarters a bar is longer than its metre, and whether somebody sings; None where it has quarter tones."""
    out = []
    for line in lzma.decompress(job).decode().split('\n'):
        root = ET.fromstring(line)
        if any(float(e.text or 0) % 1 for e in root.iter('alter')): out.append(None); continue
        read = bars(root); own = [notes for notes, *_ in read]
        out.append(({(a, b - a): form(own[a:b]) for a in range(len(own)) for b in range(a + 1, len(own) + 1)}, max((long - full for _, long, full in read), default=0), 'sung' in root.attrib))
    return out


def scores(paths, out):
    files, every, jobs, quarter, long = [], [], [], collections.defaultdict(set), collections.defaultdict(set)
    for path in paths:
        data = open(path, 'rb').read(); count, end, length = struct.unpack('<III', data[4:16]); works = json.loads(lzma.decompress(data[end:end + length]))
        files.append((path, data, works, [data[16 + 28 * i:44 + 28 * i] for i in range(count)])); jobs += [data[w['offset']:w['offset'] + w['length']] for w in works]
    with Pool(int(os.environ.get('JOBS', 4))) as pool: read = iter(pool.map(forms, jobs, chunksize=20))
    for f, (_, _, works, rows) in enumerate(files):
        own = [next(read) for _ in works]
        for i, row in enumerate(rows):
            work, bar, _, line = struct.unpack('<HHHH', row[:8])
            if own[work][line] is None: quarter[f].add(i); continue
            runs, longest, sings = own[work][line]
            if longest > 0.01:
                long[f].add(i)
                if os.environ.get('LIST'): print('  ', os.path.basename(files[f][0]), works[work]['id'], bar, f'a bar {longest:g} quarters longer than its metre')
                continue
            every.append((f, i, works[work], bar, (row[11], row[12]), runs, sings))
    gone = collections.defaultdict(set, {f: quarter[f] | long[f] for f in range(len(files))})
    there = set()
    for path in paths if os.environ.get('OLD') else ():
        before = os.path.join(os.environ['OLD'], os.path.basename(path))
        if not os.path.exists(before): continue
        data = open(before, 'rb').read(); count, end, length = struct.unpack('<III', data[4:16]); works = json.loads(lzma.decompress(data[end:end + length]))
        for i in range(count): work, bar = struct.unpack('<HH', data[16 + 28 * i:20 + 28 * i]); there.add((os.path.basename(path), works[work]['id'], bar, data[24 + 28 * i]))
    size = collections.Counter(x[2]['style'] for x in every); length = [max(n for _, n in x[5]) for x in every]
    new = {f for f, (path, *_) in enumerate(files) if os.path.basename(path) in os.environ.get('NEW', '').split(',')}
    def rank(k):
        f, i, work, *_, sings = every[k]
        return f in new, -length[k], (os.path.basename(files[f][0]), work['id'], every[k][3], length[k]) not in there, not sings, work['style'] != 'Four parts', work['composer'] in ('Various', 'Traditional', ''), size[work['style']], os.path.basename(files[f][0]), i
    kept, kinds = {}, collections.Counter()
    for k in sorted(range(len(every)), key=rank):
        f, i, work, bar, metre, runs, _ = every[k]; whole = runs[0, length[k]]
        if new and f not in new:
            for own in runs.values():
                if own: kept.setdefault((metre, own), k)
            continue
        if f in new and (metre, whole) not in kept and length[k] > 3: whole = next((own for (_, n), own in runs.items() if n == length[k] - 1 and (metre, own) in kept and every[kept[metre, own]][0] not in new), whole)
        if whole and (metre, whole) in kept:
            j = kept[metre, whole]; gone[f].add(i)
            kinds['of the same length' if length[j] == length[k] else 'inside a longer one', 'one file' if every[j][0] == f else 'two files'] += 1
            if os.environ.get('LIST'): print('  ', os.path.basename(files[f][0]), work['id'], bar, length[k], '=', os.path.basename(files[every[j][0]][0]), every[j][2]['id'], every[j][3], length[j])
        else:
            for own in runs.values():
                if own: kept.setdefault((metre, own), k)
    for f, (path, data, works, rows) in enumerate(files):
        lines, body, names, table = collections.defaultdict(list), [], [], []
        for i, row in enumerate(rows):
            if i not in gone[f]: lines[struct.unpack('<H', row[:2])[0]].append(i)
        place, offset = {}, 16 + 28 * (len(rows) - len(gone[f]))
        for w, work in enumerate(works):
            if w not in lines: continue
            block = data[work['offset']:work['offset'] + work['length']]
            text, own = lzma.decompress(block).decode().split('\n'), [struct.unpack('<H', rows[i][6:8])[0] for i in lines[w]]
            if len(set(own)) < len(text): block = lzma.compress('\n'.join(text[line] for line in own).encode(), preset=6)
            for new, i in enumerate(lines[w]): place[i] = len(names), new if len(set(own)) < len(text) else own[new]
            names.append({**work, 'offset': offset, 'length': len(block)}); body.append(block); offset += len(block)
        for i, row in enumerate(rows):
            if i in place: table.append(struct.pack('<H', place[i][0]) + row[2:6] + struct.pack('<H', place[i][1]) + row[8:])
        end = lzma.compress(json.dumps(names, ensure_ascii=False).encode(), preset=6)
        with open(os.path.join(out, os.path.basename(path)), 'wb') as file: file.write(data[:4] + struct.pack('<III', len(table), offset, len(end)) + b''.join(table) + b''.join(body) + end)
        print(f'{os.path.basename(path)}: {len(rows)} extracts, {len(gone[f])} out, {len(table)} stay; pieces {len(works)}, {len(works) - len(names)} out')
    print(f'{sum(len(rows) for *_, rows in files)} extracts, {sum(map(len, gone.values()))} out: {sum(map(len, quarter.values()))} with quarter tones, {sum(map(len, long.values()))} with a bar too long,', ', '.join(f'{n} {what} in {where}' for (what, where), n in sorted(kinds.items())))


def leads(paths, out):
    files = [(path, json.loads(lzma.open(path).read())) for path in paths]; met, gone = {}, collections.Counter()
    def tune(extract, minor):
        """What is struck when, a note held by a tie not again, and the chords."""
        notes, held, whole = [], False, 1920 * extract['time'][0] / extract['time'][1]
        for number, bar in enumerate(extract['bars']):
            at = number * whole
            for step, sign, kind, dots, inside, beside, tied in bar['n']:
                if step >= 0 and not held: notes.append((12 * (step // 7) + [0, 2, 4, 5, 7, 9, 11][step % 7] + sign, round(at, 3)))
                held = step >= 0 and bool(tied); at += 1920 / kind * (2 - .5 ** dots) * beside / inside if kind else whole
        low = min(key for key, _ in notes)
        return json.dumps([[(key - low, begin) for key, begin in notes], [bar['c'] for bar in extract['bars']], extract['time'], minor])
    order = sorted(((f, t) for f, (_, tunes) in enumerate(files) for t in range(len(tunes))), key=lambda x: (-len(files[x[0]][1][x[1]]['extracts']), x))
    for f, t in order:
        own = files[f][1][t]; stay = []
        for number, extract in enumerate(own['extracts'], 1):
            extract['number'] = extract.get('number', number); name = tune(extract, own['minor'])
            if name in met: gone[f, own['title'] if met[name] != (f, t) else ''] += 1; continue
            met[name] = f, t; stay.append(extract)
        own['extracts'] = stay
    for f, (path, tunes) in enumerate(files):
        left = [t for t in tunes if t['extracts']]
        for own in left:
            if [e['number'] for e in own['extracts']] == list(range(1, len(own['extracts']) + 1)):
                for e in own['extracts']: del e['number']
        with open(os.path.join(out, os.path.basename(path)), 'wb') as file: file.write(lzma.compress(json.dumps(left, ensure_ascii=False, separators=(',', ':')).encode(), preset=9))
        print(f'{os.path.basename(path)}: {sum(n for (g, _), n in gone.items() if g == f)} parts out, {sum(len(t["extracts"]) for t in left)} stay; tunes {len(tunes)}, out:', [t['title'] for t in tunes if not t['extracts']])
    print(sum(gone.values()), 'parts of tunes out;', sum(n for (_, title), n in gone.items() if title), 'of them in another tune:', sorted({title for _, title in gone if title}))


def pieces(path, out, drop):
    data = open(path, 'rb').read(); size, = struct.unpack('<I', data[4:8]); entries = json.loads(data[8:8 + size]); met, gone = {}, []
    blocks = {e['id']: data[e['offset']:e['offset'] + e['length']] for e in entries}
    for e in entries:
        if drop and re.fullmatch(drop, e['id']): gone.append((e, 'elsewhere in the app')); continue
        root = ET.fromstring(re.sub(r'<!DOCTYPE[^>]*>', '', lzma.decompress(blocks[e['id']]).decode())); own = bars(root); at, notes = 0, set()
        for bar, long, _ in own: notes |= {(key, round(at + begin, 3)) for key, begin in bar}; at += long
        name = form([notes]) if len(notes) > 7 else None; signs = sum(x.tag in SIGNS for x in root.iter())
        if name in met and name:
            other, more = met[name]
            if more >= signs: gone.append((e, other['title'])); continue
            gone.append((other, e['title']))
        met[name] = e, signs
    left = [e for e in entries if e['id'] not in {g['id'] for g, _ in gone}]; head = b''
    for _ in range(4):      # The offsets count from the beginning of the file.
        at = 8 + len(head)
        for e in left: e['offset'] = at; at += e['length']
        head = json.dumps(left, ensure_ascii=False, separators=(',', ':')).encode()
    assert 8 + len(head) == left[0]['offset']
    with open(os.path.join(out, os.path.basename(path)), 'wb') as file: file.write(b'PCS1' + struct.pack('<I', len(head)) + head + b''.join(blocks[e['id']] for e in left))
    print(f'{os.path.basename(path)}: {len(entries)} pieces, {len(gone)} out:'); [print('  ', e['title'], '=', other) for e, other in gone]


if __name__ == '__main__':
    began, (out, *paths) = time.time(), sys.argv[1:]; os.makedirs(out, exist_ok=True)
    assert all(os.path.realpath(os.path.dirname(p) or '.') != os.path.realpath(out) for p in paths), 'the files as given are not written over'
    kind = lambda end: [p for p in paths if p.endswith(end)]
    if kind('.scores'): scores(kind('.scores'), out)
    if kind('.leads'): leads(kind('.leads'), out)
    # DROP: ids of pieces that the app has elsewhere, as Hanon's numbers 21 to 30 in Technique.
    for path in kind('.pieces'): pieces(path, out, os.environ.get('DROP'))
    print(f'{time.time() - began:.0f} s')
