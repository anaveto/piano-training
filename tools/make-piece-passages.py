#!/usr/bin/env python3
"""Passages of whole pieces for Theory: changes to far keys over 8 to 16 bars, chains of chords, patterns that come again higher or lower, scales of whole passages, new harmony,
the second voice of fugues, inventions and canons, and the long forms: sonata, dance, rondo, variations.
  make-piece-passages.py COUNTS PIECES.json.xz MATCH.json LABELS.json... OUT.passages [--counts USE.json]
COUNTS is the folder with harmony.py and match.py; PIECES from read-pieces.py; LABELS: what the experts of the Digital and Cognitive Musicology Lab (CC BY-NC-SA 4.0) say of 693 movements;
MATCH: which score of the app each of them is, and which of its bars. USE.json: in how many of 1,000 pieces each thing is, for count-theory.py.
The file: JSON, LZMA, {"move": [...], "chain": [...], "pattern": [...], "modal": [...], "modern": [...], "subject": [...], "long": [...]}, each entry [shelf/score#bars+bars, level, minor, from, to, more, ...]:
two parts, as "0-4+88-96", stand one under the other. The level goes by the notes in a quarter; from and to in ticks of the passage."""
import sys, os, json, lzma, collections, random, re, importlib.util
C = sys.argv[1]; sys.path.insert(0, C)
from harmony import R
from match import chord as tones, inside, note
spec = importlib.util.spec_from_file_location('theory', os.path.join(os.path.dirname(os.path.abspath(__file__)), 'make-theory.py')); theory = importlib.util.module_from_spec(spec); spec.loader.exec_module(theory)
args = sys.argv[2:]; use = args.pop(args.index('--counts') + 1) if '--counts' in args else None; args = [a for a in args if a != '--counts']
P = {p['id']: p for p in json.loads(lzma.open(args[0]).read())}; MATCH = json.load(open(args[1])); L = {}
for f in args[2:-1]: L.update(json.load(open(f)))
out, found = collections.defaultdict(list), collections.defaultdict(set)
MAJOR = {0, 2, 4, 5, 7, 9, 11}; MODES = dict(major=(0, 2, 4, 5, 7, 9, 11), minor=(0, 2, 3, 5, 7, 8, 10), harmonic=(0, 2, 3, 5, 7, 8, 11), dorian=(0, 2, 3, 5, 7, 9, 10), mixolydian=(0, 2, 4, 5, 7, 9, 10), lydian=(0, 2, 4, 6, 7, 9, 11), phrygian=(0, 1, 3, 5, 7, 8, 10))
def whole(bar): return bar['time'][0] * 1920 // bar['time'][1]
def even(p, a, b, most=1): return 0 <= a < b <= len(p['bars']) and all(x['ticks'] == whole(x) for x in p['bars'][max(a, 1):b]) and len({x['sharps'] for x in p['bars'][a:b]}) <= most
def level(p, *parts):
    bars = [x for a, b in parts for x in p['bars'][a:b]]; notes = sum(len(x['notes']) for x in bars); own = sum((n[2] - 7 * x['sharps']) % 12 not in MAJOR for x in bars for n in x['notes'])
    return round(min(10, 1 + .9 * notes / max(1, sum(x['ticks'] for x in bars) / 480) + 6 * own / max(1, notes)), 1)
def name(p, *parts): return p['id'] + '#' + '+'.join(f'{a}-{b}' for a, b in parts)
def ticks(p, a, b): return sum(x['ticks'] for x in p['bars'][a:b])
def put(kind, group, p, parts, minor, start, end, *more):
    found[f'{kind}:{group}'].add(p['id']); out[kind].append([name(p, *parts), level(p, *parts), int(minor), start, end, *more])
def tonic(bar): return (7 * bar['sharps']) % 12
def alike(p, a, q, b, count, up=0):
    """How much of these bars is the same music, moved by so many half steps."""
    if a + count > len(p['bars']) or b + count > len(q['bars']): return 0
    one = {(k, n[0], (n[2] + up) % 12) for k in range(count) for n in p['bars'][a + k]['notes']}; two = {(k, n[0], n[2] % 12) for k in range(count) for n in q['bars'][b + k]['notes']}
    return len(one & two) / max(1, len(one), len(two))
