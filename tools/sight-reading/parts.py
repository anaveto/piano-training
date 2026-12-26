"""parts.py HYMNS CHORALES OUT: music for four voices as two staves, soprano and alto over tenor and bass, each voice by itself.

HYMNS: the folder with the ABC files of the Open Hymnal Project (openhymnal.org, public domain). CHORALES: a copy of
github.com/juyaolongpaul/Bach_chorale_FB (CC BY 4.0). Writes OUT/*.musicxml and OUT/sources.json for make-extracts.py.
Needs abc-xml-converter (pip). The app sets the same extracts on three and four staves by itself (Engraver.swift, `opened`).
"""
import collections, copy, csv, glob, json, os, re, sys
import xml.etree.ElementTree as ET
from fractions import Fraction


class Unfit(Exception): pass


def bare(note, voice, scale):
    """The note alone, without words, figures and what its stem said."""
    note = copy.deepcopy(note)
    for child in list(note):
        if child.tag in ('lyric', 'stem', 'voice', 'staff', 'notehead', 'beam', 'accidental', 'instrument'): note.remove(child)
    # Fermatas and slurs of the words say nothing to the hands.
    for e in note.findall('notations'):
        for child in list(e):
            if child.tag not in ('tied', 'tuplet'): e.remove(child)
        if not len(e): note.remove(e)
    if note.find('duration') is not None: note.find('duration').text = str(int(note.findtext('duration')) * scale)
    after = {'grace', 'chord', 'pitch', 'rest', 'duration', 'tie'}
    e = ET.Element('voice'); e.text = str(voice); note.insert(max(i for i, c in enumerate(note) if c.tag in after) + 1, e)
    return note


def joined(voices, name):
    """Two staves from four parts of one voice each."""
    bars = [[bar for bar in part.findall('measure')] for part in voices]
    if len({len(b) for b in bars}) > 1: raise Unfit('bars')
    divisions = [int(next(part.iter('divisions')).text) for part in voices]; common = 1
    for d in divisions: common = abs(common * d) // Fraction(common, d).denominator if common % d else common
    common = max(divisions)
    while any(common % d for d in divisions): common += max(divisions)
    root = ET.Element('score-partwise', version='3.1'); names = ET.SubElement(root, 'part-list')
    for number, (pair, sign, line) in enumerate([((0, 1), 'G', 2), ((2, 3), 'F', 4)], 1):
        ET.SubElement(ET.SubElement(names, 'score-part', id=f'P{number}'), 'part-name').text = 'Voices'
        part = ET.SubElement(root, 'part', id=f'P{number}')
        for index in range(len(bars[0])):
            source = bars[pair[0]][index]; bar = ET.SubElement(part, 'measure', number=source.get('number', str(index + 1)))
            if source.get('implicit'): bar.set('implicit', source.get('implicit'))
            own = [e for e in source.findall('attributes')]
            if index == 0 or any(e.find('key') is not None or e.find('time') is not None for e in own):
                head = ET.SubElement(bar, 'attributes')
                if index == 0: ET.SubElement(head, 'divisions').text = str(common)
                for tag in ('key', 'time'):
                    found = [e.find(tag) for e in own if e.find(tag) is not None]
                    if found: head.append(copy.deepcopy(found[0]))
                if index == 0:
                    clef = ET.SubElement(head, 'clef'); ET.SubElement(clef, 'sign').text = sign; ET.SubElement(clef, 'line').text = str(line)
            lengths = []
            for place, voice in enumerate(pair):
                scale, now = common // divisions[voice], 0
                if place: back = ET.SubElement(bar, 'backup'); ET.SubElement(back, 'duration').text = str(lengths[0])
                for e in bars[voice][index]:
                    if e.tag in ('backup', 'forward'): raise Unfit('voices in one part')
                    if e.tag != 'note': continue
                    if e.find('chord') is not None: raise Unfit('chord in a voice')
                    if e.find('grace') is not None: continue
                    note = bare(e, place + 1, scale); bar.append(note); now += int(note.findtext('duration'))
                lengths.append(now)
            if lengths[0] != lengths[1]: raise Unfit('voices of unequal length')
            for e in source.findall('barline'):
                if e.find('repeat') is not None or e.findtext('bar-style') in ('light-light', 'light-heavy'): bar.append(copy.deepcopy(e))
    return root


