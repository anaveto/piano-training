#!/usr/bin/env python3
"""Extracts of real pieces for the patterns of Scales and exercises: make-figures.py OUT.json... PianoTraining/Real.figures PianoTraining/FigureOrder.swift, from what tools/count-figures.swift
wrote. The file: JSON, LZMA. {"major:run": [...]}, each entry [extract id, level 1 to 10, hands that have it (1 right, 2 left), plain, signature (sharps, or flats below 0), notes of one hand
in a beat at most]: plain is 1 when nothing stands beside it that occurs less often. At most 30 for each pattern, step of difficulty and plain or not, from as many pieces and styles as there are."""
import sys, json, lzma, collections, random, os
*files, out, order = sys.argv[1:]
rows = [r for f in files for r in json.load(open(f))]; pieces = {r[1] for r in rows}; works = collections.defaultdict(set)
for r in rows:
    for k in r[6]: works[k].add(r[1])
use = {k: 1000 * len(v) / len(pieces) for k, v in works.items()}; twice = collections.Counter(r[0] for r in rows); found = collections.defaultdict(list)
for r in rows:
    if twice[r[0]] > 1: continue
    for k, hands in r[6].items(): found[k].append([r[0], round(r[3], 1), hands, int(all(use[o] >= use[k] for o in r[6])), r[4], r[5], r[1], r[2]])
dice = random.Random(7); real = {}
for k, own in found.items():
    dice.shuffle(own); groups = collections.defaultdict(list); chosen = []
    for r in own: groups[min(9, max(1, int(r[1]))), r[3]].append(r)
    for g in groups.values():
        work, style, line = collections.Counter(), collections.Counter(), []
        for r in g: work[r[6]] += 1; style[r[7], work[r[6]]] += 1; line.append((work[r[6]], style[r[7], work[r[6]]], r))
        chosen += [r[:6] for *_, r in sorted(line, key=lambda o: o[:2])[:30]]
    # Another one can follow; of what is rare a few are better than none.
    if len(chosen) >= 3: real[k] = sorted(chosen, key=lambda r: r[1])
open(out, 'wb').write(lzma.compress(json.dumps(real, separators=(',', ':')).encode(), format=lzma.FORMAT_XZ, check=lzma.CHECK_CRC32))
lines, line = [], ''
for k, v in sorted(use.items(), key=lambda o: -o[1]):
    if len(line) + len(k) > 170: lines.append(line.rstrip()); line = ''
    line += f'"{k}": {v:.1f}, '
open(order, 'w').write(f"/// How many of 1,000 pieces have a pattern of Scales and exercises: counted in {len(pieces):,} pieces of the app by tools/count-figures.swift and tools/make-figures.py.\n"
    'let figureUses: [String: Double] = [\n    ' + '\n    '.join(lines + [line.rstrip(', ')]) + ']\n\n/// What there are extracts of real pieces for.\nlet figuresInPieces: Set<String> = [' + ', '.join(f'"{k}"' for k in sorted(real, key=lambda k: -use[k])) + ']\n')
print(len(rows), 'extracts,', len(pieces), 'pieces,', os.path.getsize(out), 'bytes'); print({k: (round(use[k]), len(v), sum(r[3] for r in v), v[0][1], v[-1][1]) for k, v in sorted(real.items(), key=lambda o: -use[o[0]])})