def first(p):
    """The first whole bar."""
    return next((i for i, x in enumerate(p['bars'][:3]) if x['ticks'] == whole(x) and x['notes']), 0)
def theme_again(p, size=4, least=.75, after=0):
    a = first(p); return [b for b in range(max(a + size, after), len(p['bars']) - size) if alike(p, a, p, b, size) >= least]
def runs(rows): return [b for i, b in enumerate(rows) if i == 0 or b > rows[i - 1] + 3]

# What the experts say, bar by bar of the app's score: tick, key, chord.
def labelled():
    for own, m in MATCH.items():
        p = P[m['id']]; bars = {int(k): v for k, v in m['bars'].items()}; home = local = None; rows = []
        for i, tick, s in L[own]:
            r = R.match(s.strip().lstrip('.'))
            if not r: continue
            if r['g']: home = r['g']; local = r['l']
            elif r['l']: local = r['l']
            if i in bars and home: rows.append((bars[i], tick, f'{home}.{local}' if local else home, r, s))
        yield own, p, rows
def spans(p, rows):
    """The chords one after the other with their keys from the tonic of the signature's major key, and whether the notes agree."""
    begins = [0]
    for x in p['bars']: begins.append(begins[-1] + x['ticks'])
    for number, (bar, tick, key, r, s) in enumerate(rows):
        end = begins[rows[number + 1][0]] + rows[number + 1][1] if number + 1 < len(rows) else begins[-1]; base = theory.FIFTHS.get(p['bars'][bar]['sharps'])
        if not base or not r['n'] or r['n'] == '@none' or end - begins[bar] - tick > 4 * whole(p['bars'][bar]): yield None; continue
        try:
            at = theory.local(key, base); c = theory.chord(s, at); home, _, path = key.partition('.'); t = (note(home), home[0].islower()); t = inside(*t, path) if path else t; own = tones(r, *t)
        except Exception: yield None; continue
        start = begins[bar] + tick; have = lack = 0
        for k in range(bar, min(len(p['bars']), bar + 5)):
            for n in p['bars'][k]['notes']:
                time = min(end, begins[k] + n[0] + n[1]) - max(start, begins[k] + n[0])
                if time > 0: have += time; lack += time * (own is None or n[2] % 12 not in own[0])
        yield dict(bar=bar, key=key, tick=tick, start=start, end=end, at=at, chord=c, cadence=r['cad'], fits=have > 0 and lack <= .3 * have)
def keys_and_chains():
    for own, p, rows in labelled():
        all_ = list(spans(p, rows)); begins = [ticks(p, 0, i) for i in range(len(p['bars']) + 1)]
        # Stretches in one key, and passages from one to the next that ends with its cadence.
        parts = []
        for x in all_:
            if x is None: continue
            if parts and parts[-1][0] == x['key']: parts[-1][1].append(x)
            else: parts.append((x['key'], [x]))
        for (a, before), (b, after) in zip(parts, parts[1:]):
            home = lambda x: x['chord'] and x['chord'][4].lower() in ('i', 'i6')
            end = next((x for x in after if x['cadence'] in ('PAC', 'IAC') and home(x)), None) or after[-1]['bar'] - after[0]['bar'] >= 4 and next((y for x, y in zip(after, after[1:]) if home(y) and x['chord'] and x['chord'][4].startswith(('V', 'vii°'))), None)
            if not end or after[0]['bar'] - before[0]['bar'] < 2: continue
            stop = end['bar'] + 1; start = max(before[0]['bar'], stop - 16)
            if stop - start < 8: start = max(before[0]['bar'] if before[0]['bar'] > stop - 8 else stop - 8, 0)
            if after[0]['bar'] - start < 2 or not 8 <= stop - start <= 16 or not even(p, start, stop, 2): continue
            # Both keys from the signature with which the passage begins.
            base = theory.FIFTHS.get(p['bars'][start]['sharps'])
            if not base: continue
            a, b = theory.local(a, base), theory.local(b, base)
            if a[1] == b[1]: continue
            near = [x for x in before + after if x['bar'] >= start and x['bar'] < stop]
            if sum(x['fits'] for x in near) < .8 * len(near): continue
            relative = b[:2] == (0, 0) and not b[2] or b[:2] == (5, 9) and b[2]
            put('move', theory_goal(a, b), p, [(start, stop)], p['minor'], 0, begins[stop] - begins[start], b[0], b[1], int(b[2]), int(not relative), a[0], a[1], int(a[2]))
        # Rows of chords whose roots all move in one way.
        row = []
        for x in all_ + [None]:
            if x and x['chord'] and x['fits'] and x['end'] - x['start'] >= 480 and (not row or x['start'] == row[-1]['end']):
                if row and row[-1]['chord'][1] == x['chord'][1]: row[-1] = dict(row[-1], end=x['end']); continue
                row.append(x); continue
            for i, j, way in songs.chains([y['chord'][1] for y in row]):
                a, b = row[i], row[j - 1]; start = a['bar']; stop = next(k for k in range(start, len(begins)) if begins[k] >= b['end']); stop = max(stop, min(start + 4, len(p['bars'])))
                if stop - start <= 8 and even(p, start, stop): put('chain', way, p, [(start, stop)], p['minor'], a['start'] - begins[start], b['end'] - begins[start], way, [[y['chord'][0], y['chord'][1], y['chord'][2], y['start'] - begins[start]] for y in row[i:j]])
            row = [x] if x and x['chord'] and x['fits'] and x['end'] - x['start'] >= 480 else []
