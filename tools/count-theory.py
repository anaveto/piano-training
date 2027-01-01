#!/usr/bin/env python3
"""The order of Theory: every question with its use, how many of 1,000 pieces hold what it asks for. Writes PianoTraining/TheoryOrder.swift.
  count-theory.py COUNTS Theory.passages Songs.passages Hands.passages Pieces.passages OUT.swift
COUNTS is the folder with the counts (work/learning-paths/counts): theory-use.json (one folder up: 6,814 pieces of all styles: notes, signatures, intervals, degrees),
theory-songs.json (67,938 songs of Chordonomicon) and theory-jazz.json (1,186 standards of iRb): numerals, dominants of other chords, cadences; the experts'
labels of 693 piano movements (harmony.py); theory-tunes.json: what the tunes of the lead sheets hold (make-song-passages.py); theory-signs.json: signs, words, ornaments and repeats in 1,872 whole piano scores and in those of the lead sheets (count-signs.py); theory-pieces.json: what 2,600 whole scores hold (make-piece-passages.py); theory-old.txt: the questions of version 33, all of which stay.
Numerals, cadences and passages take the mean of piano pieces, songs and standards. What a frequent thing needs comes before it."""
import sys, os, json, lzma, collections, re
C = sys.argv[1]; sys.path.insert(0, C)
import importlib; harmony = importlib.import_module('theory-cover-counts')
use = json.load(open(C + '/../theory-use.json')); songs = json.load(open(C + '/theory-songs.json')); jazz = json.load(open(C + '/theory-jazz.json')); piano = harmony.count()
P = json.loads(lzma.open(sys.argv[2]).read()); T = json.loads(lzma.open(sys.argv[3]).read()); tunes = json.load(open(C + '/theory-tunes.json')); H = json.loads(lzma.open(sys.argv[4]).read()); signs = json.load(open(C + '/theory-signs.json')); W = json.loads(lzma.open(sys.argv[5]).read()); whole = json.load(open(C + '/theory-pieces.json')); old = open(C + '/theory-old.txt').read().split()
fifths = lambda number: number % 15 - 7
# A chord on another note of the key that is the dominant of the next: one question for both names.
SAME = {'major:V/V': 'II', 'major:V7/V': 'II7', 'major:V/vi': 'III', 'major:V7/vi': 'III7', 'major:V/ii': 'VI', 'major:V7/ii': 'VI7', 'major:V/iii': 'VII', 'major:V7/iii': 'VII7', 'minor:V/V': 'II', 'minor:V7/V': 'II7',
        'minor:V7/iv': 'I7', 'minor:V7/♭III': '♭VII7', 'minor:V7/♭VI': '♭III7'}
def numeral(mode, text):
    """'major', 'V6/5' -> the mean of the three."""
    same = [f'{mode}:{t}' for t in [text, SAME.get(mode + ':' + text)] if t]
    return sum(max(own.get(k, 0) for k in same) for own in (piano, songs, jazz)) / 3
