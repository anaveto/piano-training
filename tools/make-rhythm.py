#!/usr/bin/env python3
"""Which extracts of real pieces have which rhythm, for Rhythm: Real.rhythms, and how often each rhythm occurs: PianoTraining/RhythmOrder.swift.
  make-rhythm.py count PART PARTS OUT.json          one part of the extracts of the app
  make-rhythm.py words SOURCES.json OUT.json        where the whole pieces of these extracts ask for a ritardando, an accelerando and the first tempo again
  make-rhythm.py make OUT.json... Real.rhythms RhythmOrder.swift
  make-rhythm.py keep OLD.rhythms NEW.rhythms       the same without the extracts that have left the app's files
  make-rhythm.py find SOURCES.json OUT.json         the bars of whole pieces that have seven to a beat, a hand with 5 to 11 notes against the other one, or another metre than the
                                                    bar before: sources for tools/sight-reading/make-extracts.py, which leaves out by its own rules what cannot be cut
Counted by work/learning-paths/counts/rhythm.py, without hymns and music for four voices. The file: JSON, LZMA. {"triplets": [...], "3v2": [...]}, each entry [extract id, level 1 to 10,
hands that have it (1 right, 2 left), plain, signature (sharps, or flats below 0), notes of one hand in a beat at most, 240 where 9/8 has beats of two and of three eighths, else 0, changes of the tempo]: plain is 1 when nothing
stands beside it that occurs less often; the changes are [[tick, "rit.", "accel." or "a tempo"], ..., [ticks of the extract]], only for the changes of tempo.
A ratio is named by the right hand first. At most 30 for each thing, step of difficulty and plain or not, from as many pieces and styles as there are."""
import sys, json, lzma, collections, os, random, re
sys.path.insert(0, os.path.expanduser('~/working_dir/work/learning-paths/counts'))
import scores; from notes import notes, uneven; from rhythm import hand, cross
# How often one must come in an extract: a pattern of whole bars once, the rest twice.
ONCE = {'tresillo', 'charleston', 'habanera', 'cinquillo', 'hemiola', 'hemiola8', 'son32', 'son23', 'rumba32', 'bossa', 'bigtriplets', 'syncopes', 'dotted'}
# The extracts leave out the words for the tempo: of 1,000 movements in the experts' scores (work/learning-paths/counts/tempo-words.py, 722 movements).
TEMPO = {'slower': 260.4, 'atempo': 159.3, 'faster': 49.9, 'waves': 49.9, 'alone': 49.9}
# What asks for them, and what an extract is good for by the words in it.
WORDS = [('a tempo', r'\ba[\s\xa0]+tempo\b|tempo\s*(i|1|primo)\b|au mouv'), ('accel.', r'\b(accel|accelerando|string|stringendo|affrettando)\b'),
         ('rit.', r'\b(rit|ritard|ritardando|ritenuto|riten|rall|rallentando|allarg|allargando|calando|slentando|c[ée]dez)\b')]
CHANGES = {('rit.',): 'slower', ('accel.',): 'faster', ('rit.', 'a tempo'): 'atempo', ('accel.', 'rit.'): 'waves'}
# Cut around the bars that `find` found: they do not say how often a rhythm occurs.
CHOSEN = {'Rhythms.scores'}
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
            twos = uneven(t[x['line']]); hs = [hand([n for n in ns if n[3] == h], bars, twos) for h in (0, 1)]
            # Swung where the page asks for it (tools/sight-reading/swing.py); in files without these marks, all eighths of jazz and blues.
            word = '' if ' swing="' in t[x['line']][:300] else '?' if x['w']['style'] == 'Jazz and blues' else None
            if word is not None:
                for h in hs: h['swing' + word] = h.get('eighths', 0); h['swingoff' + word] = h.get('offbeats', 0) + h.get('syncopes', 0)
            if len({b[2:] for b in bars}) > 1:
                for h in hs: h['changing'] = 2
            # 9/8 as 2+2+2+3, also where a bar of three beats ends it: its tempo is that of the quarters.
            pulse = 240 if len(twos) > 1 else 0
            if len(twos) > 1:
                for h in hs:
                    for k in ('compound', 'compoundrests', 'compound16', 'siciliano', 'duplets'): h.pop(k, 0)
            rows.append([f"{x['w']['id']}:{x['bar']}-{x['bars']}", x['w']['id'], x['w']['style'], round(x['levels'][sharps + 7], 1), dict(hs[0]), dict(hs[1]), collections.Counter('%dv%d' % c[:2] for c in cross(ns, bars)), sharps, density(ns, bars), '%d/%d' % x['metre'], pulse, sum(b[1] for b in bars), x['file'] in CHOSEN])
    json.dump(rows, open(out, 'w'))
