#!/usr/bin/env python3
"""Draws the settings of a trial of the search from the list of check-search.swift: 60 names, at most 6 of them chords and
keys, none that stands in the word lists given. The same number draws the same names.
    python3 -I tools/draw-findables.py build/findables.json 3 tools/search-words-1.txt tools/search-words-2.txt
"""
import json, random, sys

entries, seed, taken = json.load(open(sys.argv[1])), int(sys.argv[2]), set()
for path in sys.argv[3:]: taken |= {line[2:].rstrip("\n") for line in open(path) if line.startswith("= ")}
signs, settings = {}, {}
for one in entries:
    if one["name"] not in taken: (signs if {"Keys", "Chosen chords", "Order"} & set(one["place"][1:2]) else settings).setdefault(one["name"], one)
draw = random.Random(seed)
for one in draw.sample(list(settings.values()), 54) + draw.sample(list(signs.values()), 6):
    print(one["name"], " · ".join(one["place"]), one["about"] or "", sep=" | ")
