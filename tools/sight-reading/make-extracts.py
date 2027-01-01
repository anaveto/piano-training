"""make-extracts.py SOURCES.json LEVELS.pkl CHECK DATA OUT.scores [parts]: extracts of real pieces, as one file for the app, which engraves them in any key.

Needs scikit-learn and pandas (pip). SOURCES.json: a list of pieces, {path, id, title, composer, style, collection, kind,
source, licence}, `most` where harder extracts are not wanted, `least` where easier ones are not, and `sings` for a song: only extracts with singing, whose notes go along. `bars`: only extracts around these bars, {thing: a bar
from 0 for each time that it comes}, with one of the things twice, also with small notes, with a hand that has little to play, and on two lines; `had`: the extracts of the piece that are there, [first bar, bars] (tools/make-rhythm.py).
`original`: the MuseScore file
that `path` was made from, for the clefs that its export leaves out (clefs.py); `keyboard`: true for a collection of keyboard music, whose pieces are never
for two players; `written`: "piano", "arranged" or "hymn", or what else it is, where that is known; else the score says it (hands.py). Only what was written or set
for the piano goes in, and in what is no work for it no extract where the hands cross or have one key. LEVELS.pkl: the model for the level of an extract (levels.py). CHECK: check-extracts.swift, built; DATA: Verovio's
data. An extract goes in when it can be engraved on one line and read back note by note in all 15 keys; what is too wide in
one of them gets three or two bars. With `parts` (music for four voices, parts.py) also on three and on four staves.

The file, little-endian: "SRB3", UInt32 number of extracts, UInt32 offset of the names, UInt32 their length;
per extract 28 bytes: UInt16 piece, first bar, difficulties (bits, see DIFFICULTIES), place in the text of its piece;
UInt8 bars, minor, notes to a quarter x 20, beats, beat type, and the level x 25 in each of the 15 keys, from seven flats to seven sharps;
the texts of the pieces, each LZMA (xz): the extracts as MusicXML (Engraver.swift, Music), one a line;
the names as JSON, xz: a list of {id, title, composer, style, collection, kind, source, licence, written, offset, length}.
"""
import collections, json, lzma, os, pickle, struct, subprocess, sys, time
import xml.etree.ElementTree as ET
from multiprocessing import Pool
sys.path[:0] = [os.path.dirname(os.path.abspath(__file__))]
import extracts, features, hands, titles

DIFFICULTIES = ['ledger lines', 'leaps', 'chords', 'triplets', 'accidentals', 'off the beat', 'ornaments', 'octaves', 'two parts in one hand', 'change of clef']
# Beside the bits of these and of swing.py: the metre changes inside.
CHANGES = 1 << 15
MAJOR = (6.35, 2.23, 3.48, 2.33, 4.38, 4.09, 2.52, 5.19, 2.39, 3.66, 2.29, 2.88)     # Krumhansl and Kessler
MINOR = (6.33, 2.68, 3.52, 5.38, 2.60, 3.53, 2.54, 4.75, 3.98, 2.69, 3.34, 3.17)
checker = None


def check(text):
    """What the app's engraver says to it in all keys."""
    global checker
    if checker is None or checker.poll() is not None:
        checker = subprocess.Popen(sys.argv[3:5] + sys.argv[6:], stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True, bufsize=1)
    checker.stdin.write(text + '\n'); checker.stdin.flush()
    return checker.stdout.readline().strip() or 'the check broke off'


def sounding(root):
    """(key, start, end, staff, voice) of each note, in ticks."""
    out, start = [], 0
    for bar in root.find('part').findall('measure'):
        now = longest = last = 0
        for e in bar:
            if e.tag == 'note':
                length = int(e.findtext('duration') or 0); begin = last if e.find('chord') is not None else now
                if e.find('chord') is None: last, now = now, now + length
                if e.find('pitch') is not None and length: out.append((int(e.get('key')), start + begin, start + begin + length, int(e.findtext('staff') or 1) - 1, e.findtext('voice')))
            elif e.tag in ('backup', 'forward'): now += int(e.findtext('duration')) * (-1 if e.tag == 'backup' else 1)
            longest = max(longest, now)
        start += longest
    return out, start


def metres(root):
    """Those that are written, and those of the bars in which something is played."""
    written, played, now = set(), set(), None
    for bar in root.find('part').findall('measure'):
        time = bar.find('attributes/time')
        if time is not None: now = (time.findtext('beats'), time.findtext('beat-type'))
        written.add(now)
        if bar.find('note/pitch') is not None: played.add(now)
    return written, played