def whole(piece):
    sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), 'sight-reading')); import extracts
    try: return extracts.Score(piece['path'], piece.get('sings', False)), extracts
    except Exception as e: print('left out:', piece['title'], '-', e, flush=True); return None, None
def find(sources, out):
    had = collections.defaultdict(list); rows = []
    for f in scores.files():
        for x in scores.scores(f): had[x['w']['id']].append([x['bar'], x['bars']])
    for piece in json.load(open(sources)):
        score, extracts = whole(piece)
        if score is None: continue
        inside, bars, place = collections.defaultdict(list), collections.defaultdict(list, piece.get('bars', {})), {b['start']: i for i, b in enumerate(score.bars)}
        for i in score.items:
            if i.sounds and not i.grace and not i.notes[0].get('small'): inside[place[score.bar(i.start)['start']]] += [(i.start, i.end, extracts.midi(n), int(n.findtext('staff') or 1) - 1) for n in i.notes]
        for number, ns in inside.items():
            bar = score.bars[number]; own = [(bar['start'], bar['length'], *bar['metre'])]
            for h in (0, 1): bars['sevens'] += [number] * hand([n for n in ns if n[3] == h], own)['sevens']
            for right, left, *_ in cross(ns, own):
                if 5 <= max(right, left) <= 11: bars[f'{right}v{left}'].append(number)
        for i, (x, y) in enumerate(zip(score.bars, score.bars[1:])):
            if x['metre'] != y['metre']: bars['changing'] += [i, i + 1]
        bars = {k: sorted(v) for k, v in bars.items() if v}
        if bars: rows.append(piece | dict(bars=bars, had=had[piece['id']])); print(piece['composer'], '|', piece['title'], '|', {k: len(v) for k, v in bars.items()}, flush=True)
    json.dump(rows, open(out, 'w'), ensure_ascii=False)
def words(sources, out):
    pieces, rows, wrong = {p['id']: p for p in json.load(open(sources))}, {}, 0
    for f in scores.files():
        last = None
        for x in scores.scores(f):
            if x['w']['id'] not in pieces or x['w']['style'] in LEFT: continue
            if last != x['work']:
                last = x['work']; score, extracts = whole(pieces[x['w']['id']]); own = []; t = scores.texts(x['data'], x['w'])
                if score is None: continue
                for tick, text in sorted(set(score.words)):
                    # What comes first in the text: "rit. - - a tempo" in one line has its second word nowhere.
                    kinds = sorted((m.start(), kind) for kind, w in WORDS if (m := re.search(w, text, re.I)))
                    if kinds and (not own or own[-1][1] != kinds[0][1]): own.append((tick, kinds[0][1]))
                place = {}
                for i in range(len(score.bars)): place.setdefault(score.number(i), i)
                heard = {(i.start, extracts.midi(n)) for i in score.items if i.sounds and not i.grace for n in i.notes}
            if score is None or not own or x['bar'] not in place: continue
            ns, bars, _ = notes(t[x['line']]); first = bars[0][1] if bars[0][1] < 1920 * bars[0][2] / bars[0][3] else 0
            a, long = score.bars[place[x['bar']]]['start'] - first, sum(b[1] for b in bars); inside = [[tick - a, kind] for tick, kind in own if a <= tick < a + long]
            if not inside: continue
            # The same notes at the same places, or the bars have other numbers.
            if not all((a + n[0], n[2]) in heard for n in ns): wrong += 1; continue
            # With the notes that begin after the word, up to the next one, and the bars that it has.
            struck = {n[0] for n in ns}; until = [tick for tick, _ in inside[1:]] + [long]
            inside = [[tick, kind, sum(tick < on < to for on in struck), next(b[1] and (to - tick) / b[1] for b in reversed(bars) if b[0] <= tick)] for (tick, kind), to in zip(inside, until)]
            rows[f"{x['w']['id']}:{x['bar']}-{x['bars']}"] = inside + [[long]]
    json.dump(rows, open(out, 'w')); print(len(rows), 'extracts with words for the tempo;', wrong, 'elsewhere in their piece')
