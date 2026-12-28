#!/usr/bin/env python3
"""Passages for Fingering: make-fingers.py OUT.json... PianoTraining/Real.fingers PianoTraining/FingerOrder.swift, from what tools/count-fingers.swift wrote. The file: JSON, LZMA. {"turn": [...]}, each entry
[extract id, level 1 to 10, hands (1 right, 2 left, 3 both), plain, signature (sharps, or flats below 0), notes of one hand in a quarter at most, first bar in the extract, bars, printed fingers "1230|" or ""]:
plain is 1 when it needs nothing beside its stage. All with printed fingers, and at most 25 for each stage, step of difficulty and hand, from as many pieces and styles as there are."""
import sys, json, lzma, collections, random, os
*files, out, order = sys.argv[1:]; STAGES = ['five', 'near', 'same', 'place', 'turn', 'chords', 'held', 'octaves', 'both', 'page']
rows = [r for f in files for r in json.load(open(f))]; dice = random.Random(7); dice.shuffle(rows); real, uses = {}, {}
twice = collections.Counter(i for i, _ in {(r[0], r[1]) for r in rows})
for stage in STAGES:
    groups = collections.defaultdict(list); chosen = []
    for r in rows:
        if r[6] == stage and twice[r[0]] == 1: groups[min(9, max(1, int(r[3]))), r[7]].append(r)
    for g in groups.values():
        work, style, line = collections.Counter(), collections.Counter(), []
        # Between six and sixteen moments there is something to decide, and it is soon told.
        for r in sorted(g, key=lambda r: (not r[11], stage not in ('both', 'page') and not 6 <= r[10] <= 16)): work[r[1]] += 1; style[r[2], work[r[1]]] += 1; line.append((not r[11], work[r[1]], style[r[2], work[r[1]]], r))
        line.sort(key=lambda o: o[:3]); chosen += [o[3] for i, o in enumerate(line) if i < 25 or not o[0] and o[1] < 4]
    if len(chosen) >= 6: real[stage] = sorted(([r[0], round(r[3], 1), r[7], int(set(r[12]) <= {stage}), r[4], r[5], r[8], r[9], r[11]] for r in chosen), key=lambda r: (r[1], r[0]))
    uses[stage] = len({r[0] for r in rows if r[6] == stage})
open(out, 'wb').write(lzma.compress(json.dumps(real, separators=(',', ':')).encode(), format=lzma.FORMAT_XZ, check=lzma.CHECK_CRC32))
open(order, 'w').write("/// How many passages there are for each stage of Fingering: tools/count-fingers.swift and tools/make-fingers.py.\nlet fingersInPieces: [String: Int] = [" + ', '.join(f'"{k}": {len(v)}' for k, v in real.items()) + ']\n')
print(len(rows), 'passages of', len({r[0] for r in rows}), 'extracts,', os.path.getsize(out), 'bytes')
for k, v in real.items(): print(k, 'found', uses[k], 'chosen', len(v), 'printed', sum(1 for r in v if r[8]), 'right, left, both', [sum(1 for r in v if r[2] == h) for h in (1, 2, 3)], 'levels', v[0][1], v[-1][1])