def is_minor(notes, sharps):
    """Of the two keys with this signature the one whose notes sound longer."""
    weight = [0] * 12
    for key, start, end, *_ in notes: weight[key % 12] += end - start
    tonic = 7 * sharps % 12
    fit = lambda profile, home: sum(w * profile[(i - home) % 12] for i, w in enumerate(weight)) / sum(x * x for x in profile) ** .5
    return fit(MINOR, (tonic + 9) % 12) > fit(MAJOR, tonic)


def difficulties(root, notes):
    hands = [collections.defaultdict(set), collections.defaultdict(set)]
    for key, start, _, staff, _ in notes: hands[staff][start].add(key)
    beat = 4 * extracts.QUARTER // int(root.findtext('.//time/beat-type'))
    jumps = [min(abs(a - b) for a in hand[x] for b in hand[y]) for hand in hands for x, y in zip(sorted(hand), sorted(hand)[1:])]
    onsets = set(hands[0]) | set(hands[1]); voices = collections.defaultdict(set)
    for _, start, _, staff, voice in notes: voices[staff, voice].add(start)
    many = [sum(1 for (s, _), v in voices.items() if s == staff and len(v) > 2) > 1 for staff in (0, 1)]
    flags = [sum(k > 83 or k < 40 for hand in hands for ks in hand.values() for k in ks) >= 3, sum(j > 12 for j in jumps) >= 2,
             any(len(ks) > 2 for hand in hands for ks in hand.values()), any(n.findtext('time-modification/actual-notes') in ('3', '6') for n in root.iter('note')),
             sum(1 for _ in root.iter('accidental')) >= 4, sum(x % beat != 0 and x - x % beat not in onsets for x in onsets) >= 2,
             any(n.find('grace') is not None or n.find('notations/ornaments') is not None for n in root.iter('note')),
             sum(max(ks) - min(ks) == 12 for hand in hands for ks in hand.values()) >= 3, any(many), len(root.findall('.//measure/attributes/clef')) > 2]
    return sum(1 << i for i, flag in enumerate(flags) if flag)


def about(piece):
    """Title and composer, by which music for two players is known; nothing for a collection of keyboard music."""
    return None if piece.get('keyboard') or 'parts' in sys.argv else f"{piece['title']} {piece['composer']}"


def one(job):
    """All extracts of one piece."""
    index, piece = job; out, why, places = [], collections.Counter(), []
    try:
        score = extracts.Score(piece['path'], piece.get('sings', False), 'parts' in sys.argv, piece.get('original'), about(piece), piece)
        windows = score.around(piece['bars'], piece.get('had', ())) if 'bars' in piece else [(a, b, 4) for a, b in score.windows()]
    except extracts.Unfit as e: return index, out, collections.Counter({'piece left out: ' + str(e): 1})
    except Exception as e: return index, out, collections.Counter({f'piece not read: {type(e).__name__} {str(e)[:40]}': 1})
    stack, taken = windows[::-1], []
    while stack:
        a, b, bars = stack.pop()
        if any(x < b and a < y for x, y in taken): continue
        try:
            root = score.cut(a, b, 'bars' in piece)
            if piece.get('sings') and len((root.get('sung') or '').split()) < 3: raise extracts.Unfit('no singing')
            places.append(hands.meeting(root)); apart = hands.apart(root, score.written, piece['source'])
            if apart: raise extracts.Unfit(apart)
            shown, played = metres(root)
            if len(shown) > 1 and len(played) < 2: raise extracts.Unfit('the metre changes only where nothing is played')
            keys = [extracts.in_key(root, sharps) for sharps in range(-7, 8)]
            written = [features.feats(features.bars(k)) for k in keys]
            if None in written: raise extracts.Unfit('few notes')
        except extracts.Unfit as e: why[str(e)[:60]] += 1; continue
        except Exception as e: why['fault ' + type(e).__name__ + ' ' + str(e)[:50]] += 1; continue
        text = ET.tostring(root, encoding='unicode'); answer = check(text)
        if answer == 'lines' and 'bars' in piece: why['on two lines'] += 1; answer = 'ok'
        if answer in ('wide', 'lines'):
            full = score.bar(a)['full']; why['too wide'] += 1
            # Around chosen bars the shorter ones stand in the list.
            if 'bars' in piece: continue
            # Three bars where they fit on the line, else two and two.
            if bars == 4: stack.append((a, a + 3 * full, 3))
            elif bars == 3: stack += [(a + 2 * full, a + 4 * full, 2), (a, a + 2 * full, 2)]
            continue
        if answer != 'ok': why[answer[:60]] += 1; continue
        notes, total = sounding(root); sharps = int(root.findtext('.//key/fifths')); low = min(n[0] for n in notes)
        first = next(i for i, bar in enumerate(score.bars) if bar['start'] >= a); taken.append((a, b))
        out.append(dict(text=text, written=score.written, features=written, minor=is_minor(notes, sharps), bar=score.number(first), bars=bars,
                        flags=difficulties(root, notes) | CHANGES * (len(metres(root)[0]) > 1),
                        density=len(notes) * extracts.QUARTER / total, metre=(int(root.findtext('.//time/beats')), int(root.findtext('.//time/beat-type'))),
                        same=tuple(sorted((k - low, x, y) for k, x, y, *_ in notes))))
        why['good'] += 1
    if score.written != 'piano' and hands.for_two(places): return index, [], collections.Counter({'piece left out: both hands in one place': 1})
    return index, out, why


