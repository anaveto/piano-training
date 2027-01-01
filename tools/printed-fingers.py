#!/usr/bin/env python3
"""The fingers that are printed in the scores behind the app's extracts: printed-fingers.py SOURCES.tsv OUT.json, for tools/count-fingers.swift.
SOURCES.tsv: a line for each piece, its id in the .scores files <tab> its score (.mxl, .musicxml or .xml). SCORES names the folder of the .scores files, with / at its end; those of singers left out.
Out: {extract id: [[tick from the extract's first bar, 480 to a quarter, key, staff 0 or 1, finger], ...]}. As many numbers as a chord has notes are given out by pitch, the right hand upwards, the left one
downwards; fewer or more, and a change of finger on a held key, do not say which note is meant and are left out."""
import sys, re, io, json, zipfile, lzma, struct, glob, os, collections, xml.etree.ElementTree as ET
STEP = dict(zip('CDEFGAB', (0, 2, 4, 5, 7, 9, 11)))

def extracts(path):
    d = open(path, 'rb').read(); n, off, length = struct.unpack('<III', d[4:16]); works = json.loads(lzma.decompress(d[off:off + length]))
    for i in range(n):
        b = d[16 + 28 * i:44 + 28 * i]; work, bar = struct.unpack('<HH', b[:4]); yield works[work]['id'], bar, b[8]

def read(path):
    b = open(path, 'rb').read()
    if path.endswith('.mxl'):
        z = zipfile.ZipFile(io.BytesIO(b)); b = z.read([x for x in z.namelist() if x.lower().endswith(('.xml', '.musicxml')) and 'META-INF' not in x][0])
    return ET.fromstring(b)

def bars(root):
    """Of each bar the numbers, [tick, key, staff, finger], and where each bar of a printed number begins in the list."""
    out, first, divisions = [], {}, 1; parts = root.findall('part')
    for i, m in enumerate(parts[0].findall('measure')):
        first.setdefault(m.get('number'), i); now, last, own = 0, 0, []; chord = []
        def close():
            marks = [f for n, _ in chord for f in n.iter('fingering')]; digits = re.findall('[1-5]', ' '.join(f.text or '' for f in marks))
            if not marks or re.search(r'[-–_(\[]', ' '.join(f.text or '' for f in marks)) or len(digits) != len(chord) or len(set(digits)) != len(digits): return
            keys = sorted((STEP[n.findtext('pitch/step')] + int(float(n.findtext('pitch/alter') or 0)) + 12 * (int(n.findtext('pitch/octave')) + 1), t, int(n.findtext('staff') or 1) - 1) for n, t in chord)
            if len({k[2] for k in keys}) > 1 or keys[0][2] > 1: return
            for (key, tick, staff), d in zip(keys, sorted(digits, reverse=keys[0][2] == 1)): own.append([tick, key, staff, int(d)])
        for e in m:
            if e.tag == 'attributes' and e.find('divisions') is not None: divisions = float(e.findtext('divisions'))
            elif e.tag == 'backup': now -= float(e.findtext('duration')) * 480 / divisions
            elif e.tag == 'forward': now += float(e.findtext('duration')) * 480 / divisions
            elif e.tag == 'note':
                if e.find('grace') is not None: continue
                at = last if e.find('chord') is not None else now
                if e.find('chord') is None: close(); chord = []; last = now; now += float(e.findtext('duration') or 0) * 480 / divisions
                if e.find('pitch') is not None: chord.append((e, round(at)))
        close(); out.append((own, max([now] + [0])))
    return out, first

sources = dict(l.rstrip('\n').split('\t') for l in open(sys.argv[1], encoding='utf8')); found, broken, pieces = {}, collections.Counter(), {}
for path in sorted(glob.glob(os.environ['SCORES'] + '*.scores')):
    for work, bar, count in extracts(path):
        if work not in sources: continue
        if work not in pieces:
            try: pieces[work] = bars(read(sources[work]))
            except Exception as e: broken[type(e).__name__] += 1; pieces[work] = None
        if not pieces[work]: continue
        all_, first = pieces[work]; start = first.get(str(bar), bar - 1); own, tick = [], 0
        for numbers, length in all_[start:start + count]: own += [[t + round(tick), k, s, f] for t, k, s, f in numbers]; tick += length
        if len(own) > 2: found[f'{work}:{bar}-{count}'] = own
json.dump(found, open(sys.argv[2], 'w'))
print(len(sources), 'pieces with a score,', sum(1 for p in pieces.values() if p), 'read,', dict(broken), 'not;', len(found), 'extracts with three printed fingers or more,', sum(map(len, found.values())), 'fingers')