def theory_goal(a, b): return f'{(b[0] - a[0]) % 7}:{(b[1] - a[1]) % 12}:{int(a[2])}:{int(b[2])}'
def patterns():
    for p in P.values():
        last = -9
        for b in range(len(p['bars']) - 2):
            for size in (4, 2, 1):
                if b < last or b + 2 * size > len(p['bars']) or not even(p, b, b + 2 * size): continue
                one, two = ([(k, *n[:2], n[4], n[3]) for k in range(size) for n in p['bars'][at + k]['notes'] if not n[6]] for at in (b, b + size))
                one.sort(); two.sort()
                if len(one) != len(two) or len(one) < 5 * size or [x[:4] for x in one] != [x[:4] for x in two] or {x[3] for x in one} != {0, 1}: continue
                off = {y[4] - x[4] for x, y in zip(one, two)}; line = [x for x in one if x[3] == 0]; tops = {(x[0], x[1]): x[4] for x in line}
                if len(off) != 1 or not 1 <= abs(min(off)) <= 4 or len(set(tops.values())) < 3: continue
                up = off.pop(); start = max(0, min(b, len(p['bars']) - max(4, 2 * size))); stop = start + max(4, 2 * size)
                if not even(p, start, stop): start, stop = b, b + 2 * size
                goal = ticks(p, start, b + size); places = [goal + ticks(p, b + size, b + size + k) + on for k, on in sorted(tops)][:4]
                if len(places) == 4: put('pattern', ('up' if up > 0 else 'down') + str(abs(up)), p, [(start, stop)], p['minor'], ticks(p, start, b), goal, ('up' if up > 0 else 'down') + str(abs(up)), places); last = b + 2 * size
                break
def scales():
    """The end of a piece, 8 to 16 bars, that keeps to one scale; its tonic is the last bass note and the lowest of the final chord."""
    for p in P.values():
        n = len(p['bars'])
        while n and not p['bars'][n - 1]['notes']: n -= 1
        if n < 8: continue
        home = min(x[2] for x in p['bars'][n - 1]['notes']) % 12; last = {x[2] % 12 for x in p['bars'][n - 1]['notes']}
        if not (last & {(home + 7) % 12, (home + 4) % 12, (home + 3) % 12} or len(last) == 1): continue
        for size in (16, 12, 8):
            if n < size or not even(p, n - size, n): continue
            use_ = collections.Counter()
            for x in p['bars'][n - size:n]:
                for q in x['notes']: use_[(q[2] - home) % 12] += q[1]
            total = sum(use_.values()); fit = [m for m, s in MODES.items() if not set(use_) - set(s) and all(use_[k] >= .01 * total for k in s)]
            if len(fit) != 1: continue
            # The tonic with its fifth is what is heard most.
            if use_[0] + use_[7] < .25 * total: break
            semis = (home - tonic(p['bars'][n - 1])) % 12
            if semis in (0, 2, 4, 5, 7, 9, 11): put('modal', fit[0], p, [(n - size, n)], 0, 0, whole(p['bars'][n - size]), fit[0], [0, 2, 4, 5, 7, 9, 11].index(semis), semis)
            break
