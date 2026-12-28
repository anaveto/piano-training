#!/usr/bin/env python3 -I
"""In how many of 1,000 whole scores each sign, word, ornament, repeat and octave line stands, for the order of Theory (count-theory.py).
  count-signs.py SOURCES.json OUT.json [TUNES FOLDER...]
SOURCES.json: [{"path": MusicXML file}, ...], the scores of the library's pieces; the folders hold the scores of the lead sheets, whose repeats and jumps count besides."""
import sys, re, json, glob, zipfile, collections, importlib.util, os
spec = importlib.util.spec_from_file_location('hands', os.path.join(os.path.dirname(os.path.abspath(__file__)), 'hand-words.py')); hands = importlib.util.module_from_spec(spec); spec.loader.exec_module(hands)
SIGNS = {**{f'sign:{n}': f'<{n}[ />]' for n in ('staccato', 'accent', 'tenuto', 'fermata', 'staccatissimo', 'strong-accent', 'detached-legato', 'breath-mark', 'caesura', *hands.LOUD)},
         'sign:crescendo': r'<wedge[^>]*"crescendo"', 'sign:diminuendo': r'<wedge[^>]*"diminuendo"', 'sign:pedal': r'<pedal[^>]*"start"', 'sign:8va': r'<octave-shift(?![^>]*"15")[^>]*"down"', 'sign:8vb': r'<octave-shift(?![^>]*"15")[^>]*"up"',
         'ornament:trill': '<trill-mark', 'ornament:mordent': '<mordent', 'ornament:short': '<inverted-mordent', 'ornament:turn': '<turn[ />]', 'ornament:inverted-turn': '<inverted-turn', 'ornament:delayed-turn': '<delayed-turn',
         'ornament:rolled': '<arpeggiate', 'ornament:crushed': r'<grace[^>]*slash="yes"', 'ornament:leaning': r'<grace(?![^>]*slash="yes")',
         'repeats:back': r'<repeat [^>]*"backward"', 'repeats:ending': r'<ending [^>]*number="2', 'repeats:capo': r'(?i)dacapo=|>\s*D\. ?C\.|>\s*da capo', 'repeats:segno': r'(?i)dalsegno=|>\s*D\. ?S\.|>\s*dal segno', 'repeats:coda': r'(?i)<coda[ />]|>\s*to ?coda'}
def text(path):
    if not path.endswith('.mxl'): return open(path, encoding='utf8', errors='ignore').read()
    z = zipfile.ZipFile(path); return z.read(next(n for n in z.namelist() if n.endswith(('.xml', '.musicxml')) and not n.startswith('META'))).decode('utf8', 'ignore')
def main(sources, out_path, *folders):
    out = {}
    for name, paths in (('piano', [p['path'] for p in json.load(open(sources))]), ('tunes', [p for f in folders for e in ('mxl', 'musicxml') for p in glob.glob(f'{f}/**/*.{e}', recursive=True)])):
        found, count = collections.Counter(), 0
        for path in paths:
            try: t = text(path)
            except Exception: continue
            count += 1; own = {k for k, r in SIGNS.items() if re.search(r, t)}
            for w in re.findall(r'<words[^>]*>([^<]+)<', t): own |= {'word:' + n for n in hands.words(w)}
            # Two or three small notes before one.
            if re.search(r'<grace(?:(?!</note>).)*</note>\s*<note(?:(?!</note>|<chord).)*<grace', t, re.S): own.add('ornament:several')
            found.update(own)
        out[name] = {k: round(1000 * v / max(1, count), 1) for k, v in found.most_common()}; print(name, count, out[name], flush=True)
    json.dump(out, open(out_path, 'w'), ensure_ascii=False, indent=0)
if __name__ == '__main__': main(*sys.argv[1:])