def change(row):
    """What of Rhythm an extract with these words is for: "slower" and the like, or nothing: a change is heard over four beats and two notes after the word, the first tempo over a whole bar and one note."""
    *own, (end,) = row; own = [w for w in own if w[1] != 'a tempo' or w is not own[0]]
    until = [w[0] for w in own[1:]] + [end]
    if any(w[2] < 1 or w[3] < 1 if w[1] == 'a tempo' else w[2] < 2 or to - w[0] < 1920 for w, to in zip(own, until)): return None, None
    return CHANGES.get(tuple(w[1] for w in own)), [w[:2] for w in own] + [[end]]
def hash_(text): return sum(ord(c) * (i + 1) for i, c in enumerate(text))
def make(files, out, order):
    read = [json.load(open(f)) for f in files]; tempi = {k: v for x in read if isinstance(x, dict) for k, v in x.items()}; rows = [r for x in read if isinstance(x, list) for r in x]; works = collections.defaultdict(set); usual = [r for r in rows if not r[12]]; all_ = {r[1] for r in usual}
    marked = any('swing' in h for r in rows for h in r[4:6])
    for h in (h for r in rows for h in r[4:6]):
        for k in ('swing', 'swingoff'):
            v = h.pop(k + '?', 0)
            if v and not marked: h[k] = v
    for r in usual:
        for k in {k for h in r[4:6] for k, v in h.items() if v} | set(r[6]): works[k].add(r[1])
    metres = collections.defaultdict(set)
    for r in usual: metres[r[1]].add(r[9])
    works['changing'] |= {w for w, m in metres.items() if len(m) > 1}
    use = TEMPO | {k: 1000 * len(v) / len(all_) for k, v in works.items()}
    twice = collections.Counter(r[0] for r in rows); found, once = collections.defaultdict(list), collections.defaultdict(list)
    for r in rows:
        if twice[r[0]] > 1: continue
        inside = {k for h in r[4:6] for k, v in h.items() if v}
        # A metre that changes comes only where it is asked for.
        changes = 'changing' in inside
        for k in {'changing'} if changes else inside:
            least = 1 if k in ONCE else 2; bits = sum(1 << n for n in (0, 1) if r[4 + n].get(k, 0) >= least)
            (found if bits else once)[k].append([r[0], r[3], bits or sum(1 << n for n in (0, 1) if r[4 + n].get(k, 0)), int(not r[6] and all(use[o] >= use[k] for o in inside)), r[7], r[8], r[10], [], r[1], r[2]])
        for k, n in r[6].items():
            if not changes: (found if n >= 2 else once)[k].append([r[0], r[3], 3, int(len(r[6]) == 1), r[7], r[8], r[10], [], r[1], r[2]])
        # Swung eighths and a tempo that changes are not judged together.
        kind, change_ = change(tempi[r[0]]) if r[0] in tempi and not changes and not inside & {'swing', 'swingoff'} else (None, None)
        if kind:
            for k in (kind, 'alone'): found[k].append([r[0], r[3], 3, int(not r[6] and r[8] <= 4), r[7], r[8], r[10], change_, r[1], r[2]])
    # What is rare may stand in an extract only once.
    for k, own in once.items():
        if len(found[k]) < 30: found[k] += own
    dice = random.Random(7); real = {}
    for k, own in found.items():
        dice.shuffle(own); groups = collections.defaultdict(list)
        for r in own: groups[min(9, max(1, int(r[1]))), r[3]].append(r)
        rows_ = []
        for g in groups.values():
            work, style, line = collections.Counter(), collections.Counter(), []
            for r in g: work[r[8]] += 1; style[r[9], work[r[8]]] += 1; line.append((work[r[8]], style[r[9], work[r[8]]], r))
            rows_ += [r[:8] if r[7] else r[:7] if r[6] else r[:6] for *_, r in sorted(line, key=lambda o: o[:2])[:30]]
        # Another one can follow; of what is rare a few are better than none.
        if len(rows_) >= 3: real[k] = sorted(rows_, key=lambda r: r[1])
    open(out, 'wb').write(lzma.compress(json.dumps(real, separators=(',', ':')).encode(), format=lzma.FORMAT_XZ, check=lzma.CHECK_CRC32))
    words = [f'{k} {v:.1f}' for k, v in sorted(use.items(), key=lambda o: -o[1])]; lines, line = [], ''
    for w in words:
        if len(line) + len(w) > 170: lines.append(line.rstrip()); line = ''
        line += w + '; '
    open(order, 'w').write(f"/// How many of 1,000 pieces have a rhythm, or so many notes of the right hand against so many of the left: counted in {len(all_):,} pieces of the app by\n/// tools/make-rhythm.py, the changes of tempo in 722 movements.\n"
        'let rhythmUses = """\n    ' + '\n    '.join(lines + [line.rstrip('; ')]) + '\n    """\n\n/// What there are extracts of real pieces for.\nlet rhythmsInPieces: Set<String> = [' + ', '.join(f'"{k}"' for k in sorted(real, key=lambda k: -use[k])) + ']\n/// Those that only one hand has there: 0 the right one, 1 the left one.\nlet rhythmsOfOneHand: [String: Int] = [' + (', '.join(f'"{k}": {own.pop() - 1}' for k in sorted(real, key=lambda k: -use[k]) if len(own := {r[2] for r in real[k]}) == 1 and own != {3}) or ':') + ']\n')
    print(len(rows), 'extracts,', len(all_), 'pieces,', os.path.getsize(out), 'bytes'); print({k: (round(use[k]), len(v), sum(r[3] for r in v), v[0][1], v[-1][1]) for k, v in sorted(real.items(), key=lambda o: -use[o[0]])})
def keep(old, new):
    there = {f"{x['w']['id']}:{x['bar']}-{x['bars']}" for f in scores.files() for x in scores.scores(f)}
    real = json.loads(lzma.decompress(open(old, 'rb').read())); left = {k: [r for r in v if r[0] in there] for k, v in real.items()}
    open(new, 'wb').write(lzma.compress(json.dumps(left, separators=(',', ':')).encode(), format=lzma.FORMAT_XZ, check=lzma.CHECK_CRC32))
    print(sum(map(len, real.values())), 'entries,', sum(map(len, left.values())), 'stay; the fewest:', sorted((len(v), k) for k, v in left.items())[:6])
if sys.argv[1] == 'count': count(int(sys.argv[2]), int(sys.argv[3]), sys.argv[4])
elif sys.argv[1] in ('find', 'words'): (find if sys.argv[1] == 'find' else words)(*sys.argv[2:4])
elif sys.argv[1] == 'keep': keep(*sys.argv[2:4])
else: make(sys.argv[2:-2], *sys.argv[-2:])