def beam(root):
    """Eighths and shorter notes joined within a beat, as for instruments: singers' parts have a flag on each syllable."""
    count = {'eighth': 1, '16th': 2, '32nd': 3, '64th': 4}
    for part in root.findall('part'):
        whole = beat = quarter = None
        for bar in part.findall('measure'):
            head = bar.find('attributes')
            if head is not None and head.find('divisions') is not None: quarter = int(head.findtext('divisions'))
            if head is not None and head.findtext('time/beats'):
                beats, unit = int(head.findtext('time/beats')), int(head.findtext('time/beat-type'))
                whole, beat = Fraction(4 * quarter * beats, unit), Fraction(3 * quarter, 2) if unit == 8 and beats % 3 == 0 else Fraction(quarter)
            if beat is None: whole, beat = Fraction(0), Fraction(quarter)
            for voice in ('1', '2'):
                own = [n for n in bar.findall('note') if n.findtext('voice') == voice]
                # An upbeat ends with the bar.
                now, groups = max(Fraction(0), whole - sum(int(n.findtext('duration')) for n in own)) if bar.get('implicit') == 'yes' else Fraction(0), {}
                for n in own:
                    if n.find('rest') is None and n.findtext('type') in count: groups.setdefault(now // beat, []).append((now, n))
                    now += int(n.findtext('duration'))
                for group in groups.values():
                    # A rest or a longer note parts them.
                    runs = [[group[0]]]
                    for a, b in zip(group, group[1:]): (runs[-1].append(b) if a[0] + int(a[1].findtext('duration')) == b[0] else runs.append([b]))
                    for run in (r for r in runs if len(r) > 1):
                        depth = [count[n.findtext('type')] for _, n in run]
                        for i, (_, n) in enumerate(run):
                            at = next((k for k, c in enumerate(n) if c.tag == 'notations'), len(n))
                            for level in range(depth[i], 0, -1):
                                before, after = i > 0 and depth[i - 1] >= level, i + 1 < len(run) and depth[i + 1] >= level
                                e = ET.Element('beam', number=str(level)); n.insert(at, e)
                                e.text = 'continue' if before and after else 'end' if before else 'begin' if after else 'backward hook' if i else 'forward hook'


def parts_of(root):
    """The four voices of a hymn: each its own part, or two in each of two parts."""
    out = []
    for part in root.findall('part'):
        voices = sorted({n.findtext('voice') or '1' for n in part.iter('note')}, key=int)
        for voice in voices:
            own = copy.deepcopy(part)
            for bar in own.findall('measure'):
                for e in list(bar):
                    if e.tag in ('backup', 'forward') or e.tag == 'note' and (e.findtext('voice') or '1') != voice: bar.remove(e)
            out.append(own)
    return out


def person(name):
    """"Vulpius, Melchior (1560-1615)" as Melchior Vulpius; a country or nothing as Traditional; of a book its name."""
    name = re.sub(r'\s*\(.*', '', name.split(';')[0]).strip()
    if re.search(r'\d{4}|from ', name): return re.sub(r',?\s*\d{4}.*', '', re.sub(r'^.*from ', '', name)).strip(' ,') or 'Traditional'
    if ',' in name: return ' '.join(reversed([p.strip() for p in name.split(',', 1)]))
    return 'Traditional' if not name or re.match('unknown|traditional|anonymous|various', name.lower()) or ' ' not in name else name


def converted(texts):
    """Each ABC text as MusicXML, or nothing. The converter's parser needs a module that Python 3.13 no longer has: the Mac's own Python runs it."""
    import importlib.util, subprocess, tempfile
    tool = os.path.dirname(importlib.util.find_spec('abc_xml_converter').origin)
    run = 'import glob, sys; sys.path.insert(0, sys.argv.pop(1)); here = sys.argv.pop(1); import abc2xml\n' \
          'for path in sorted(glob.glob(here + "/*.abc")):\n  try: abc2xml.convert_abc2xml(here, path)\n  except Exception as e: print(path, e)'
    with tempfile.TemporaryDirectory() as here:
        for i, text in enumerate(texts): open(f'{here}/{i:04}.abc', 'w').write(text)
        subprocess.run(['/usr/bin/python3', '-c', run, tool, here], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        return [ET.parse(f'{here}/{i:04}.xml').getroot() if os.path.exists(f'{here}/{i:04}.xml') else None for i in range(len(texts))]


def hymns(folder):
    jobs = []
    for path in sorted(glob.glob(folder + '/*.abc')):
        text = open(path, encoding='latin-1').read(); field = lambda tag: (re.findall(rf'^{tag}[: ]+(.*)$', text, re.M) or [''])[0].strip()
        if 'public domain' not in text.lower(): yield path, None, 'not in the public domain'; continue
        title = re.sub(r'\s*\(.*', '', field('T')); composer = person(field('%OHCOMPOSER'))
        # Without the words, and the marks of the hymnal's own that the converter does not know.
        text = re.sub(r'![a-z]*(ferm|fermata|sintro|eintro|intro)[a-z]*!', '', text)
        text = '\n'.join(l for l in text.split('\n') if not re.match(r'^(w:|W:|%)', l) or re.match('^%%(staves|score)', l))
        jobs.append((path, text, dict(title=title, composer=composer, style='Four parts', collection='Hymns', kind='Hymn', source='openhymnal.org: ' + os.path.basename(path), licence='public domain')))
    for (path, _, about), root in zip(jobs, converted([j[1] for j in jobs])): yield path, (root, about) if root is not None else None, 'not converted'


def chorales(folder):
    names = {}
    for row in csv.reader(open(folder + '/reference_table.csv', encoding='utf-8-sig')):
        if len(row) > 4 and re.match(r'\d', row[0]): names[row[0].strip('* ')] = (row[4] or row[2]).strip()
    for path in sorted(glob.glob(folder + '/FB_source/musicXML_master/*.musicxml')):
        number = re.search(r'BWV_([\d.]+[ab]?)', path)[1]; root = ET.parse(path).getroot()
        voices = [p.get('id') for p in root.findall('part-list/score-part') if p.findtext('part-name') == 'Voice']
        if len(voices) != 4: yield path, None, f'{len(voices)} voices'; continue
        for part in list(root.findall('part')):
            if part.get('id') not in voices: root.remove(part)
        name = names.get(number) or names.get(number.rstrip('ab')) or ''; short = re.sub(r'\.0', '.', number.rstrip('ab'))
        yield path, (root, dict(title=(name + ', ' if name else '') + 'BWV ' + short, composer='Johann Sebastian Bach', style='Four parts', collection='Chorales', kind='Chorale',
                                source='github.com/juyaolongpaul/Bach_chorale_FB: ' + os.path.basename(path), licence='CC BY 4.0')), ''


if __name__ == '__main__':
    out, why, sources = sys.argv[3], collections.Counter(), []
    os.makedirs(out, exist_ok=True)
    for tag, all_ in (('hymn', hymns(sys.argv[1])), ('chorale', chorales(sys.argv[2]))):
        for path, found, reason in all_:
            if found is None: why[f'{tag}: {reason}'] += 1; continue
            root, about = found; voices = parts_of(root)
            try:
                if len(voices) != 4: raise Unfit(f'{len(voices)} voices')
                made = joined(voices, about['title']); beam(made)
            except (Unfit, StopIteration) as e: why[f'{tag}: {e or "empty"}'] += 1; continue
            name = re.sub(r'\W+', '-', os.path.splitext(os.path.basename(path))[0]).strip('-'); target = f'{out}/{name}.musicxml'
            ET.ElementTree(made).write(target, encoding='utf-8', xml_declaration=True)
            sources.append(dict(path=target, id=f'{tag}-{name[:40]}', **about)); why[f'{tag}: good'] += 1
    json.dump(sources, open(out + '/sources.json', 'w'), ensure_ascii=False, indent=0)
    print(dict(why.most_common()))
