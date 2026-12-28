#!/usr/bin/env python3 -I
"""The whole scores of the app as plain lists, for make-piece-passages.py, so that they are read once.
  read-pieces.py OUT.json.xz FILE.pieces...
OUT: [{"id", "title", "composer", "bars": [{"ticks", "sharps", "time", "marks", "notes": [[on, ticks, key, step, staff, voice, tied]], "words"}, ...]}, ...]; 480 ticks to a quarter, one bar for each measure of the file."""
import os, sys, struct, json, lzma, collections
import xml.etree.ElementTree as ET
STEPS = dict(C=0, D=1, E=2, F=3, G=4, A=5, B=6); SEMIS = [0, 2, 4, 5, 7, 9, 11]
def pieces(path):
    data = open(path, 'rb').read(); size = struct.unpack('<I', data[4:8])[0]; rows = json.loads(data[8:8 + size])
    for r in rows: yield dict(r, id=os.path.basename(path).split('.')[0] + '/' + r['id']), lzma.decompress(data[r['offset']:r['offset'] + r['length']])
def read(text):
    root = ET.fromstring(text); parts = root.findall('part'); divisions = [1] * len(parts); sharps, time, out = 0, [4, 4], []
    for number, measures in enumerate(zip(*[p.findall('measure') for p in parts])):
        bar = dict(marks=[], notes=[], words=[]); far = 0
        for p, measure in enumerate(measures):
            now = last = 0
            for e in measure:
                if e.tag == 'attributes':
                    divisions[p] = int(e.findtext('divisions') or divisions[p]); f = e.findtext('key/fifths')
                    if f is not None: sharps = int(f)
                    if e.findtext('time/beats') and e.findtext('time/beats').isdigit(): time = [int(e.findtext('time/beats')), int(e.findtext('time/beat-type'))]
                elif e.tag in ('backup', 'forward'): now += round(480 * int(e.findtext('duration')) / divisions[p]) * (-1 if e.tag == 'backup' else 1)
                elif e.tag == 'barline':
                    r, style = e.find('repeat'), e.findtext('bar-style')
                    if r is not None: bar['marks'].append('opens' if r.get('direction') == 'forward' else 'closes')
                    elif style in ('light-light', 'light-heavy') and e.get('location') != 'left': bar['marks'].append('double')
                    if e.find('ending') is not None and e.find('ending').get('type') == 'start': bar['marks'].append('ending' + (e.find('ending').get('number') or '1'))
                elif e.tag == 'direction':
                    for w in e.iter('words'):
                        if w.text and w.text.strip(): bar['words'].append([max(0, now), w.text.strip()[:60]])
                elif e.tag == 'note':
                    if e.find('grace') is not None: continue
                    ticks = round(480 * int(e.findtext('duration') or 0) / divisions[p]); chord = e.find('chord') is not None; on = last if chord else now
                    if not chord: last, now = now, now + ticks
                    far = max(far, now); pitch = e.find('pitch')
                    if pitch is None or e.find('cue') is not None or not ticks: continue
                    step, alter, octave = STEPS[pitch.findtext('step')], round(float(pitch.findtext('alter') or 0)), int(pitch.findtext('octave'))
                    bar['notes'].append([on, ticks, 12 * (octave + 1) + SEMIS[step] + alter, 7 * octave + step, (int(e.findtext('staff') or 1) - 1) if len(parts) == 1 else min(p, 1), int(e.findtext('voice') or 1), int(any(t.get('type') == 'stop' for t in e.findall('tie')))])
        bar.update(ticks=far, sharps=sharps, time=time[:]); bar['notes'].sort(); bar['marks'] = sorted(set(bar['marks'])); out.append(bar)
    return out
def main(out_path, *paths):
    out, why = [], collections.Counter()
    for path in paths:
        for r, text in pieces(path):
            try: out.append(dict(id=r['id'], title=r['title'], composer=r['composer'], bars=read(text)))
            except Exception as e: why[type(e).__name__ + str(e)[:40]] += 1
    lzma.open(out_path, 'wt', preset=1).write(json.dumps(out, ensure_ascii=False, separators=(',', ':'))); print(len(out), 'pieces,', sum(len(p['bars']) for p in out), 'bars; not read:', why.most_common(5))
if __name__ == '__main__': main(*sys.argv[1:])