def interval(up, letters, semis): return max(use.get(f'line:{up}:{letters}:{semis}', 0), use.get(f'together:{letters}:{semis}', 0))
LET = [0, 1, 1, 2, 2, 3, 3, 4, 5, 5, 6, 6, 7]; NAMED = dict(A4=(3, 6), d5=(4, 6), A2=(1, 3), d7=(6, 9), A5=(4, 8), A6=(5, 10), d4=(3, 4), d3=(2, 2))
SCALE = dict(major=use['place:major7'], minor=use['place:minor0'], harmonic=use['place:minor11'], melodic=use['place:minor9'])
# Counted by the notes of the extracts, and for modes also by the chords of the songs.
EXTRACT = json.load(open(C + '/theory-scales.json')); MODE = dict(mixolydian=32, lydian=23, dorian=16, phrygian=3); jazzminor = {'jazz': 'melodic'}
def base(item):
    kind, _, rest = item.partition(':')
    if kind == 'name': return use.get(item, 0) + (1000 if len(rest) == 1 else 0)
    if kind in ('staff', 'far', 'clef'): return use.get('staff:' + rest, 0)
    if kind == 'signature':
        n = int(re.sub(r'\D', '', rest)); return use.get(f"signature:{fifths(n)}:{'minor' if n >= 15 else 'major'}", 0)
    if kind == 'above':
        up, size = rest[0], rest[1:]; letters, semis = NAMED[size] if size in NAMED else (LET[int(size)], int(size)); return interval(up, letters, semis)
    if kind == 'place': return use.get(item, 0)
    if kind == 'numeral':
        mode, text = rest.split(':'); return numeral(mode, text)
    if kind == 'scale': return SCALE.get(rest) or max(EXTRACT.get(jazzminor.get(rest, rest), 0), MODE.get(rest, 0))
    if kind == 'cadence': return (piano.get(item, 0) + songs.get(item, 0) + jazz.get(item, 0)) / 3
    if kind == 'tones':
        if rest == 'tritone': return (songs.get('tones:tritone', 0) + jazz.get('tones:tritone', 0)) / 3
        if rest.startswith('relative'): return piano['relative'] / 3
        return sum(max((v for k, v in own.items() if k.startswith(('major:', 'minor:')) and harmony.shape(k.split(':', 1)[1]) == rest), default=0) for own in (piano, songs, jazz)) / 3
    # Figures under a bass stand in none of these pieces.
    if kind == 'figures': return 0
    raise ValueError(item)
# Numerals that the questions of version 33 lack, from the use of the rarest one that they had.
extra = []
for k in {**piano, **songs, **jazz}:
    m = re.fullmatch(r'(major|minor):(.*)', k)
    if m and numeral(*m.groups()) >= 25 and harmony.playable(m[2]) and 'numeral:' + k not in old and k not in {k.split(':')[0] + ':' + v for k, v in SAME.items() if v != '♭VII7'}: extra.append('numeral:' + k)
rows = {i: base(i) for i in old + extra}
# Passages of real pieces, where there are at least 12 of them: a chord is first met there, then asked for by its name, then led on.
SORTS = ('octave-down', 'fifth-up', 'fourth-down', 'octave-up', 'fourth-up', 'fifth-down', 'same')
def many(rows_, least=12): return {k for k, v in collections.Counter(rows_).items() if v >= least}
for mode, text in many((('minor' if r[14] else 'major'), r[9]) for r in P['chord'] if not re.search('^[iI]/|^(?!V|vii).*/[♭♯]?[ivIV]+$|/.*[ivIV]+/|\\+', re.sub('(6/5|4/3|4/2|6/4)', '', r[9]))): rows[f'made:{mode}:{text}'] = numeral(mode, text) + .01
def family(t):
    """'V6/5/V' -> 'V7/V', 'vii°6' -> 'vii°'."""
    head, _, goal = t.rpartition('/') if re.search('/[♭♯]?[ivIV]+$', t) else (t, '', ''); m = re.fullmatch('([♭♯]?[ivIV]+(?:°|ø|maj)?)(6/5|4/3|4/2|6/4|6|7|)', head)
    return m and m[1] + ('7' if m[2] in ('7', '6/5', '4/3', '4/2') else '') + ('/' + goal if goal else '')
for mode, text in many((('minor' if r[13] else 'major'), family(r[8])) for r in P['lead'] + T['lead']):
    if text and not text.startswith('vii7') and not re.search('/(II|III|VI|VII|♭ii|♭iii)$', text): rows[f'leads:{mode}:{text}'] = numeral(mode, text) - .015
