#!/usr/bin/env python3
"""Passages for what the hand has to do: where a note wants to go, how an ornament is played, what a sign or a word asks for.
  make-hand-passages.py SCORES Theory.passages WORDS.json Hands.passages USES.json
SCORES: the folder with the .scores files; WORDS.json: {extract id: [[tick, text], ...]}, the words of the whole pieces laid on their extracts (all-words.py).
USES.json: in how many of 1,000 pieces an extract has each thing. The file: JSON, LZMA, {"goes": [...], "ornament": [...], "sign": [...], "word": [...]}; entries begin
[extract id, level 1 to 10, minor, from, to, name, ...]. A note is named by its staff and by its place among those of its hand that begin with it, from the lowest up."""
import sys, os, json, lzma, collections, re, random, importlib.util
os.environ['SCORES'] = os.path.join(sys.argv[1], '')
sys.path.insert(0, os.path.expanduser('~/working_dir/work/learning-paths/counts'))
import xml.etree.ElementTree as ET
from scores import files, scores, texts
spec = importlib.util.spec_from_file_location('hand_words', os.path.join(os.path.dirname(os.path.abspath(__file__)), 'hand-words.py')); hands = importlib.util.module_from_spec(spec); spec.loader.exec_module(hands)
FIFTHS = {f: (7 * f) % 12 for f in range(-7, 8)}
SKIPPED = {'Hymns', 'Four parts', 'Choir', 'Masses', 'Renaissance'}
SIGNS = {'staccato': 'staccato', 'accent': 'accent', 'tenuto': 'tenuto', 'fermata': 'fermata', 'staccatissimo': 'staccatissimo', 'strong-accent': 'strong-accent', 'detached-legato': 'detached-legato', 'breath-mark': 'breath-mark', 'caesura': 'caesura'}
def read(text):
    """The notes with their voices and what stands at them, and the dynamics by their ticks."""
    root = ET.fromstring(text); out, loud, wedges, pedals, at = [], [], [], [], 0; fifths = int(root.findtext('.//key/fifths'))
    for bar in root.find('part').findall('measure'):
        now = last = far = 0; small = []
        for e in bar:
            if e.tag == 'direction':
                for d in e.iter('dynamics'):
                    if len(d): loud.append((at + now, d[0].tag))
                for w in e.iter('wedge'): wedges.append((at + now, w.get('type')))
                for p in e.iter('pedal'): pedals.append((at + now, p.get('type')))
            elif e.tag in ('backup', 'forward'): now += int(e.findtext('duration')) * (-1 if e.tag == 'backup' else 1)
            elif e.tag == 'note':
                if e.find('grace') is not None:
                    if e.find('pitch') is not None: small.append((int(e.get('key')), int(e.findtext('staff') or 1) - 1, e.findtext('voice'), e.find('grace').get('slash') == 'yes', e.find('chord') is not None))
                    continue
                d = int(e.findtext('duration') or 0); on = last if e.find('chord') is not None else now
                if e.find('chord') is None: last, now = now, now + d
                if e.find('pitch') is None or not d or e.find('cue') is not None: far = max(far, now); continue
                ties = {t.get('type') for t in e.findall('tie')}; marks = {x.tag for part in ('articulations', 'ornaments', 'technical') for x in e.findall(f'notations/{part}/*')} | {x.tag for x in e.findall('notations/*')}
                own = dict(on=at + on, off=at + on + d, key=int(e.get('key')), staff=int(e.findtext('staff') or 1) - 1, voice=e.findtext('voice'), tied='stop' in ties, marks=marks, above=[(m.text, m.get('placement')) for m in e.findall('notations/ornaments/accidental-mark')], small=[])
                if e.find('chord') is None: own['small'] = [s for s in small if s[1:3] == (own['staff'], own['voice'])]; small = [s for s in small if s[1:3] != (own['staff'], own['voice'])]
                out.append(own)
            far = max(far, now)
        at += far
    return out, loud, wedges, pedals, fifths, at
