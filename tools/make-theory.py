#!/usr/bin/env python3
"""Passages of real pieces for Theory: which key, which chord, which cadence, where to, which note is foreign to the chord. The labels are those of the
experts of the Digital and Cognitive Musicology Lab (CC BY-NC-SA 4.0), of the pieces in Classical.scores; each was held against the notes of its extract,
and what does not fit is left out.
  make-theory.py LABELS.json... PLAIN.json... Theory.passages    LABELS: from work/learning-paths/counts/match.py; PLAIN: from plain-passages.py, a part of them for each level
The file: JSON, LZMA. {"key": [...], "chord": [...], "cadence": [...], "move": [...], "note": [...], "lead": [...]}, each entry a list:
[extract id, level 1 to 10, minor, from, to, letter, half steps (from the tonic of the signature's major key), more, ...]
The last of a chord: the bar, from 1 on, when it stands in this one alone; else 0."""
import sys, json, lzma, collections, re, os
sys.path.insert(0, os.path.expanduser('~/working_dir/work/learning-paths/counts'))
from harmony import R
from match import degree, NUM, inside, note
from scores import APP, files, scores, texts
from notes import notes
LET = 'CDEFGAB'; TONIC = {f: 'CGDAEBF'[f] if 0 <= f < 6 else None for f in range(6)}
FIFTHS = {0: 'C', 1: 'G', 2: 'D', 3: 'A', 4: 'E', 5: 'B', 6: 'F#', 7: 'C#', -1: 'F', -2: 'Bb', -3: 'Eb', -4: 'Ab', -5: 'Db', -6: 'Gb', -7: 'Cb'}
NAMES = {'65': '6/5', '43': '4/3', '2': '4/2', '42': '4/2', '64': '6/4', '6': '6', '7': '7', '': ''}
def place(name, base):
    """Letters and half steps of a note above the tonic of the signature's major key."""
    return (LET.index(name[0].upper()) - LET.index(base[0])) % 7, (note(name) - note(base)) % 12
def local(text, base):
    """'D.V/V' to (letter, half steps, minor)."""
    home, _, path = text.partition('.'); letter, semi = place(home, base); minor = home[0].islower()
    for p in reversed(path.split('/')) if path else []:
        p = re.match(r'[#b]*[IViv]+', p)[0]; n = p.lstrip('#b'); letter, semi, minor = (letter + NUM[n.upper()]) % 7, (semi + degree(p, minor)) % 12, n.islower()
    return letter, semi, minor
def chord(s, at):
    """The chord's root like that, its kind, its figure and its name."""
    m = R.match(s.strip().lstrip('.'))
    if not m or not m['n'] or m['n'] in ('Ger', 'It', 'Fr', '@none') or m['c']: return None
    letter, semi, minor = at; home = minor
    if m['r']:
        for p in reversed(m['r'].split('/')):
            q = re.match(r'[#b]*[IViv]+$', p)
            if not q: return None
            n = p.lstrip('#b'); letter, semi, minor = (letter + NUM[n.upper()]) % 7, (semi + degree(p, minor)) % 12, n.islower()
    n = m['n'].lstrip('#b'); f, i = m['f'] or '', m['i'] or ''; low = n.islower(); r = (semi + degree(m['n'], minor)) % 12
    seventh = i in ('7', '65', '43', '42', '2')
    if 'o' in f: kind = 'dim7' if seventh else 'dim'
    elif '%' in f: kind = 'm7♭5'
    elif '+' in f: kind = None if seventh else 'aug'
    elif not seventh: kind = 'm' if low else ''
    elif 'M' in f: kind = None if low else 'maj7'
    else: kind = 'm7' if low else '7'
    if kind is None: return None
    raised = minor and n == 'vii' and m['n'].startswith('#')
    name = ('' if raised else m['n'][:len(m['n']) - len(n)].replace('b', '♭').replace('#', '♯')) + ('♭' if minor and not m['n'].startswith(('b', '#')) and n in ('III', 'VI', 'VII') else '') + n
    name += '°' if 'o' in f else 'ø' if '%' in f else '+' if '+' in f else ''
    name += ('maj' if 'M' in f else '') + NAMES[i] + ('/' + '/'.join(('♭' if home and re.fullmatch('III|VI|VII', p) else '') + p for p in m['r'].split('/')).replace('b', '♭').replace('#', '♯') if m['r'] else '')
    return (letter + NUM[n.upper()]) % 7, r, kind, {'': 0, '7': 0, '6': 1, '65': 1, '64': 2, '43': 2, '2': 3, '42': 3}[i], name
