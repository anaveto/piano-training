#!/usr/bin/env python3
"""Where the words of the whole scores stand in the extracts, which have none themselves.
  all-words.py COUNTS SCORES SOURCES.json OUT.json
COUNTS: the folder with scores.py; SCORES: the one with the .scores files; SOURCES.json: [{"id", "path", "sings"}, ...], the MusicXML file of each piece.
OUT.json: {extract id: [[tick, text], ...]}. An extract whose notes are not all found at its place in the score is left out."""
import sys, json, os
counts, folder, sources, out = sys.argv[1:]; os.environ['SCORES'] = os.path.join(folder, '')
sys.path.insert(0, counts); sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), 'sight-reading'))
import scores, extracts
from notes import notes
pieces = {p['id']: p for p in json.load(open(sources))}; rows, wrong = {}, 0
for f in scores.files():
    last = None
    for x in scores.scores(f):
        if x['w']['id'] not in pieces: continue
        if last != x['work']:
            last, own = x['work'], []
            try: score = extracts.Score(pieces[x['w']['id']]['path'], pieces[x['w']['id']].get('sings', False))
            except Exception: score = None; continue
            t = scores.texts(x['data'], x['w']); own = sorted(set(score.words)); place = {}
            for i in range(len(score.bars)): place.setdefault(score.number(i), i)
            heard = {(i.start, extracts.midi(n)) for i in score.items if i.sounds and not i.grace for n in i.notes}
        if score is None or not own or x['bar'] not in place: continue
        ns, bars, _ = notes(t[x['line']]); first = bars[0][1] if bars[0][1] < 1920 * bars[0][2] / bars[0][3] else 0
        a, long = score.bars[place[x['bar']]]['start'] - first, sum(b[1] for b in bars); inside = [[k - a, s] for k, s in own if a <= k < a + long]
        if not inside: continue
        if not all((a + n[0], n[2]) in heard for n in ns): wrong += 1; continue
        rows[f"{x['w']['id']}:{x['bar']}-{x['bars']}"] = inside
json.dump(rows, open(out, 'w'), ensure_ascii=False); print(len(rows), 'extracts with words,', wrong, 'not found')
