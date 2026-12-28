#!/usr/bin/env python3
"""Which score of the app a piece of the collection is, by its notes: the titles count a waltz as No. 7 where the score stands under op. 64 no. 2.
   match.py METADATA.csv(PianoCoRe) RAW.zip NOTES.tsv > matches.json     NOTES.tsv: a score's name, a tab, ON:KEY ... in quarter notes (tools/all-notes.swift)
   Of each piece the collection's own score, or up to three recordings; lay-performances tests each recording that is taken from it."""
import collections, csv, json, math, sys, zipfile
import numpy as np
from symusic import Score
csv.field_size_limit(10 ** 9)

def rows(on, key, gap):
    """six highest and six lowest keys one after the other, by how they stand to each other and where: a trill or a chord that is spread hardly changes them"""
    order = np.lexsort((key, on)); on, key = on[order], key[order]; edge = np.flatnonzero(np.r_[True, np.diff(on) > gap]); out = set()
    for line, kind in ((np.maximum.reduceat(key, edge), 0), (np.minimum.reduceat(key, edge), 1)):
        line = line[np.r_[True, np.diff(line) != 0]]; out.update((kind, *line[i:i + 6].tolist()) for i in range(len(line) - 5))
    return out

def main():
    meta, raw, notes = sys.argv[1:4]
    known, where = {}, collections.defaultdict(list)
    for line in open(notes):
        name, text = line.rstrip("\n").split("\t"); a = np.array([n.split(":") for n in text.split()], float)
        if len(a) > 11: known[name] = rows(a[:, 0], a[:, 1].astype(int), 0.02)
    for name, own in known.items():
        for r in own: where[r].append(name)
    raw = zipfile.ZipFile(raw); inside = {n.removeprefix("PianoCoRe/raw/") for n in raw.namelist()}
    pieces = {}
    for r in csv.DictReader(open(meta)):
        own = pieces.setdefault((r["composer"], r["composition"], r["movement"]), dict(score=None, all=[]))
        if r["score_midi_path"]: own["score"] = r["score_midi_path"]
        own["all"].append((r["quality_label"] != "high quality", -float(r["raw_recall"] or 0), r["performance_midi_path"]))
    out = []
    for key, own in pieces.items():
        votes = collections.Counter(); tries = 0
        for path in ([own["score"]] if own["score"] else []) + [p for *_, p in sorted(own["all"])[:3]]:
            if path not in inside: continue
            try: a = Score.from_midi(raw.read("PianoCoRe/raw/" + path)).to("quarter" if path == own["score"] else "second")
            except Exception: continue
            a = [t.notes.numpy() for t in a.tracks if not t.is_drum and len(t.notes)]
            if not a: continue
            mine = rows(np.concatenate([n["time"] for n in a]), np.concatenate([n["pitch"] for n in a]).astype(int), 0.02 if path == own["score"] else 0.04); tries += 1
            hits = collections.Counter(name for r in mine for name in where.get(r, ()))
            for name, n in hits.most_common(12): votes[name] = max(votes[name], n / max(20, min(len(mine), len(known[name]))))
        out.append((key, [(name, round(share, 3)) for name, share in votes.most_common(4)]))
    json.dump(out, sys.stdout, ensure_ascii=False)
main()
