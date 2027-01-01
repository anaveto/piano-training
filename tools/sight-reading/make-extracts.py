"""make-extracts.py SOURCES.json LEVELS.pkl CHECK DATA OUT.scores [parts]: extracts of real pieces, as one file for the app, which engraves them in any key.

Needs scikit-learn and pandas (pip). SOURCES.json: a list of pieces, {path, id, title, composer, style, collection, kind,
source, licence}, `most` where harder extracts are not wanted, `least` where easier ones are not, `sings` for a song or an opera: the singers' notes go along, `tune`: the piano has the singers' tune, too; it goes into the file.
`piano`: of several pianos the number of the one that is taken, from 0; `shared`: four voices, which the hands share as they can; `free`: music without a metre, as chant. `bars`: only extracts around these bars, {thing: a bar
from 0 for each time that it comes}, with one of the things twice; `had`: the extracts of the piece that are there, [first bar, bars] (tools/make-rhythm.py). `original`: the MuseScore file that `path` was made from, for the clefs that its export leaves out (clefs.py); `keyboard`: true for a collection of keyboard music, whose pieces are never for two players;
`written`: "piano", "arranged" or "hymn", or what else it is, where that is known; else the score says it (hands.py). Only what was written or set for the piano goes in, and in what
is no work for it no extract where the hands cross or have one key. LEVELS.pkl: the model for the level of an extract (levels.py). CHECK: check-extracts.swift, built; DATA: Verovio's
data. An extract has four bars. It goes in when it can be engraved on one line or two and read back note by note in all 15 keys. With `parts` (music for four voices,
parts.py) also on three and on four staves, there with three or two bars where it is too wide.

In the environment: OLD, a file made before, whose extracts of four bars stay as they are, and shorter ones where no new one has their bars; the new ones come between them.
DONE, a file for what is made, piece by piece: after a break the work goes on there. JOBS: how many processes.

The file, little-endian: "SRB4", UInt32 number of extracts, UInt32 offset of the names, UInt32 their length;
per extract 28 bytes: UInt16 piece, first bar, difficulties (bits, see DIFFICULTIES), place in the text of its piece;
UInt8 bars, minor (bit 0) and the widest chord of one hand in half steps (the other bits), notes to a quarter x 20, beats, beat type (0 for music without a metre), and the level x 25 in each of the 15 keys, from seven flats to seven sharps;
the texts of the pieces, each LZMA (xz): the extracts as MusicXML (Engraver.swift, Music), one a line;
the names as JSON, xz: a list of {id, title, composer, style, collection, kind, source, licence, written, offset, length}.
"""
import base64, collections, json, lzma, os, pickle, struct, subprocess, sys, time
import xml.etree.ElementTree as ET
from multiprocessing import Pool
sys.path[:0] = [os.path.dirname(os.path.abspath(__file__))]
import extracts, features, hands, titles

DIFFICULTIES = ['ledger lines', 'leaps', 'chords', 'triplets', 'accidentals', 'off the beat', 'ornaments', 'octaves', 'two parts in one hand', 'change of clef']
# Beside the bits of these, of the app (three staves) and of swing.py: the metre changes inside.
THREE, CHANGES = 1 << 10, 1 << 15
MAJOR = (6.35, 2.23, 3.48, 2.33, 4.38, 4.09, 2.52, 5.19, 2.39, 3.66, 2.29, 2.88)     # Krumhansl and Kessler
MINOR = (6.33, 2.68, 3.52, 5.38, 2.60, 3.53, 2.54, 4.75, 3.98, 2.69, 3.34, 3.17)
checker, met = None, set()


def check(text):
    """What the app's engraver says to it in all keys."""
    global checker
    if checker is None or checker.poll() is not None:
        checker = subprocess.Popen(sys.argv[3:5] + sys.argv[6:], stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True, bufsize=1)
    checker.stdin.write(text + '\n'); checker.stdin.flush()
    return checker.stdout.readline().strip() or 'the check broke off'