for mode, away in many((('minor' if r[7] else 'major'), r[8]) for r in P['key']): rows[f"home:{mode}{':away' if away else ''}"] = (piano['away'] if away else use['place:major0'] if mode == 'major' else use['place:minor0']) - .01
END = dict(PAC='perfect', IAC='imperfect', HC='half', DC='deceptive', PC='plagal')
for e in many(r[8] for r in P['cadence']): rows['ending:' + END[e]] = piano['end:' + e] - .01
for f in many(r[5] for r in P['note']): rows['foreign:' + f] = harmony.foreign(P)[f] - .01
for g in many((((r[5] - r[9]) % 7, (r[6] - r[10]) % 12, r[11], r[7])) for r in P['move'] + W['move']): rows['moved:' + harmony.goal(*g)] = piano.get('move:' + harmony.goal(*g), 0) - .01
for n, needed in enumerate(('V7', 'vi', 'ii7', 'V7/ii', 'V7/vi'), 1): rows[f'tune:{n}'] = numeral('major', needed) - .02
# Of tunes with chord symbols. A chord is met by its numeral first, then in a song; the scale comes after that.
MODE_OF = ('major', 'minor')
for mode, text in many((MODE_OF[r[2]], r[8]) for r in T['chart']): rows[f'chart:{mode}:{text}'] = numeral(mode, text) - .01
for mode, text in many((MODE_OF[r[2]], r[8]) for r in T['suits']): rows[f'suits:{mode}:{text}'] = numeral(mode, text) - .02
# ii–V to I is counted in all three; to another chord it is as much rarer as in the tunes.
for mode, goal in many((MODE_OF[r[2]], r[8]) for r in T['aims']): rows[f'aims:{mode}:{goal}'] = base(f'cadence:{mode}:two') * tunes[f'aims:{mode}:{goal}'] / tunes[f"aims:{mode}:{'i' if mode == 'minor' else 'I'}"] - .01
# The form: 83 % of 739 hits have a chorus, 37 % a bridge (McGill Billboard); of 1,186 standards 44 % go A A B A, 11 % A B A C (iRb).
FORM = dict(first=(830 + 550) / 3, bridge=(370 + 440) / 3, chorus=830 / 3)
for g in many((r[5] for r in T['returns'])): rows['returns:' + g] = FORM[g]
STANDARDS = dict(AABA=440, ABAC=110, AABC=21, ABCD=14, ABAB=6, blues=32)
for g in many((r[5] for r in T['built']), 6): rows['built:' + g] = STANDARDS.get(g, 0) / 3
for g in many(r[5] for r in T['part']): rows['section:' + g] = FORM['bridge'] - .01
for mode, more in many((MODE_OF[r[2]], r[5]) for r in T['onward']): rows[f'onward:{mode}:{more}'] = base(f'cadence:{mode}:two') - (.03 if more == '2' else .04)
for mode, goal in many((MODE_OF[r[2]], r[5]) for r in T['between']): rows[f'between:{mode}:{goal}'] = numeral(mode, 'V7' if goal in ('I', 'i') else 'V7/' + goal) - .03
# What the hand has to do. A note wants to go on wherever its chord is; signs stand in piano scores, repeats also in those of tunes.
WANTS = dict(leading='V', seventh='V7', ninth='vii°7')
for g in many(r[5] for r in H['goes']): mode, what = g.split(':'); rows['goes:' + g] = max(numeral('major', WANTS[what] + '/V'), numeral('major', 'V7/ii') if what != 'ninth' else 0) - .02 if mode == 'applied' else numeral(mode, WANTS[what]) - .02
for kind in ('ornament', 'sign', 'word'):
    for g in many(r[5] for r in H[kind]):
        if signs['piano'].get(f'{kind}:{g}', 0) >= 1: rows[f'{kind}:{g}'] = signs['piano'][f'{kind}:{g}']
for g in many(r[5] for r in T['repeats']): rows['repeats:' + g] = (signs['piano'].get('repeats:' + g, 0) + signs['tunes'].get('repeats:' + g, 0)) / 2
# Several bars and whole pieces. What stands in both is the mean of the tunes and the scores; a form is as frequent as its pieces are among 39,960 graded ones.
def both(kind, name): return (max(tunes.get(f'{kind}:{m}:{name}', 0) for m in MODE_OF) + whole.get(f'{kind}:{name}', 0)) / 2
for kind in ('chain', 'pattern'):
    for g in many(r[5] for r in T[kind] + W[kind]):
        rows[f'{kind}:{g}'] = both(kind, g)
        if g != 'between': rows['carry:' + g] = both(kind, g) - .01
