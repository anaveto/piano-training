"""check-bank.py BOOK BANKS: reads the finished files back and compares them with the book.

Drawing: the pitch of every note is worked out from the picture alone (height on the staff, signature, accidentals since the
bar line) and has to be the key the app waits for. Music: every record has to be its exercise moved by one interval."""
import collections, glob, json, os, re, struct, sys
import xml.etree.ElementTree as ET

LETTERS = [0, 2, 4, 5, 7, 9, 11]
SIGNS = {0x260: -1, 0x261: 0, 0x262: 1, 0x263: 2, 0x264: -2}
ORDER = [3, 0, 4, 1, 5, 2, 6]          # F C G D A E B, counted from C
HEADS = {0x0A2: 192, 0x0A3: 96, 0x0A4: 48}
STEP = dict(C=0, D=1, E=2, F=3, G=4, A=5, B=6)


def read(path):
    data = open(path, 'rb').read()
    assert data[:4] == b'SRB2'
    count, width = struct.unpack_from('<II', data, 4)
    index = [struct.unpack_from('<HHI', data, 12 + 8 * i) for i in range(count)] + [(0, 0, len(data))]
    for (exercise, key, at), (_, _, end) in zip(index, index[1:]):
        values = iter(struct.unpack(f'<{(end - at) // 2}h', data[at:end]))
        take = lambda n: [next(values) for _ in range(n)]
        beats, unit, upbeat, ticks, lines, notes = take(6)
        record = dict(exercise=exercise, key=key, beats=beats, unit=unit, upbeat=upbeat, ticks=ticks, width=width, notes=[take(6) for _ in range(notes)], lines=[])
        for _ in range(lines):
            start, stop, height, a, b, *counts = take(9)
            line = dict(start=start, end=stop, height=height, staves=(a, b), columns=[take(2) for _ in range(counts[0])], glyphs=[take(4) for _ in range(counts[1])],
                        strokes=[take(6) for _ in range(counts[2])], shapes=[])
            for _ in range(counts[3]):
                owner, curve, points = take(3); line['shapes'].append((owner, curve, take(2 * points)))
            record['lines'].append(line)
        assert next(values, None) is None
        yield record