def sounding(root):
    """(key, start, end, staff, voice) of each note, in ticks; the length of all, and of the upbeat."""
    out, start, upbeat = [], 0, None
    for bar in root.find('part').findall('measure'):
        now = longest = last = 0
        for e in bar:
            if e.tag == 'note':
                length = int(e.findtext('duration') or 0); begin = last if e.find('chord') is not None else now
                if e.find('chord') is None: last, now = now, now + length
                if e.find('pitch') is not None and length and e.find('cue') is None: out.append((int(e.get('key')), start + begin, start + begin + length, int(e.findtext('staff') or 1) - 1, e.findtext('voice')))
            elif e.tag in ('backup', 'forward'): now += int(e.findtext('duration')) * (-1 if e.tag == 'backup' else 1)
            longest = max(longest, now)
        if upbeat is None: upbeat = longest if bar.get('implicit') == 'yes' else 0
        start += longest
    return out, start, upbeat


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
    hands = [collections.defaultdict(set) for _ in range(int(root.findtext('.//staves')))]
    for key, start, _, staff, _ in notes: hands[staff][start].add(key)
    beat = 4 * extracts.QUARTER // int(root.findtext('.//time/beat-type'))
    jumps = [min(abs(a - b) for a in hand[x] for b in hand[y]) for hand in hands for x, y in zip(sorted(hand), sorted(hand)[1:])]
    onsets = set(hands[0]) | set(hands[1]); voices = collections.defaultdict(set)
    for _, start, _, staff, voice in notes: voices[staff, voice].add(start)
    many = [sum(1 for (s, _), v in voices.items() if s == staff and len(v) > 2) > 1 for staff in range(len(hands))]
    flags = [sum(k > 83 or k < 40 for hand in hands for ks in hand.values() for k in ks) >= 3, sum(j > 12 for j in jumps) >= 2,
             any(len(ks) > 2 for hand in hands for ks in hand.values()), any(n.findtext('time-modification/actual-notes') in ('3', '6') for n in root.iter('note')),
             sum(1 for _ in root.iter('accidental')) >= 4, sum(x % beat != 0 and x - x % beat not in onsets for x in onsets) >= 2,
             any(n.find('grace') is not None or n.find('notations/ornaments') is not None for n in root.iter('note')),
             sum(max(ks) - min(ks) == 12 for hand in hands for ks in hand.values()) >= 3, any(many), len(root.findall('.//measure/attributes/clef')) > len(hands)]
    return sum(1 << i for i, flag in enumerate(flags) if flag)


def alike(notes):
    """The same for the same keys at the same beats, whatever the key."""
    low = min(n[0] for n in notes); return hash(tuple(sorted({(n[0] - low, n[1]) for n in notes})))


def rows(path):
    """A file of extracts: {piece: [(row, text)]} and the names of the pieces."""
    data = open(path, 'rb').read(); count, end, length = struct.unpack('<III', data[4:16]); names = json.loads(lzma.decompress(data[end:end + length])); out = collections.defaultdict(list)
    texts = [lzma.decompress(data[w['offset']:w['offset'] + w['length']]).decode().split('\n') for w in names]
    for i in range(count): row = data[16 + 28 * i:44 + 28 * i]; work, *_, line = struct.unpack('<HHHH', row[:8]); out[names[work]['id']].append((row, texts[work][line]))
    return out, {w['id']: w for w in names}


def is_shared(piece): return 'parts' in sys.argv or piece.get('shared', False)


def place(score, number, root):
    """From where to where an extract of the piece goes: by the number of its first bar and by its notes."""
    notes, long, upbeat = sounding(root); have = {(n[0], n[1]) for n in notes}; best = 0, None
    for i, bar in enumerate(score.bars):
        if score.number(i) != number: continue
        for a in {bar['start'] - upbeat, bar['start']}:
            inside = score.items[extracts.bisect.bisect_left(score.starting, a):extracts.bisect.bisect_left(score.starting, a + long)]
            here = {(extracts.midi(n), x.start - a) for x in inside if x.sounds and not x.grace for n in x.notes}
            best = max(best, (len(here & have) / max(1, len(have)), (a, a + long)), key=lambda x: x[0])
    return best[1] if best[0] > .9 else None


def about(piece):
    """Title and composer, by which music for two players is known; nothing for a collection of keyboard music and for four voices."""
    return None if piece.get('keyboard') or is_shared(piece) else f"{piece['title']} {piece['composer']}"