OLD = 'Bach|Beethoven|Mozart|Scarlatti|Brahms|Liszt|Czerny|Kozeluch|Chopin|Grieg|Lemoine|Schumann|Haydn|Hummel|Duvernoy|Schubert|Tchaikovsky|Burgm|Dvo|Couperin|Hanon|Handel|Mendelssohn|Bertini|Cramer|Heller|Clementi|Rameau|Gurlitt|Purcell|Mussorgsky|Telemann|Glinka|Pachelbel|Beyer|Diabelli|Kuhlau|Czerny|Alkan|Joplin|Balakirev|Saint-Sa|Weber|James Hook|Arne$|Benda|Krebs|Daquin|de la Guerre|John Blow|Praetorius|Kellner|Gruber|Reinecke|Paderewski|Loeschhorn|Berens'
# The last number before 1901 in the lists of works on Wikipedia, for the composers of whom there are such works here; Clair de lune stands without its number, too, and Scriabin's works without one are his first.
EARLY = dict(Scriabin=('Op', 28), Debussy=('L', 95), Elgar=('Op', 38), Lyadov=('Op', 49), Rachmaninoff=('Op', 18))
def early(p):
    if 'Debussy' in p['composer'] and re.search('(?i)clair de lune', p['title']) or 'Scriabin' in p['composer'] and 'WoO' in p['title']: return True
    for who, (word, last) in EARLY.items():
        number = re.search(rf'\b{word}\.? ?(\d+)', p['title'])
        if who in p['composer'] and number: return int(number[1]) <= last
    return False
CHORDS = [{(r + s) % 12 for s in own} for own in ((0, 4, 7), (0, 3, 7), (0, 3, 6), (0, 4, 8), (0, 4, 7, 10), (0, 4, 7, 11), (0, 3, 7, 10), (0, 3, 7, 11), (0, 3, 6, 10), (0, 3, 6, 9), (0, 4, 8, 10), (0, 4, 8, 11), (0, 4, 6, 10)) for r in range(12)]
def added(keys):
    """A triad or a seventh chord with one more note is a chord, not a cluster."""
    pcs = {k % 12 for k in keys}; return any(pcs - {x} in CHORDS for x in pcs)
def falls(p, bar, on, keys):
    """A fourth above a root that goes down to the third before the root changes: a suspension (sus4), not fourths for their own sake."""
    first_ = ticks(p, 0, bar); notes = [(ticks(p, 0, k) - first_ + n[0], n[1], n[2]) for k in range(bar, min(bar + 4, len(p['bars']))) for n in p['bars'][k]['notes']]; pcs = {k % 12 for k in keys}
    for root in pcs:
        far = lambda k: (k - root) % 12
        if (root + 5) % 12 not in pcs or any(far(k) in (3, 4) for k in pcs): continue
        for time in sorted({n[0] for n in notes if n[0] > on}):
            low = far(min(k for a, length, k in notes if a <= time < a + length))
            # The chord stands as long as its own bass or another note of it is the lowest.
            if low not in (0, 3, 4, 5, 7, 10, far(min(keys))): break
            if low != 5 and any(a == time and far(k) in (3, 4) and any(far(f) == 5 and 1 <= f - k <= 2 for f in keys) for a, _, k in notes): return True
    return False
def one_kind(rows):
    """Of two kinds whose coloured notes overlap the one that reaches further stays, neither where both reach as far; a row is (kind, from, to, ...) in ticks of the piece."""
    return [x for x in rows if not any(y[0] != x[0] and y[1] < x[2] and x[1] < y[2] and y[2] - y[1] >= x[2] - x[1] for y in rows)]
