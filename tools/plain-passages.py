"""Passages for Theory whose chords the notes alone settle, of the pieces that have no labels: easy ones, songs, ragtime, jazz.
  plain-passages.py OUT.json PART PARTS     then make-theory.py takes OUT.json...
A chord counts where every note of a bar, half a bar or a beat belongs to it and none of its notes is missing; the key is that of the signature, where the extract has
no note outside it, or only those of the dominant of the next chord. Held against the experts' labels: 82 % of the triads in easy extracts have the same function there; most of
the others are heard in another key by the expert."""
MAJ = {0: "I", 2: "II", 4: "III", 5: "IV", 7: "V", 9: "VI", 11: "VII"}; MIN = {0: "I", 2: "II", 3: "♭III", 5: "IV", 7: "V", 8: "♭VI", 10: "♭VII", 11: "VII"}
KINDS = [('', (0, 4, 7)), ('m', (0, 3, 7)), ('dim', (0, 3, 6)), ('7', (0, 4, 7, 10)), ('maj7', (0, 4, 7, 11)), ('m7', (0, 3, 7, 10)), ('m7♭5', (0, 3, 6, 10)), ('dim7', (0, 3, 6, 9)), ('7', (0, 4, 10)), ('maj7', (0, 4, 11)), ('m7', (0, 3, 10))]
TABLE = {}
for k, t in KINDS:
    for r in range(12): TABLE.setdefault(frozenset((r + x) % 12 for x in t), []).append((r, k, {'': (0, 4, 7), 'm': (0, 3, 7), 'dim': (0, 3, 6), '7': (0, 4, 7, 10), 'maj7': (0, 4, 7, 11), 'm7': (0, 3, 7, 10), 'm7♭5': (0, 3, 6, 10), 'dim7': (0, 3, 6, 9)}[k]))
FIG = {3: ['', '6', '6/4'], 4: ['7', '6/5', '4/3', '4/2']}
def read(own, tonic):
    """The chord of these notes: root, kind, turn."""
    s = frozenset(n[2] % 12 for n in own); hits = TABLE.get(s, []); low = min(n[2] for n in own) % 12
    if not hits: return None
    # Of the four roots of a diminished seventh the leading note of the key.
    if hits[0][1] == 'dim7': hits = [h for h in hits if (h[0] - tonic) % 12 == 11] or hits[:0]
    if len(hits) != 1: return None
    r, k, t = hits[0]; return r, k, [(r + x) % 12 for x in t].index(low)
def name(r, k, turn, tonic, minor):
    n = (MIN if minor else MAJ).get((r - tonic) % 12)
    if n is None: return None
    small = k in ('m', 'dim', 'm7', 'm7♭5', 'dim7'); base = n.lower() if small else n
    if minor and small and n == 'V' and k not in ('m', 'm7'): return None
    return base + {'dim': '°', 'dim7': '°', 'm7♭5': 'ø', 'maj7': 'maj'}.get(k, '') + FIG[4 if '7' in k else 3][turn]