def one(job):
    """All extracts of one piece."""
    index, piece, old = job; out, why, places = [], collections.Counter(), []
    before = [(row, ET.fromstring(text)) for row, text in old]
    for _, root in before: met.add(alike(sounding(root)[0]))
    try:
        score = extracts.Score(piece['path'], piece.get('sings', False), piece.get('piano'), piece.get('original'), about(piece), is_shared(piece), piece)
        there = [(row[8], place(score, struct.unpack('<H', row[2:4])[0], root)) for row, root in before]; short = [at for bars, at in there if at and bars < 4]
        windows = score.around(piece['bars'], piece.get('had', ())) if 'bars' in piece else [(a, b, 4) for a, b in score.windows(4, [at for bars, at in there if at and bars == 4], [a for a, _ in short])]
    except extracts.Unfit as e: return index, out, collections.Counter({'piece left out: ' + str(e): 1})
    except Exception as e: return index, out, collections.Counter({f'piece not read: {type(e).__name__} {str(e)[:40]}': 1})
    stack, taken = windows[::-1], []
    while stack:
        a, b, bars = stack.pop()
        if any(x < b and a < y for x, y in taken): continue
        try:
            root = score.cut(a, b); notes, total, _ = sounding(root)
            if len(notes) < 4: raise extracts.Unfit('few notes')
            places.append(hands.meeting(root)); apart = hands.apart(root, score.written, piece['source'])
            if apart: raise extracts.Unfit(apart)
            shown, played = metres(root)
            if len(shown) > 1 and len(played) < 2: raise extracts.Unfit('the metre changes only where nothing is played')
            # The same bars again, in whichever key: not engraved a second time.
            same = alike(notes)
            if same in met: raise extracts.Unfit('the same again')
            keys = [extracts.in_key(root, sharps) for sharps in range(-7, 8)]
            written = [features.feats(features.bars(k)) for k in keys]
            if None in written: raise extracts.Unfit('few notes')
        except extracts.Unfit as e: why[str(e)[:60]] += 1; continue
        except Exception as e: why['fault ' + type(e).__name__ + ' ' + str(e)[:50]] += 1; continue
        text = ET.tostring(root, encoding='unicode'); answer = check(text)
        if answer == 'lines': why['on two lines'] += 1; answer = 'ok'
        if answer == 'wide' and 'bars' not in piece:
            inside = score.inside(a, b); why['too wide'] += 1
            if bars == 4: stack.append((a, b - inside[3]['full'], 3))
            elif bars == 3: stack.append((a, b - inside[2]['full'], 2))
            continue
        if answer != 'ok': why[answer[:60]] += 1; continue
        sharps = int(root.findtext('.//key/fifths')); met.add(same)
        first = next(i for i, bar in enumerate(score.bars) if bar['start'] >= a); taken.append((a, b))
        out.append(dict(text=text, written=score.written, features=written, minor=is_minor(notes, sharps), reach=extracts.reach(root, shared=is_shared(piece)), bar=score.number(first), bars=bars, flags=difficulties(root, notes) | THREE * ('hands' in root.attrib) | CHANGES * (len(metres(root)[0]) > 1),
                        density=len(notes) * extracts.QUARTER / total, metre=(int(root.findtext('.//time/beats')), 0 if piece.get('free') else int(root.findtext('.//time/beat-type'))), home=sharps + 7,
                        covers=[i for i, (bars_, at) in enumerate(there) if bars_ < bars and at and a <= at[0] and at[1] <= b]))
        why['good'] += 1
    if score.written != 'piano' and hands.for_two(places): return index, [], collections.Counter({'piece left out: both hands in one place': 1})
    return index, out, why


