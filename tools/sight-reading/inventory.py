# inventory.py BOOK: what stands in the exercises, before the bank is made
import collections, glob, json, os, re, sys
import xml.etree.ElementTree as ET
from fractions import Fraction as F
C = collections.Counter
tags, notations, directions, keys, metres, tempos, parts, bars, upbeats, durations, voices, odd, clefs = (C() for _ in range(13))
for path in sorted(glob.glob(os.path.join(sys.argv[1], '*.musicxml'))):
    name = os.path.basename(path)[:-9]
    root = ET.parse(path).getroot(); info = json.load(open(path[:-9] + '.json'))
    grade = info['grade']
    keys[info['title'].split(' - ')[0]] += 1; parts[len(root.findall('part'))] += 1
    metre = None; count = 0; div = 1
    for part in root.findall('part'):
        for index, bar in enumerate(part.findall('measure')):
            count += 1
            for a in bar.findall('attributes'):
                if a.find('divisions') is not None: div = int(a.findtext('divisions'))
                if a.find('time') is not None:
                    new = a.findtext('time/beats') + '/' + a.findtext('time/beat-type')
                    if metre and new != metre: odd[f'metre change'] += 1; print(name, 'bar', index + 1, metre, '->', new)
                    metre = new
                if a.find('key') is not None and index: odd['key change'] += 1; print(name, 'key change in bar', index + 1)
                for c in a.findall('clef'): clefs[(c.get('number'), c.findtext('sign'), c.findtext('line'), index > 0)] += 1
            t = longest = 0
            for e in bar:
                tags[e.tag] += 1
                if e.tag == 'note':
                    if e.find('grace') is not None: odd['grace'] += 1; print(name, 'grace'); continue
                    d = F(int(e.findtext('duration')), div); durations[(d, e.find('time-modification') is not None)] += 1
                    voices[(grade, e.findtext('staff'), e.findtext('voice'))] += 1
                    if e.find('chord') is None: t += d
                    else: odd[f'chord tag grade {grade}'] += 1
                    longest = max(longest, t)
                    for n in e.findall('notations'):
                        for x in n: notations[x.tag] += 1
                    if e.find('rest') is not None and e.get('print-object') == 'no': odd['hidden rest'] += 1
                    if e.find('pitch') is not None and e.get('print-object') == 'no': odd['hidden note'] += 1; print(name, 'hidden note')
                elif e.tag == 'backup': t -= F(int(e.findtext('duration')), div)
                elif e.tag == 'forward': t += F(int(e.findtext('duration')), div); longest = max(longest, t)
                elif e.tag == 'direction':
                    for x in e.findall('direction-type/*'): directions[x.tag + ':' + (x.text or '').strip()[:20]] += 1
            b, u = map(int, metre.split('/'))
            if index == 0: upbeats[(metre, str(longest))] += 1
            elif longest != F(4 * b, u) and index < len(part.findall('measure')) - 1: odd['short inner bar'] += 1; print(name, 'bar', index + 1, metre, 'has', longest)
    metres[metre] += 1; bars[count] += 1; tempos[(metre, info['tempo'])] += 1
for label, c in (('tags', tags), ('notations', notations), ('directions', directions), ('keys', keys), ('metres', metres), ('tempos', tempos), ('parts', parts), ('bars', bars),
                 ('first bar', upbeats), ('durations', {f'{k[0]}{"t" if k[1] else ""}': v for k, v in durations.items()}), ('voices', voices), ('odd', odd), ('clefs', clefs)):
    print(f'{label}:', ', '.join(f'{k}: {v}' for k, v in sorted(c.items(), key=lambda x: -x[1])[:45]))