def spans(bars):
    for at, length, beats, unit in bars:
        beat = 1920 // unit * (3 if unit >= 8 and beats % 3 == 0 and beats > 3 else 1); n = length // beat if length % beat == 0 else 0
        yield [(at, at + length)] + ([[(at, at + length // 2), (at + length // 2, at + length)]] if n and n % 2 == 0 and n > 1 else []) + [[(at + i * beat, at + (i + 1) * beat) for i in range(n)]]
def chords(ns, bars, tonic):
    out = []
    def of(a, b):
        own = [q for q in ns if q[0] < b and q[1] > a]
        return read(own, tonic) if len(own) > 2 and any(q[0] < a + 1 for q in own) else None
    for bar in spans(bars):
        whole = bar[0]; c = of(*whole)
        if c: out.append((*whole, *c)); continue
        halves = bar[1] if len(bar) == 3 else [whole]
        for h in halves:
            c = of(*h) if h != whole else None
            if c: out.append((*h, *c)); continue
            for b in bar[-1]:
                if b[0] >= h[0] and b[1] <= h[1]:
                    c = of(*b)
                    if c: out.append((*b, *c))
    return out
def plain(ns, bars, fifths, minor):
    tonic = (fifths * 7 + (9 if minor else 0)) % 12; inside = {(tonic + x) % 12 for x in ((0, 2, 3, 5, 7, 8, 9, 10, 11) if minor else (0, 2, 4, 5, 7, 9, 11))}
    foreign = {q[2] % 12 for q in ns} - inside; got = chords(ns, bars, tonic)
    out = []
    for i, (a, b, r, k, turn) in enumerate(got):
        nxt = got[i + 1] if i + 1 < len(got) else None; five = (r + 5) % 12
        if not foreign:
            n = name(r, k, turn, tonic, minor)
            if n: out.append((a, b, r, k, turn, n, tonic, minor))
        # The dominant of the next chord, which belongs to the key.
        elif k in ('', '7') and nxt and nxt[0] == b and nxt[2] == five and foreign <= {(r + 4) % 12, (r + 10) % 12} and five != tonic:
            goal = name(five, nxt[3].replace('7', '').replace('maj', '') if nxt[3] in ('', 'm', '7', 'm7', 'maj7') else 'x', 0, tonic, minor) if nxt[3] in ('', 'm', '7', 'm7', 'maj7') else None
            if goal: out.append((a, b, r, k, turn, 'V' + FIG[4 if k else 3][turn] + '/' + goal, tonic, minor))
    return out
import sys, os, json, collections; sys.path.insert(0, os.path.expanduser('~/working_dir/work/learning-paths/counts'))
from scores import *; from notes import notes
LET = {'I': 0, 'II': 1, 'III': 2, 'IV': 3, 'V': 4, 'VI': 5, 'VII': 6}
import re
def letter(name, home):
    own, _, goal = name.rpartition('/') if re.search(r'/♭?[ivIV]+°?$', name) else (name, '', ''); n = re.match(r'♭?([ivIV]+)', own)[1].upper()
    return (LET[n] + (LET[re.match(r'♭?([ivIV]+)', goal)[1].upper()] if goal else 0) + home) % 7
def main():
    out = collections.defaultdict(list); part, parts = int(sys.argv[2]), int(sys.argv[3])
    for path in files():
        if os.path.basename(path) in ('Classical.scores', 'Parts.scores', 'Masses.scores'): continue
        rows = [e for e in scores(path) if e['work'] % parts == part]; last = None
        ends = collections.defaultdict(int)
        for e in rows: ends[e['work']] = max(ends[e['work']], e['bar'] + e['bars'])
        for e in rows:
            if e['work'] != last: last, t = e['work'], texts(e['data'], e['w'])
            try: ns, bars, fifths = notes(t[e['line']])
            except Exception: continue
            if not ns: continue
            id = f"{e['w']['id']}:{e['bar']}-{e['bars']}"; level = round(e['levels'][fifths + 7], 1); minor = bool(e['minor']); base = (fifths * 7) % 12; home = (5, 9) if minor else (0, 0); full = max(b[1] for b in bars)
            tonic = (base + home[1]) % 12; style = e['w'].get('style', ''); end = bars[-1][0] + bars[-1][1]
            got = plain(ns, bars, fifths, minor)
            for a, b, r, k, turn, name, _, _ in got:
                own = [q for q in ns if q[0] < b and q[1] > a]; struck = all(q[0] <= a for q in own)
                if '6/4' in name or k in ('maj7', 'm7', 'm7♭5', 'dim', 'dim7') and not struck and b - a < full or not struck and b - a < full / 2 or len(own) < 3: continue
                out['chord'].append([id, level, minor, a, b, letter(name, home[0]), (r - base) % 12, k, turn, name, int(struck), 0, home[0], home[1], int(minor), 0, style])
            # Where a dominant leads: the next chord is its goal.
            for one, two in zip(got, got[1:]):
                a, b, r, k, turn, name = one[:6]; a2, b2, r2, k2, _, n2 = two[:6]
                if '6/4' in name or '6/4' in n2 or b != a2 or not (name[0] == 'V' and k in ('', '7') and (r2 - r) % 12 == 5 or name.startswith('vii') and (r2 - r) % 12 == 1) or k2 not in ('', 'm', '7', 'm7', 'maj7') or b - a < full / 4: continue
                out['lead'].append([id, level, minor, a, b, letter(n2, home[0]), (r2 - base) % 12, 'm' if k2 in ('m', 'm7') else '', name, n2, b2, home[0], home[1], int(minor), 0, style])
            inside = {(tonic + x) % 12 for x in ((0, 2, 3, 5, 7, 8, 9, 10, 11) if minor else (0, 2, 4, 5, 7, 9, 11))}
            # The end of a piece: the last chord is the tonic one.
            if e['bar'] + e['bars'] == ends[e['work']] and {q[2] % 12 for q in ns} <= inside and e['bars'] >= 3:
                final = [q for q in ns if q[1] >= max(x[1] for x in ns) - 10]; low = min(final, key=lambda q: q[2])
                if low[2] % 12 == tonic and {q[2] % 12 for q in final} <= {tonic, (tonic + (3 if minor else 4)) % 12, (tonic + 7) % 12} and (tonic + (3 if minor else 4)) % 12 in {q[2] % 12 for q in ns}:
                    out['key'].append([id, level, minor, 0, end, home[0], home[1], int(minor), 0, style])
                    if len(got) > 1 and got[-1][5] in ('I', 'i') and got[-2][5] in ('V', 'V7') and got[-2][1] == got[-1][0] and got[-1][1] >= end - full:
                        top = max(q[2] for q in ns if q[0] <= got[-1][0] < q[1]) % 12
                        out['cadence'].append([id, level, minor, got[-2][0], got[-1][1], home[0], home[1], int(minor), 'PAC' if top == tonic else 'IAC', 0, got[-2][5], got[-1][5], style])
            # A note of the highest line that is the only one outside its chord.
            if {q[2] % 12 for q in ns} <= inside and level <= 5:
                voice = {q[4] for q in ns if q[3] == 0}; top = sorted(q for q in ns if q[3] == 0 and voice and q[4] == min(voice)); line = [q for i, q in enumerate(top) if i + 1 == len(top) or top[i + 1][0] != q[0]]
                beat = 1920 // bars[0][3]
                for p, q, r in zip(line, line[1:], line[2:]):
                    i, o = q[2] - p[2], r[2] - q[2]
                    if p[1] < q[0] - 20 or q[1] < r[0] - 20 or q[1] - q[0] < 120 or q[1] - q[0] > beat or q[7] or q[0] % beat == 0 or not 1 <= abs(i) <= 2 or not 1 <= abs(o) <= 2: continue
                    for unit in (full, full // 2, beat):
                        a = q[0] - (q[0] - bars[0][0]) % unit if bars[0][1] == full else -1
                        if a < 0: continue
                        own = [n for n in ns if n[0] < a + unit and n[1] > a]; rest = [n for n in own if n is not q]
                        if len(rest) < 3 or r[0] >= a + unit and unit != beat: continue
                        c = read(rest, tonic)
                        if c and q[2] % 12 not in {n[2] % 12 for n in rest} and p in rest and (r in rest or r[2] % 12 in {n[2] % 12 for n in rest}):
                            out['note'].append([id, level, minor, q[0], q[1], 'passing' if i * o > 0 else 'neighbour' if p[2] == r[2] else 'x', q[2], style]); break
    json.dump(out, open(sys.argv[1], 'w'), ensure_ascii=False); print({k: len(v) for k, v in out.items()})
main()
