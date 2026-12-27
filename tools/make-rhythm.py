#!/usr/bin/env python3
"""Which extracts of real pieces have which rhythm, for Rhythm: Real.rhythms, and how often each rhythm occurs: PianoTraining/RhythmOrder.swift.
  make-rhythm.py count PART PARTS OUT.json          one part of the extracts of the app
  make-rhythm.py make OUT.json... Real.rhythms RhythmOrder.swift
Counted by work/learning-paths/counts/rhythm.py, without hymns and music for four voices. The file: JSON, LZMA. {"triplets": [...], "3v2": [...]}, each entry [extract id, level 1 to 10,
hands that have it (1 right, 2 left), plain, signature (sharps, or flats below 0), notes of one hand in a beat at most]: plain is 1 when nothing stands beside it that occurs less often.
A ratio is named by the right hand first. At most 30 for each thing, step of difficulty and plain or not, from as many pieces and styles as there are."""
import sys, json, lzma, collections, os, random
sys.path.insert(0, os.path.expanduser('~/working_dir/work/learning-paths/counts'))
import scores; from notes import notes; from rhythm import hand, cross
# How often one must come in an extract: a pattern of whole bars once, the rest twice.
ONCE = {'tresillo', 'charleston', 'habanera', 'cinquillo', 'hemiola', 'hemiola8', 'son32', 'son23', 'rumba32', 'bossa', 'bigtriplets', 'syncopes', 'dotted'}
# The extracts leave out the words for the tempo: of 1,000 movements in the experts' scores (work/learning-paths/counts/tempo-words.py, 722 movements).
TEMPO = {'slower': 260.4, 'atempo': 159.3, 'faster': 49.9, 'waves': 49.9, 'alone': 49.9}
LEFT = {'Hymns', 'Four parts', 'Masses.scores', 'Parts.scores'}
def density(ns, bars):
    """The most notes that one hand strikes in a beat: a quarter, three eighths in 6/8 and the like."""
    most = 1
    for at, full, beats, unit in bars:
        beat = 3 * 1920 // unit if unit >= 8 and beats % 3 == 0 else 480
        most = max([most] + list(collections.Counter((h, (on - at) // beat) for on, h in {(n[0], n[3]) for n in ns} if at <= on < at + full).values()))
    return most
def count(part, parts, out):
    rows, last, t = [], None, None
    for f in scores.files():
        for x in scores.scores(f):
            if x['w']['style'] in LEFT or x['file'] in LEFT or hash_(x['w']['id']) % parts != part: continue
            if last != (f, x['work']): last = (f, x['work']); t = scores.texts(x['data'], x['w'])
            try: ns, bars, sharps = notes(t[x['line']])
            except Exception: continue
            hs = [hand([n for n in ns if n[3] == h], bars) for h in (0, 1)]
            # Swung where the page asks for it (tools/sight-reading/swing.py); in files without these marks, all eighths of jazz and blues.
            word = '' if ' swing="' in t[x['line']][:300] else '?' if x['w']['style'] == 'Jazz and blues' else None
            if word is not None:
                for h in hs: h['swing' + word] = h.get('eighths', 0); h['swingoff' + word] = h.get('offbeats', 0) + h.get('syncopes', 0)
            if len({b[2:] for b in bars}) > 1:
                for h in hs: h['changing'] = 2
            rows.append([f"{x['w']['id']}:{x['bar']}-{x['bars']}", x['w']['id'], x['w']['style'], round(x['levels'][sharps + 7], 1), dict(hs[0]), dict(hs[1]), collections.Counter('%dv%d' % c[:2] for c in cross(ns, bars)), sharps, density(ns, bars), '%d/%d' % x['metre']])
    json.dump(rows, open(out, 'w'))
def hash_(text): return sum(ord(c) * (i + 1) for i, c in enumerate(text))
def make(files, out, order):
    rows = [r for f in files for r in json.load(open(f))]; works = collections.defaultdict(set); all_ = {r[1] for r in rows}
    marked = any('swing' in h for r in rows for h in r[4:6])
    for h in (h for r in rows for h in r[4:6]):
        for k in ('swing', 'swingoff'):
            v = h.pop(k + '?', 0)
            if v and not marked: h[k] = v
    for r in rows:
        for k in {k for h in r[4:6] for k, v in h.items() if v} | set(r[6]): works[k].add(r[1])
    metres = collections.defaultdict(set)
    for r in rows: metres[r[1]].add(r[9])
    works['changing'] |= {w for w, m in metres.items() if len(m) > 1}
    use = TEMPO | {k: 1000 * len(v) / len(all_) for k, v in works.items()}
    twice = collections.Counter(r[0] for r in rows); found = collections.defaultdict(list)
    for r in rows:
        if twice[r[0]] > 1: continue
        inside = {k for h in r[4:6] for k, v in h.items() if v}
        for k in inside:
            least = 1 if k in ONCE else 2; bits = sum(1 << n for n in (0, 1) if r[4 + n].get(k, 0) >= least)
            if bits: found[k].append([r[0], r[3], bits, int(not r[6] and all(use[o] >= use[k] for o in inside)), r[7], r[8], r[1], r[2]])
        for k, n in r[6].items():
            if n >= 2: found[k].append([r[0], r[3], 3, int(len(r[6]) == 1), r[7], r[8], r[1], r[2]])
    dice = random.Random(7); real = {}
    for k, own in found.items():
        dice.shuffle(own); groups = collections.defaultdict(list)
        for r in own: groups[min(9, max(1, int(r[1]))), r[3]].append(r)
        rows_ = []
        for g in groups.values():
            work, style, line = collections.Counter(), collections.Counter(), []
            for r in g: work[r[6]] += 1; style[r[7], work[r[6]]] += 1; line.append((work[r[6]], style[r[7], work[r[6]]], r))
            rows_ += [r[:6] for *_, r in sorted(line, key=lambda o: o[:2])[:30]]
        if len(rows_) >= 12: real[k] = sorted(rows_, key=lambda r: r[1])
    open(out, 'wb').write(lzma.compress(json.dumps(real, separators=(',', ':')).encode(), format=lzma.FORMAT_XZ, check=lzma.CHECK_CRC32))
    words = [f'{k} {v:.1f}' for k, v in sorted(use.items(), key=lambda o: -o[1])]; lines, line = [], ''
    for w in words:
        if len(line) + len(w) > 170: lines.append(line.rstrip()); line = ''
        line += w + '; '
    open(order, 'w').write(f"/// How many of 1,000 pieces have a rhythm, or so many notes of the right hand against so many of the left: counted in {len(all_):,} pieces of the app by\n/// tools/make-rhythm.py, the changes of tempo in 722 movements.\n"
        'let rhythmUses = """\n    ' + '\n    '.join(lines + [line.rstrip('; ')]) + '\n    """\n\n/// What there are extracts of real pieces for.\nlet rhythmsInPieces: Set<String> = [' + ', '.join(f'"{k}"' for k in sorted(real, key=lambda k: -use[k])) + ']\n')
    print(len(rows), 'extracts,', len(all_), 'pieces,', os.path.getsize(out), 'bytes'); print({k: (round(use[k]), len(v), sum(r[3] for r in v), v[0][1], v[-1][1]) for k, v in sorted(real.items(), key=lambda o: -use[o[0]])})
if sys.argv[1] == 'count': count(int(sys.argv[2]), int(sys.argv[3]), sys.argv[4])
else: make(sys.argv[2:-2], *sys.argv[-2:])