def main():
    M = {}
    plain = collections.defaultdict(list)
    for f in sys.argv[1:-1]:
        d = json.load(open(f))
        if isinstance(d.get('chord'), list):
            for k, v in d.items(): plain[k] += v
        else: M.update(d)
    out = collections.defaultdict(list); why = collections.Counter(); last = t = None
    for e in scores(APP + 'Classical.scores'):
        id = f"{e['w']['id']}:{e['bar']}-{e['bars']}"
        if id not in M or 'handel_keyboard' in id: continue
        if e['work'] != last: last, t = e['work'], texts(e['data'], e['w'])
        x = M[id]; ns, bars, fifths = notes(t[e['line']]); base = FIFTHS[fifths]; level = round(x['level'], 1); end = x['end']; minor = bool(e['minor']); beat = 1920 // bars[0][3]
        ls = [g for g in x['labels'] if len(g) >= 11]
        if not ls: continue
        spans = [g for g in ls if g[7] > g[0]]; good = sum((g[7] - g[0]) * g[8] for g in spans) / max(1, sum(g[7] - g[0] for g in spans))
        if good < .75: why['labels do not fit'] += 1; continue
        ats = [local(g[1], base) for g in spans]
        # The key: all in one, with its dominant and its tonic.
        names = [(chord(g[2], a), a, g) for g, a in zip(spans, ats)]
        def has(rows): 
            five = [k for k, (c, a, g) in enumerate(rows) if c and (c[1] - a[1]) % 12 in (7, 11) and c[2] in ('', '7', 'dim', 'dim7', 'm7♭5') and g[8] >= .7]
            return any(k + 1 < len(rows) and rows[k + 1][0] and (rows[k + 1][0][1] - rows[k + 1][1][1]) % 12 == 0 and '/' not in rows[k + 1][0][4].replace('6/4', '').replace('6/5', '') for k in five)
        relative = lambda a: a[:2] == (0, 0) and not a[2] or a[:2] == (5, 9) and a[2]
        if len(set(ats)) == 1 and has(names) and len(spans) >= 3 and good >= .8:
            a = ats[0]; out['key'].append([id, level, minor, 0, end, a[0], a[1], int(a[2]), int(not relative(a))])
        elif len(set(ats)) == 2 and ats[0] != ats[-1] and ats == sorted(ats, key=lambda a: a != ats[0]):
            k = next(i for i, a in enumerate(ats) if a != ats[0])
            if has(names[k:]) and (ats[-1][0] - ats[0][0]) % 7 + (ats[-1][1] - ats[0][1]) % 12 and end - spans[k][0] >= bars[0][1]: out['move'].append([id, level, minor, 0, end, ats[-1][0], ats[-1][1], int(ats[-1][2]), int(not relative(ats[-1])), ats[0][0], ats[0][1], int(ats[0][2])])
        # A chord that can be looked for: every chord of the passage has its label, and no other bar has one on the same root of the same sort.
        sort = lambda c: 'm' if c[2] in ('m', 'm7') else 'dim' if 'dim' in c[2] or c[2] == 'm7♭5' else ''
        clear = good >= .85 and 3 <= len(bars) <= 5 and len({b[1] for b in bars}) == 1 and sum(g[7] - g[0] for g in spans) >= .9 * end and all(c or R.match(g[2].strip().lstrip('.')) and '@none' not in g[2] for c, a, g in names)
        def within(g): return {n + 1 for n, b in enumerate(bars) if g[0] < b[0] + b[1] and g[7] > b[0]}
        for (c, a, g), nxt in zip(names, names[1:] + [None]):
            m = R.match(g[2].strip().lstrip('.'))
            own = [q for q in ns if q[0] < g[7] and q[1] > g[0]]
            # The lowest of all that is marked is the bass that the label names.
            classes = {q[2] % 12 for q in own}; whole = bool(c) and {p for i, p in enumerate(g[5]) if not (len(g[5]) == 4 and i == 2 and (p - g[5][0]) % 12 == 7)} <= classes
            if whole and not g[10] and g[7] - g[0] >= beat and g[8] >= .85 and g[9] and min(q[2] for q in own) % 12 == g[6] % 12:
                if g[8] < 1 or classes <= set(g[5]):
                    block = len({q[0] for q in own}) == 1
                    out['chord'].append([id, level, minor, g[0], g[7], c[0], c[1], c[2], c[3], c[4], int(block), int(g[8] < 1), a[0], a[1], int(a[2]), int(not relative(a))])
                    own = set().union(*(within(h) for d, _, h in names if d and d[1] == c[1] and sort(d) == sort(c)))
                    out['chord'][-1].append(min(own) if clear and len(own) == 1 else 0)
            # Where a dominant leads: the next chord is its goal, in the same key.
            if whole and nxt and nxt[0] and nxt[1] == a and nxt[2][0] == g[7] and min(g[8], nxt[2][8]) >= .85 and g[9] and '6/4' not in c[4] + nxt[0][4] and nxt[0][2] in ('', 'm', '7', 'm7', 'maj7') and g[7] - g[0] >= beat // 2:
                far = (nxt[0][1] - c[1]) % 12
                if c[4][0] == 'V' and c[2] in ('', '7') and far == 5 or c[4].startswith('vii') and far == 1:
                    out['lead'].append([id, level, minor, g[0], g[7], nxt[0][0], nxt[0][1], 'm' if nxt[0][2] in ('m', 'm7') else '', c[4], nxt[0][4], nxt[2][7], a[0], a[1], int(a[2]), int(not relative(a))])
            if m and m['cad'] in ('PAC', 'IAC', 'HC', 'DC', 'PC') and g[0] > 0 and g[8] >= .6 and good >= .75:
                before = [n for n in names if n[2][0] < g[0]]
                if before and before[-1][0]: out['cadence'].append([id, level, minor, before[-1][2][0], g[7], a[0], a[1], int(a[2]), m['cad'], int(not relative(a)), before[-1][0][4], c[4] if c else ''])
        # Notes that are foreign to their chord, in the highest line of the right hand.
        voice = collections.Counter(q[4] for q in ns if q[3] == 0); top = sorted(q for q in ns if q[3] == 0 and voice and q[4] == min(voice))
        line = [q for i, q in enumerate(top) if (i + 1 == len(top) or top[i + 1][0] != q[0])]
        def under(at): return next((g for g in reversed(spans) if g[0] <= at < g[7]), None)
        for p, q, r in zip(line, line[1:], line[2:]):
            if p[1] < q[0] - 20 or q[1] < r[0] - 20 or q[1] - q[0] < 120 or q[1] - q[0] > 2 * beat or q[7]: continue
            g, h = under(q[0]), under(r[0]); b = under(p[0])
            if not g or not h or not b or g[8] < .75 or q[2] % 12 in g[5]: continue
            i, o = q[2] - p[2], r[2] - q[2]; strong = q[0] % beat == 0 and (q[0] == g[0] or r[0] % beat != 0 or q[1] - q[0] >= beat)
            if o == 0 and h is not g and r[2] % 12 in h[5] and r[0] % beat == 0: kind = 'anticipation'
            elif r[2] % 12 not in h[5] or not 1 <= abs(o) <= 2: continue
            elif i == 0 and strong and p[2] % 12 in b[5] and b is not g and o < 0: kind = 'suspension'
            elif p[2] % 12 not in b[5]: continue
            elif 1 <= abs(i) <= 2 and i * o > 0 and h is g and not strong: kind = 'passing'
            elif 1 <= abs(i) <= 2 and r[2] == p[2] and h is g and not strong: kind = 'neighbour'
            elif abs(i) >= 3 and strong and h is g: kind = 'appoggiatura'
            else: continue
            out['note'].append([id, level, minor, q[0], q[1], kind, q[2]])
    # Of the passages without labels at most 25 for each thing and step of difficulty, from as many pieces and styles as there are. The fifth on top of a sixth is left out:
    # C E G A is C6 or Am7.
    import random; dice = random.Random(7)
    def thing(k, r): return (r[2], r[{'chord': 9, 'key': 8, 'cadence': 8, 'note': 5, 'lead': 8}[k]])
    for k, rows in plain.items():
        dice.shuffle(rows); met = collections.Counter(); groups = collections.defaultdict(list)
        for r in rows:
            if k == 'chord' and (r[7] in ('m7', 'm7♭5') and r[8] == 1 or r[7] == 'maj7' and r[8]) or k == 'note' and r[5] == 'x': continue
            groups[thing(k, r), min(5, max(1, int(r[1])))].append(r)
        for (t, step), own in groups.items():
            order = []
            for r in own: met[t, step, r[-1]] += 1; order.append((met[t, step, r[-1]], sum(q[0].split(':')[0] == r[0].split(':')[0] for q in own[:own.index(r)]) if len(own) < 400 else 0, r))
            out[k] += [r[:-1] for *_, r in sorted(order, key=lambda o: o[:2])[:25 if k in ('chord', 'lead') else 60]]
    # In a collection of several pieces one name can stand for more than one extract: those are left out.
    names = collections.Counter(f"{e['w']['id']}:{e['bar']}-{e['bars']}" for f in files() for e in scores(f))
    for k in out: out[k] = [r for r in out[k] if names[r[0]] == 1]
    for k in out: out[k].sort(key=lambda r: (r[0], r[3]))
    lzma_ = lzma.compress(json.dumps(out, ensure_ascii=False, separators=(',', ':')).encode(), format=lzma.FORMAT_XZ, preset=9)
    open(sys.argv[-1], 'wb').write(lzma_)
    print({k: len(v) for k, v in out.items()}, dict(why), len(lzma_), 'bytes')
    print('keys', collections.Counter((r[7], r[8]) for r in out['key'])); print('moves', collections.Counter(((r[5] - r[9]) % 7 + 1, r[7]) for r in out['move']).most_common(9))
    print('chords', collections.Counter(r[9] for r in out['chord']).most_common(50)); print('cadences', collections.Counter(r[8] for r in out['cadence'])); print('notes', collections.Counter(r[5] for r in out['note']))
if __name__ == "__main__": main()