# The dominant of another chord is asked for by its name long before.
for g in many(r[5] for r in T['swap']): rows['swap:' + g] = max(tunes.get(f'swap:{m}:{g}', 0) for m in MODE_OF) / 3
for kind in ('modal', 'modern', 'subject'):
    for g in many((r[5] for r in W[kind]), 6): rows[f'{kind}:{g}'] = whole.get({'fifth-up': 'subject:+4', 'fourth-down': 'subject:-3', 'octave-down': 'subject:-7', 'octave-up': 'subject:+7', 'fourth-up': 'subject:+3', 'fifth-down': 'subject:-4', 'same': 'subject:+0'}.get(g, f'{kind}:{g}'), 0) if kind != 'subject' or g in SORTS else 0
LONG = dict(sonata=120, dance=110, rondo=20, varied=20)
for g in many((r[5] for r in W['long']), 6): kind, what = g.split(':'); rows['long:' + g] = LONG[kind] * len({r[0].split('#')[0] for r in W['long'] if r[5] == g}) / max(len({r[0].split('#')[0] for r in W['long'] if r[5] == h}) for h in {r[5] for r in W['long']} if h.startswith(kind + ':'))
# What a frequent thing needs comes before it; of the signatures the five that occur most.
OFTEN = {m: sorted(range(a, a + 15), key=lambda n: -use.get(f'signature:{n % 15 - 7}:{m}', 0))[:5] for m, a in (('major', 0), ('minor', 15))}
def needs(i):
    kind, _, rest = i.partition(':'); mode, _, text = rest.partition(':')
    if kind in ('made', 'leads', 'home', 'numeral', 'cadence'): yield 'scale:' + mode; yield from (f'signature:tonic{n}' for n in OFTEN[mode])
    if kind == 'numeral': yield 'made:' + rest
    if kind == 'leads': yield 'numeral:' + rest
    if kind == 'chart': yield 'numeral:' + rest
    if kind == 'suits': yield 'chart:' + rest
    if kind == 'aims': yield f'cadence:{mode}:two'; yield f"leads:{mode}:V7{'' if text in ('I', 'i') else '/' + text}"
    if kind == 'onward': yield f'cadence:{mode}:two'; yield f'aims:{mode}:' + ('i' if mode == 'minor' else 'I'); yield from (['onward:' + mode + ':2'] if text == '3' else [])
    if kind == 'between': yield 'numeral:' + mode + (':V7' if text in ('I', 'i') else ':V7/' + text); yield f"leads:{mode}:V7{'' if text in ('I', 'i') else '/' + text}"
    if kind == 'goes':
        chord = WANTS[text]; yield 'numeral:' + ('major:V7/V' if mode == 'applied' else f'{mode}:{chord}'); yield f'scale:{"major" if mode == "applied" else mode}'
        if mode == 'applied': yield 'goes:major:' + ('leading' if text == 'leading' else 'seventh')
        elif text != 'leading': yield f'goes:{mode}:leading'
    if kind == 'carry': yield ('chain:' if 'chain:' + rest in rows else 'pattern:') + rest
    if kind == 'chain': yield 'cadence:major:perfect'; yield from (['numeral:major:' + n for n in ('ii', 'vi', 'IV')] if rest != 'between' else [])
    if kind == 'swap': yield {'dominant': 'numeral:major:V7/V', 'borrowed': 'numeral:major:iv', 'tritone': 'tones:tritone', 'joins': 'numeral:major:♯iv°7', 'backdoor': 'cadence:major:backdoor'}[rest]
    if kind == 'modal': yield {'major': 'scale:major', 'minor': 'scale:minor'}.get(rest, 'scale:' + rest)
    if kind == 'long' and mode == 'sonata': yield from (['long:sonata:recapitulation'] if text != 'recapitulation' else ['ending:perfect'])
    if kind == 'long' and rest in ('dance:second', 'dance:trio'): yield 'long:dance:return'
    if kind == 'long' and rest == 'rondo:signs': yield 'long:rondo:refrain'
    if kind == 'repeats' and rest != 'back': yield 'repeats:back'
    if kind == 'repeats' and rest in ('segno', 'coda'): yield 'repeats:capo'
    if kind == 'section': yield 'returns:first'; yield 'returns:bridge'
    if kind == 'built': yield 'returns:first'
    if kind == 'returns' and rest != 'first': yield 'returns:first'
    if kind in ('home', 'made'): yield from (f'staff:{c}:{n}' for c in ('treble', 'bass') for n in range(9))
    if kind in ('made', 'numeral') and text in ('V', 'V7'): yield f'{kind}:{mode}:' + ('i' if mode == 'minor' else 'I')
    if kind == 'home' and text: yield 'home:' + mode
    if kind in ('made', 'numeral'):
        chord, _, goal = text.rpartition('/') if re.search('/[♭♯]?[ivIV]+$', text) else (text, '', '')
        if goal: yield f'{kind}:{mode}:{goal}'; yield f'{kind}:major:' + chord
        else:
            plain = re.sub('(6/5|4/3|4/2)$', '7', chord) if re.search('(6/5|4/3|4/2)$', chord) else re.sub('(6/4|6)$', '', chord)
            if plain != chord and '+' not in chord: yield f'{kind}:{mode}:{plain}'
    if kind == 'cadence': yield from (f'numeral:{mode}:{t}' for t in {'perfect': ['V'], 'half': ['V'], 'plagal': ['IV' if mode == 'major' else 'iv'], 'deceptive': ['V', 'vi' if mode == 'major' else '♭VI'], 'full': ['V', 'IV' if mode == 'major' else 'iv'],
                                                                     'two': ['ii7' if mode == 'major' else 'iiø7', 'V7'], 'neapolitan': ['♭II'], 'backdoor': ['iv7', '♭VII7']}[text])
    if kind == 'ending': yield from {'perfect': ['cadence:major:perfect'], 'half': ['cadence:major:half'], 'imperfect': ['ending:perfect'], 'deceptive': ['cadence:major:deceptive'], 'plagal': ['cadence:major:plagal']}[rest]
    if kind == 'foreign': yield from ('made:major:I', 'made:major:V')
    if kind == 'moved': yield from ('home:major', 'home:minor')
    if kind == 'place': yield 'scale:' + re.match('major|minor', rest)[0]
    if kind == 'signature' and rest.startswith('signs'): yield 'signature:tonic' + rest[5:]