def rank(ns, n): return sorted({m['key'] for m in ns if m['on'] == n['on'] and m['staff'] == n['staff']}).index(n['key'])
def goes(row, ns, base):
    """Of a dominant and its goal the notes that have a place to go, and go there: (name, note, steps)."""
    id, level, minor, start, stop, letter, semis, kind, name, *_ = row; goal = (base + semis) % 12
    if name[0] == 'V': tones = {'leading': 11, 'seventh': 5}
    else: tones = {'leading': 11, 'seventh': 5, 'ninth': 8}
    for what, off in tones.items():
        pc = (goal + off) % 12
        for n in (n for n in ns if n['key'] % 12 == pc and n['on'] < stop and abs(n['off'] - stop) <= 20 and n['on'] >= start - 1):
            after = [m for m in ns if m['on'] == stop and not m['tied'] and m['staff'] == n['staff'] and m['voice'] == n['voice']]
            steps = {'leading': (1,), 'seventh': (-1, -2), 'ninth': (-1, -2)}[what]
            hit = [m['key'] - n['key'] for m in after if m['key'] - n['key'] in steps]
            # No second voice doubles it and goes elsewhere: the ear would have two answers.
            if hit and sum(m['key'] % 12 == pc and abs(m['off'] - stop) <= 20 for m in ns) == 1: yield what, n, hit[0]