def drawn_keys(r):
    """{note: key} as a reader of the picture would play it; also checks signature, note values and room."""
    out = {}
    sharps = r['key'] % 15 - 7
    signature = {l: 0 for l in range(7)}
    for l in (ORDER[:sharps] if sharps > 0 else ORDER[7 + sharps:] if sharps < 0 else []): signature[l] = 1 if sharps > 0 else -1
    for line in r['lines']:
        space = 180
        def place(y):
            staff = 0 if y < (line['staves'][0] + 4 * space + line['staves'][1]) / 2 else 1
            steps = (y - line['staves'][staff]) / (space / 2)
            assert steps == int(steps), y
            return staff, (38 if staff == 0 else 26) - int(steps)
        border = (line['staves'][0] + 4 * space + line['staves'][1]) / 2
        for low, high in ((0, border), (border, 1e9)):
            drawn = [g for g in line['glyphs'] if g[0] == -1 and g[1] in SIGNS and low <= g[3] < high]
            assert sorted(place(g[3])[1] % 7 for g in drawn) == sorted(l for l in signature if signature[l]), 'signature'
            assert all(SIGNS[g[1]] == signature[place(g[3])[1] % 7] for g in drawn)
        bars = sorted(s[1] for s in line['strokes'] if s[0] == -1 and s[1] == s[3] and s[1] > line['columns'][0][1] and abs(s[4] - s[2]) > 5 * space)
        heads = [g for g in line['glyphs'] if g[0] >= 0 and g[1] in HEADS]
        signs = {g[0]: g for g in line['glyphs'] if g[0] >= 0 and g[1] in SIGNS}
        state = {}
        for owner, code, x, y in sorted(heads, key=lambda g: (r['notes'][g[0]][1], g[2])):
            assert 0 < y < line['height'] and 0 < x < r['width'], 'outside'
            bar = sum(b < x for b in bars)
            staff = r['notes'][owner][3]
            step = (38 if staff == 0 else 26) - (y - line['staves'][staff]) // 90
            if owner in signs:
                assert signs[owner][3] == y and signs[owner][2] < x
                state[bar, staff, step] = SIGNS[signs[owner][1]]
            tied = r['notes'][owner][1] == r['notes'][owner][2]
            alter = state.get((bar, staff, step), signature[step % 7])
            if tied and (bar, staff, step) not in state: alter = None      # carried over the bar line by the tie
            out[owner] = None if alter is None else (step // 7 + 1) * 12 + LETTERS[step % 7] + alter
    return out


def book(path):
    root = ET.parse(path).getroot(); out = []; start = 0; division = 1; tied = {}
    for bar in root.find('part').findall('measure'):
        division = int(bar.findtext('attributes/divisions') or division); now = longest = 0
        for e in bar:
            if e.tag in ('note', 'forward', 'backup'): length = int(e.findtext('duration')) * 48 // division
            if e.tag == 'note':
                key, voice = 0, (e.findtext('staff'), e.findtext('voice'))
                if e.find('pitch') is not None:
                    key = LETTERS[STEP[e.findtext('pitch/step')]] + int(e.findtext('pitch/alter') or 0) + 12 * (int(e.findtext('pitch/octave')) + 1)
                types = {t.get('type') for t in e.findall('tie')}
                if 'stop' in types: out[tied[voice, key]][2] += length
                else: out.append([key, start + now, start + now + length, int(voice[0]) - 1, int(voice[1])]); tied[voice, key] = len(out) - 1
                now += length
            elif e.tag == 'backup': now -= length
            elif e.tag == 'forward': now += length
            longest = max(longest, now)
        start += longest
    return sorted(out), start


total = collections.Counter(); widest = 0
for path in sorted(glob.glob(sys.argv[2] + '/*.bank'), key=lambda p: int(re.findall(r'\d+', p)[-1])):
    grade = int(re.findall(r'\d+', os.path.basename(path))[0]); source = {}; bad = collections.Counter(); records = 0; keys = collections.defaultdict(set)
    for r in read(path):
        records += 1; name = f"{grade}-{r['exercise']}"; keys[r['exercise']].add(r['key'])
        try:
            drawn = drawn_keys(r)
            expected = {i: n[0] for i, n in enumerate(r['notes']) if n[0]}
            assert drawn.keys() == expected.keys(), 'heads'
            wrong = [(i, drawn[i], expected[i]) for i in expected if drawn[i] not in (None, expected[i])]
            assert not wrong, wrong[:3]
            if name not in source: source[name] = book(f'{sys.argv[1]}/{name}.musicxml')
            notes, length = source[name]
            mine = sorted(n[:5] for n in r['notes'] if n[1] < n[2])
            shift = min(n[0] for n in mine if n[0]) - min(n[0] for n in notes if n[0])
            assert length == r['ticks'] and sorted([k + shift if k else 0, *rest] for k, *rest in notes) == mine, 'music'
            assert abs(shift) <= 7 and 21 <= min(expected.values()) and max(expected.values()) <= 108
            letter, sign, mode = re.match(r'([A-G])(?:-(flat|sharp))? (major|minor)', json.load(open(f'{sys.argv[1]}/{name}.json'))['title']).groups()
            tonic = LETTERS[STEP[letter]] + {'flat': -1, 'sharp': 1, None: 0}[sign]
            sharps = r['key'] % 15 - 7
            assert (tonic + shift) % 12 == (7 * sharps + (9 if r['key'] >= 15 else 0)) % 12 and (mode == 'minor') == (r['key'] >= 15), 'key'
            total['legato'] += sum(n[5] == 1 for n in r['notes']); total['staccato'] += sum(n[5] == 2 for n in r['notes'])
            total['notes'] += len(expected); total['signs'] += sum(g[1] in SIGNS for l in r['lines'] for g in l['glyphs'] if g[0] >= 0)
        except AssertionError as error: bad[str(error)[:60]] += 1; bad_name = name
    full = all(len(k) == 15 for k in keys.values())
    print(f'grade {grade}: {records} records of {len(keys)} exercises, each in 15 keys: {full}; wrong: {sum(bad.values())}', dict(bad.most_common(4)) if bad else '')
print(dict(total))