def lift(i):
    for n in needs(i):
        if n in rows and rows[n] <= rows[i]: rows[n] = rows[i] + .001; lift(n)
for i in list(rows): lift(i)
order = sorted(rows, key=lambda i: -rows[i]); lines, line = [], ''
for i in order:
    word = f'{i} {round(max(0, rows[i]))}; '.replace('.0', '')
    if len(line) + len(word) > 190: lines.append(line.rstrip()); line = ''
    line += word
lines.append(line.rstrip('; '))
open(sys.argv[6], 'w').write('/// Every question of Theory with its use: how many of 1,000 pieces hold what it asks for, the most frequent first. Counted in piano pieces of all\n/// styles, in the experts\' labels of 693 movements, in 67,938 songs and in 1,186 standards; numerals and cadences are the mean of the three.\n'
    '/// What a frequent thing needs comes before it: the signature and the scale before the chords of a key. Made by tools/count-theory.py.\nlet theoryUses = """\n    ' + '\n    '.join(lines) + '\n    """\n')
print(len(order), 'questions,', len(extra), 'new numerals,', collections.Counter(i.split(':')[0] for i in order)); print('; '.join(f'{i} {rows[i]:.0f}' for i in order[:150])); print('...'); print('; '.join(f'{i} {rows[i]:.0f}' for i in order[150:]))