def main(folder, passages, words, out_path, uses):
    theory = json.loads(lzma.open(passages).read()); words = json.load(open(words)); leads = collections.defaultdict(list); random.seed(37)
    for r in theory['lead']: leads[r[0]].append(r)
    out, pieces, all_pieces, worded = collections.defaultdict(list), collections.defaultdict(set), set(), set()
    for f in files():
        last = None
        if os.path.basename(f) in ('Masses.scores', 'Parts.scores'): continue
        for e in scores(f):
            if e['w'].get('style') in SKIPPED or e['w'].get('kind') in ('Hymn', 'Mass'): continue
            if e['work'] != last: last, t = e['work'], texts(e['data'], e['w'])
            id = f"{e['w']['id']}:{e['bar']}-{e['bars']}"
            try: ns, loud, wedges, pedals, fifths, end = read(t[e['line']])
            except Exception: continue
            level = round(e['levels'][fifths + 7], 1); minor = int(e['minor']); base = FIFTHS[fifths]; all_pieces.add(e['w']['id']); old = e['w'].get('style') == 'Baroque'
            def put(kind, name, *row): out[kind].append([id, level, minor, *row[:2], name, *row[2:]]); pieces[f'{kind}:{name}'].add(e['w']['id'])
            for r in leads.get(id, []):
                for what, n, step in goes(r, ns, base):
                    mode = 'minor' if r[13] else 'major'; other = '/' in re.sub('6/5|4/3|4/2|6/4', '', r[8])
                    put('goes', f"{'applied' if other else mode}:{what}", n['on'], r[4], n['staff'], rank(ns, n), step, r[10], r[11], r[12], r[13], r[8])
            starts = collections.Counter((n['on'], n['staff']) for n in ns)
            for n in ns:
                if n['tied']: continue
                place = (n['on'], n['off'], n['staff'], rank(ns, n)); single = starts[n['on'], n['staff']] == 1
                sign = [(m, p) for m, p in n['above']]
                for mark in ('trill-mark', 'mordent', 'inverted-mordent', 'turn', 'inverted-turn', 'delayed-turn'):
                    if mark in n['marks'] and single and len(n['marks'] & {'trill-mark', 'mordent', 'inverted-mordent', 'turn', 'inverted-turn', 'delayed-turn'}) == 1:
                        # Bach and his time begin a trill with the note above.
                        put('ornament', {'trill-mark': 'trill', 'inverted-mordent': 'short'}.get(mark, mark), *place, int(old), [{'sharp': 1, 'flat': -1, 'natural': 0}.get(m, 9) for m, p in sign if p != 'below'][:1], [{'sharp': 1, 'flat': -1, 'natural': 0}.get(m, 9) for m, p in sign if p == 'below'][:1])
                if 'arpeggiate' in n['marks'] and place[3] == 0 and 3 <= starts[n['on'], n['staff']] <= 5: put('ornament', 'rolled', *place)
                if len(n['small']) == 1 and single and n['small'][0][0] != n['key'] and abs(n['small'][0][0] - n['key']) <= 12: put('ornament', 'crushed' if n['small'][0][3] else 'leaning', *place, n['small'][0][0] - n['key'])
                if len(n['small']) in (2, 3) and single and not any(s[4] for s in n['small']): put('ornament', 'several', *place, [s[0] - n['key'] for s in n['small']])
                for mark in SIGNS:
                    if mark in n['marks'] and place[3] == starts[n['on'], n['staff']] - 1: put('sign', SIGNS[mark], *place)
            # High above the staff, or deep below it, an octave line spares the ledger lines: so many notes in a row lie there.
            for staff, name in ((0, '8va'), (1, '8vb')):
                run, runs = [], []
                for n in sorted((n for n in ns if n['staff'] == staff), key=lambda n: n['on']):
                    if n['key'] >= 79 if staff == 0 else n['key'] <= 41: run.append(n)
                    else: runs.append(run); run = []
                for run in runs + [run]:
                    if not run: continue
                    begin, far = run[0]['on'], max(n['off'] for n in run); inside = [n for n in ns if n['staff'] == staff and n['on'] < far and n['off'] > begin]
                    free = [n for n in run if not n['tied'] and starts[n['on'], staff] == 1]
                    if len({n['on'] for n in run}) >= 4 and len(inside) == len(run) and free and (max(n['key'] for n in run) >= 88 if staff == 0 else min(n['key'] for n in run) <= 31): n = free[len(free) // 2]; put('sign', name, n['on'], n['off'], staff, 0, begin, far)
            for tick, name in loud:
                if name in hands.LOUD and any(n['on'] == tick for n in ns): put('sign', name, tick, tick + 480)
            for tick, kind in wedges:
                if kind in ('crescendo', 'diminuendo'):
                    to = next((u for u, k in wedges if u > tick and k == 'stop'), None)
                    if to and to - tick >= 480: put('sign', kind, tick, to)
            if any(k == 'start' for _, k in pedals): tick = next(u for u, k in pedals if k == 'start'); put('sign', 'pedal', tick, min(end, next((u for u, k in pedals if u > tick and k in ('stop', 'change')), tick + 960)))
            if id in words:
                for tick, text in words[id]:
                    for name in hands.words(text):
                        if any(n['on'] == tick for n in ns): put('word', name, tick, min(end, tick + 480), text.strip())
            if id in words: worded.add(e['w']['id'])
    # In a collection of several pieces one name can stand for more than one extract: those are left out.
    names = collections.Counter(f"{e['w']['id']}:{e['bar']}-{e['bars']}" for f in files() for e in scores(f))
    for kind in out: out[kind] = [r for r in out[kind] if names[r[0]] == 1]
    # One of each piece first, over all levels; at most so many of a kind.
    kept = {}
    for kind, rows in out.items():
        by = collections.defaultdict(list); kept[kind] = []
        for r in rows: by[r[5]].append(r)
        for name, own in by.items():
            turns = collections.defaultdict(list); random.shuffle(own)
            for r in own: turns[r[0].split(':')[0]].append(r)
            first = [r for n in range(3) for r in (x[n] for x in turns.values() if n < len(x))]; steps = collections.defaultdict(list)
            for r in first: steps[int(r[1])].append(r)
            kept[kind] += [r for s in steps.values() for r in s[:25]]
        kept[kind].sort(key=lambda r: (r[5], r[1], r[0]))
    open(out_path, 'wb').write(lzma.compress(json.dumps(kept, ensure_ascii=False, separators=(',', ':')).encode(), preset=9))
    # Words are kept in the whole pieces alone: of those that were read.
    json.dump({k: round(1000 * len(v) / (len(worded) if k.startswith('word:') else len(all_pieces)), 1) for k, v in pieces.items()}, open(uses, 'w'), ensure_ascii=False, indent=0)
    print(len(all_pieces), 'pieces,', len(worded), 'with their words;', {k: len(v) for k, v in kept.items()}, os.path.getsize(out_path), 'bytes')
    for kind, rows in kept.items(): print(kind, [(k, v, len(pieces[f'{kind}:{k}'])) for k, v in collections.Counter(r[5] for r in rows).most_common()])
if __name__ == '__main__': main(*sys.argv[1:])