if __name__ == '__main__':
    sources, model, _, _, target = sys.argv[1:6]
    began, pieces = time.time(), json.load(open(sources)); model = pickle.load(open(model, 'rb')); old, known = rows(os.environ['OLD']) if os.environ.get('OLD') else ({}, {})
    why, found, done = collections.Counter(), {}, os.environ.get('DONE')
    if done and os.path.exists(done):
        for line in open(done, 'rb').read().split(b'\n')[:-1]:
            index, own, reasons = pickle.loads(base64.b64decode(line)); found[index] = own; why += reasons
        print(len(found), 'pieces are done', file=sys.stderr, flush=True)
    keep = open(done, 'ab') if done else None; jobs = [(i, p, old.get(p['id'], [])) for i, p in enumerate(pieces) if i not in found]
    with Pool(int(os.environ.get('JOBS', 8))) as pool:
        for number, (index, own, reasons) in enumerate(pool.imap_unordered(one, jobs, chunksize=1), 1):
            found[index] = own; why += reasons
            if keep: keep.write(base64.b64encode(pickle.dumps((index, own, reasons))) + b'\n'); keep.flush()
            if number % 50 == 0: print(f'{len(found)} of {len(pieces)} pieces, {sum(map(len, found.values()))} new extracts, {time.time() - began:.0f} s', file=sys.stderr, flush=True)
    new = [(index, x) for index in sorted(found) for x in found[index]]
    levels = model.level([f for _, x in new for f in x['features']]).reshape(len(new), 15) if new else []
    # `most`, `least`: the levels that are wanted of a piece, in its own key.
    good = [i for i, (index, x) in enumerate(new) if pieces[index].get('least', 0) < levels[i][x['home']] <= pieces[index].get('most', 99)]
    why['harder or easier than wanted'] = len(new) - len(good); made, said = collections.defaultdict(list), {index: x['written'] for index, x in new}
    for i in good:
        index, x = new[i]
        made[index].append((struct.pack('<HHHH5B15B', 0, x['bar'], x['flags'], 0, x['bars'], x['minor'] | min(127, x['reach']) << 1, min(255, round(20 * x['density'])), *x['metre'], *(round(25 * min(10, max(.5, l))) for l in levels[i])), x['text'], x['covers'], x['home']))
    names, blocks, table, count, flags, stay = [], [], [], collections.Counter(), collections.Counter(), 0
    for index, piece in enumerate(pieces):
        covered = {i for *_, covers, _ in made[index] for i in covers}; mine = []
        for i, (row, text) in enumerate(old.get(piece['id'], [])):
            if i in covered: why['shorter, inside a new one'] += 1; continue
            root = ET.fromstring(text); mine.append((row[:9] + bytes([row[9] & 1 | min(127, extracts.reach(root, shared=is_shared(piece))) << 1]) + row[10:], text, None, int(root.findtext('.//key/fifths')) + 7)); stay += 1
        mine += made[index]
        if not mine: continue
        for line, (row, _, _, home) in enumerate(mine):
            table.append(struct.pack('<H', len(names)) + row[2:6] + struct.pack('<H', line) + row[8:])
            count[piece['style'], min(10, max(1, round(row[13 + home] / 25)))] += 1; flags.update(name for i, name in enumerate(DIFFICULTIES) if struct.unpack('<H', row[4:6])[0] >> i & 1)
        blocks.append(lzma.compress('\n'.join(text for _, text, *_ in mine).encode(), preset=6))
        names.append(known.get(piece['id']) or {**{k: v for k, v in piece.items() if k not in ('path', 'most', 'least', 'sings', 'piano', 'shared', 'free', 'bars', 'had', 'original', 'keyboard')}, 'title': titles.clean(piece['title'], piece['composer']), 'composer': titles.by(piece['composer']), 'written': said[index]})
    offset = 16 + 28 * len(table)
    for name, block in zip(names, blocks): name['offset'], name['length'] = offset, len(block); offset += len(block)
    end = lzma.compress(json.dumps(names, ensure_ascii=False).encode(), preset=6)
    with open(target, 'wb') as f: f.write(b'SRB4' + struct.pack('<III', len(table), offset, len(end)) + b''.join(table) + b''.join(blocks) + end)
    print(f'{len(table)} extracts of {len(names)} pieces, {stay} of them as before, {(offset + len(end)) / 1e6:.1f} MB, {time.time() - began:.0f} s')
    print(dict(why.most_common()))
    for style in dict.fromkeys(p['style'] for p in pieces): print(f'{style:14}', [count[style, n] for n in range(1, 11)])
    print(dict(flags))