if __name__ == '__main__':
    sources, model, _, _, target = sys.argv[1:6]
    began, pieces = time.time(), json.load(open(sources)); model = pickle.load(open(model, 'rb'))
    why, seen, rows, done = collections.Counter(), set(), [], 0
    with Pool(int(os.environ.get('JOBS', 8))) as pool:
        for index, found, reasons in pool.imap_unordered(one, list(enumerate(pieces)), chunksize=1):
            why += reasons
            for x in found: rows.append((index, x))
            done += 1
            if done % 50 == 0: print(f'{done} of {len(pieces)} pieces, {len(rows)} extracts, {time.time() - began:.0f} s', file=sys.stderr, flush=True)
    rows.sort(key=lambda r: r[0]); kept = []
    for index, x in rows:
        # The same bars again, in whichever key.
        if x['same'] in seen: why['the same again'] += 1; continue
        seen.add(x['same']); kept.append((index, x))
    levels = model.level([f for _, x in kept for f in x['features']]).reshape(len(kept), 15)
    # `most`, `least`: the levels that are wanted of a piece, in its own key.
    home = [int(next(ET.fromstring(x['text']).iter('fifths')).text) + 7 for _, x in kept]
    good = [i for i, (index, _) in enumerate(kept) if pieces[index].get('least', 0) < levels[i][home[i]] <= pieces[index].get('most', 99)]
    why['harder or easier than wanted'] = len(kept) - len(good); kept, levels, home = [kept[i] for i in good], levels[good], [home[i] for i in good]
    texts, table, said = collections.defaultdict(list), [], {index: x['written'] for index, x in kept}
    for (index, x), level in zip(kept, levels):
        table.append((index, x, level, len(texts[index]))); texts[index].append(x['text'])
    names, body, used = [], [], {}; offset = 16 + 28 * len(kept)
    for index in sorted(texts):
        block = lzma.compress('\n'.join(texts[index]).encode(), preset=6); used[index] = len(names)
        names.append({**{k: v for k, v in pieces[index].items() if k not in ('path', 'most', 'sings', 'bars', 'had', 'original', 'keyboard')}, 'title': titles.clean(pieces[index]['title'], pieces[index]['composer']), 'composer': titles.by(pieces[index]['composer']), 'written': said[index], 'offset': offset, 'length': len(block)}); body.append(block); offset += len(block)
    end = lzma.compress(json.dumps(names, ensure_ascii=False).encode(), preset=6)
    with open(target, 'wb') as f:
        f.write(b'SRB3' + struct.pack('<III', len(kept), offset, len(end)))
        for index, x, level, place in table:
            f.write(struct.pack('<HHHH5B15B', used[index], x['bar'], x['flags'], place, x['bars'], x['minor'], min(255, round(20 * x['density'])), *x['metre'],
                                *(round(25 * min(10, max(.5, l))) for l in level)))
        f.write(b''.join(body) + end)
    print(f'{len(kept)} extracts of {len(names)} pieces, {(offset + len(end)) / 1e6:.1f} MB, {time.time() - began:.0f} s')
    print(dict(why.most_common()))
    count = collections.Counter((pieces[i]['style'], min(10, max(1, round(l[h])))) for (i, _), l, h in zip(kept, levels, home))
    for style in dict.fromkeys(p['style'] for p in pieces): print(f'{style:14}', [count[style, n] for n in range(1, 11)])
    flags = collections.Counter(name for _, x in kept for i, name in enumerate(DIFFICULTIES) if x['flags'] >> i & 1); print(dict(flags))