def modern():
    for p in P.values():
        if re.search(OLD, p['composer'] + p['title']) or not p['composer'] or early(p): continue
        done, rows = set(), []
        def add(what, a, b, start, end): rows.append((what, ticks(p, 0, a) + start, ticks(p, 0, a) + end, a, b, start, end))
        for i, x in enumerate(p['bars']):
            ns = x['notes']; pcs = {n[2] % 12 for n in ns}
            if len(pcs) >= 5 and len({k % 2 for k in pcs}) == 1: add('wholetone', i, i + 1, 0, x['ticks'])
            if i + 1 < len(p['bars']):
                both = pcs | {n[2] % 12 for n in p['bars'][i + 1]['notes']}
                if len(both) == 5 and len(ns) >= 6 and any({(k + s) % 12 for s in (0, 2, 4, 7, 9)} == both for k in range(12)): add('pentatonic', i, i + 2, 0, ticks(p, i, i + 2))
            at = collections.defaultdict(list)
            for n in ns: at[n[0]].append(n)
            chords = []
            for on in sorted(at):
                keys = sorted({n[2] for n in at[on]}); long_ = min(n[1] for n in at[on]); steps = [b - a for a, b in zip(keys, keys[1:])]
                if len(keys) >= 4 and long_ >= 240 and sum(s == 5 for s in steps) >= 3 and sum(s == 5 for s in steps) >= len(steps) - 1 and not falls(p, i, on, keys): add('fourths', i, i + 1, on, on + long_)
                if len(keys) >= 3 and long_ >= 240 and any(a <= 2 and b <= 2 for a, b in zip(steps, steps[1:])) and not added(keys): add('cluster', i, i + 1, on, on + long_)
                for staff in (0, 1):
                    hand = sorted({n[2] for n in at[on] if n[4] == staff})
                    if staff == 0: chords.append((on, on + long_, tuple(b - a for a, b in zip(hand, hand[1:])), hand[0] if hand else 0))
            for k in range(len(chords) - 3):
                four = chords[k:k + 4]
                if len({c[2] for c in four}) == 1 and len(four[0][2]) >= 2 and len({c[3] for c in four}) >= 3 and all(1 <= abs(b[3] - a[3]) <= 4 for a, b in zip(four, four[1:])): add('parallel', i, i + 1, four[0][0], four[-1][1]); break
        for what, _, _, a, b, start, end in one_kind(rows):
            begin = max(0, min(a - a % 4, len(p['bars']) - 4)); stop = begin + 4
            if b > stop: begin, stop = a, max(b, a + 4)
            if (what, begin) in done or not even(p, begin, stop) or stop - begin > 8: continue
            done.add((what, begin)); put('modern', what, p, [(begin, stop)], 0, ticks(p, begin, a) + start, ticks(p, begin, a) + end, what)
def subjects():
    """The second voice of a fugue, an invention or a canon: by how many steps its first note lies above or below that of the first one.
    The answer of a fugue may take both a fourth and a fifth: where the subject has the tonic it has V, where that has V it has the tonic."""
    for p in P.values():
        if not re.search(r'(?i)fug|invention|sinfonia|canon', p['title']) or not p['composer'] or re.search(r'(?i)pr[eé]lud|variation|toccata|fantas', p['title']): continue
        line = [(ticks(p, 0, i) + n[0], *n[1:6]) for i, x in enumerate(p['bars'][:12]) for n in x['notes'] if not n[6]]
        if not line: continue
        who = lambda n: (n[4], n[5]); one = [n for n in line if who(n) == who(line[0])]; others = [n for n in line if who(n) != who(line[0])]
        best = None
        for start in sorted({n[0] for n in others}):
            for voice in {who(n) for n in others if n[0] == start}:
                two = [n for n in others if who(n) == voice and n[0] >= start][:7]; a = [n for n in one if n[0] < 1e9][:7]
                if len(two) < 7 or len(a) < 7: continue
                same = [y[3] - x[3] for x, y in zip(a, two) if y[0] - start == x[0] - a[0][0]]
                if len(same) >= 6 and (collections.Counter(same).most_common(1)[0][1] >= 5 or max(same) - min(same) == 1 and {s % 7 for s in same} == {3, 4}): best = (start, two[0], two[0][3] - a[0][3]); break
            if best: break
        if not best: continue
        start, first_, up = best; bar = next(i for i in range(12) if ticks(p, 0, i + 1) > start); stop = max(4, bar + 2)
        if stop <= 10 and abs(up) <= 11 and up % 7 in (0, 3, 4) and even(p, 0, stop): put('subject', f'{up:+d}', p, [(0, stop)], p['minor'], start, start + first_[1], {4: 'fifth-up', -3: 'fourth-down', 7: 'octave-up', -7: 'octave-down', 3: 'fourth-up', 10: 'eleventh-up', -4: 'fifth-down', 0: 'same', 11: 'twelfth-up', -10: 'eleventh-down', -11: 'twelfth-down'}[up], first_[4], sorted({n[2] for n in line if n[0] == start and n[4] == first_[4]}).index(first_[2]))
def longforms():
    known = {m['id']: own for own, m in MATCH.items()}; phrases = collections.defaultdict(list)
    for own, p, rows in labelled():
        for bar, tick, key, r, s in rows:
            # Where a phrase begins in another key than the home key; an upbeat belongs to the bar after it.
            if s.rstrip().endswith('{') and '.' in key and key.partition('.')[2] not in ('I', 'i'): phrases[p['id']].append(bar + (tick > p['bars'][bar]['ticks'] / 2))
    def show(p, group, a, size=8, theme=4):
        start = first(p); b = min(a + size, len(p['bars']))
        if b - a < 4 or not even(p, start, start + theme) or not all(x['ticks'] == whole(x) for x in p['bars'][a:b]) or a < start + theme: return
        # A new signature begins with its first bar.
        while b - a > 4 and len({x['sharps'] for x in p['bars'][a:b]}) > 1: b -= 1
        put('long', group, p, [(start, start + theme), (a, b)], p['minor'], ticks(p, start, start + theme), ticks(p, start, start + theme) + ticks(p, a, b), group, a, len(p['bars']))
    for p in P.values():
        bars = p['bars']; n = len(bars); title = p['title'].lower(); own = known.get(p['id'], ''); a = first(p); closes = [i for i, x in enumerate(bars) if 'closes' in x['marks']]
        if n < 24: continue
        words = [(i, w[1]) for i, x in enumerate(bars) for w in x['words']]
        if re.search('sonat', own + title) and 'scarlatti' not in p['id'] and n >= 50 and not re.search('rond|minu|menu|scherz|variat|trio', title):
            r = next((i for i in closes if .15 * n < i < .6 * n), None); again = [b for b in theme_again(p, 4, .7, (r or 0) + 5)] if r else []
            # A theme of 16 bars with its repeat is no exposition.
            if r and r - a >= 22 and again and again[0] > r + 4:
                c = again[0]; show(p, 'sonata:recapitulation', c); show(p, 'sonata:development', r + 1)
                match = {}
                for e in range(a + 6, r - 6):
                    best = max(((alike(p, e, p, f, 6, up), f) for f in range(c, n - 6) for up in (5, 9, 8, 0)[:4] if up), default=(0, 0))
                    if best[0] >= .75: match[e] = best[1]
                e = next((e for e in phrases[p['id']] if a + 6 <= e < r - 6 and (e in match or e + 1 in match)), None)
                if e: show(p, 'sonata:second', e)
                # The coda: what comes after the last bars of the exposition have come again. Its very last ones may lead back, or on.
                for back in range(5):
                    f = max(((alike(p, r - 2 - back, p, f, 3, up), f) for f in range(c + 4, n - 3) for up in (0, 5, 8, 9)), default=(0, 0))
                    if f[0] >= .7:
                        if 8 <= n - f[1] - 3 - back <= .3 * n: show(p, 'sonata:coda', f[1] + 3 + back)
                        break
        elif re.search('minu|menu|scherz|mazurk|waltz|walzer|valse|gavott|polon|l[aä]ndler', title + own):
            r = next((i for i in closes if 7 <= i - a + 1 <= .5 * n), None); trio = next((i for i, w in words if re.match(r'(?i)\W*trio', w) and i > a + 8), None); again = theme_again(p, 4, .8, (r or a + 8) + 5)
            if r and alike(p, a, p, r + 1, 4) < .4 and (trio is None or trio > r + 1): show(p, 'dance:second', r + 1)
            if again and (trio is None or again[0] < trio): show(p, 'dance:return', again[0])
            if trio: show(p, 'dance:trio', trio if bars[trio]['ticks'] == whole(bars[trio]) else trio + 1)
        elif re.search('rond', title + own):
            again = runs(theme_again(p, 4, .75, a + 12))
            if len(again) >= 2:
                for b in again[:3]: show(p, 'rondo:refrain', b)
                parts = [i for i in range(a + 12, n - 8) if bars[i]['sharps'] != bars[i - 1]['sharps']]
                for i in parts[:3]:
                    if all(abs(i - b) > 2 for b in again) and bars[i]['sharps'] != bars[a]['sharps']: show(p, 'rondo:signs', i)
        starts = [i for i, w in words if re.match(r'(?i)\W*var(iation|iazione)?\W*([ivxl]+|\d+)\b', w)]
        if len(starts) >= 3:
            theme = next((i for i, w in words if re.match(r'(?i)\W*(tema|thema|theme)', w) and i < starts[0]), a); theme += bars[theme]['ticks'] != whole(bars[theme])
            def hand(i, staff): return sum(len({n[0] for n in x['notes'] if n[4] == staff}) for x in bars[i:i + 4]) / max(1, ticks(p, i, i + 4) / 480)
            tops = lambda i, staff, top: [([n[2] % 12 for n in sorted(x['notes'], key=lambda n: n[2] * top) if n[4] == staff and n[0] == 0] or [None])[-1] for x in bars[i:i + 4]]
            for v in starts:
                v += bars[v]['ticks'] != whole(bars[v])
                if v + 4 > n or theme + 4 > n: continue
                what = []
                if bars[v]['sharps'] - bars[theme]['sharps'] == -3: what.append('minor')
                if bars[v]['time'] != bars[theme]['time']: what.append('metre')
                right, left = (hand(v, s) / max(.25, hand(theme, s)) for s in (0, 1))
                if not what and right >= 1.8 and right > 1.4 * left: what.append('right')
                if not what and left >= 1.8 and left > 1.4 * right: what.append('left')
                if len(what) == 1 and even(p, theme, theme + 4) and even(p, v, v + 4):
                    put('long', 'varied:' + what[0], p, [(theme, theme + 4), (v, v + 4)], p['minor'], ticks(p, theme, theme + 4), ticks(p, theme, theme + 4) + ticks(p, v, v + 4), 'varied:' + what[0], v, n)
def main():
    for p in P.values():
        lasts = [x for x in p['bars'] if x['notes']]; p['minor'] = int(bool(lasts) and (min(n[2] for n in lasts[-1]['notes']) - tonic(lasts[-1])) % 12 == 9)
    for work in (keys_and_chains, patterns, scales, modern, subjects, longforms): work()
    if use: json.dump({k: round(1000 * len(v) / len(P), 1) for k, v in found.items()}, open(use, 'w'), indent=0)
    group = dict(move=slice(5, 12), chain=5, pattern=5, modal=5, modern=5, subject=5, long=5); random.seed(38); kept = {}
    for kind, rows in out.items():
        by = collections.defaultdict(list); kept[kind] = []
        for r in rows: g = r[group[kind]]; by[str((g[0] - g[4], g[1] - g[5], g[2], g[6]) if kind == 'move' else g)].append(r)
        for rows in by.values():
            turns = collections.defaultdict(list); random.shuffle(rows)
            for r in rows: turns[r[0].split('#')[0]].append(r)
            kept[kind] += sorted([own[t] for t in range(max(map(len, turns.values()))) for own in turns.values() if t < len(own)][:60], key=lambda r: (r[1], r[0]))
        print(kind, len(rows), 'of', len(out[kind]), collections.Counter(str(r[group[kind]]) for r in out[kind]).most_common(40) if kind != 'move' else collections.Counter({k: len(v) for k, v in by.items()}).most_common(40))
    data = lzma.compress(json.dumps(kept, ensure_ascii=False, separators=(',', ':')).encode(), preset=9); open(args[-1], 'wb').write(data); print({k: len(v) for k, v in kept.items()}, len(data), 'bytes')
spec = importlib.util.spec_from_file_location('songs', os.path.join(os.path.dirname(os.path.abspath(__file__)), 'make-song-passages.py')); songs = importlib.util.module_from_spec(spec); spec.loader.exec_module(songs)
if __name__ == '__main__': main()
