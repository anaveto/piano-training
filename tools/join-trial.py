#!/usr/bin/env python3
"""Puts the names drawn by draw-findables.py and the answers of the run that saw only the sentences into one trial.
    python3 -I tools/join-trial.py names.txt answer.txt "first line" > tools/search-words-3.txt
"""
import sys
names = [line.split(" | ")[0] for line in open(sys.argv[1])]
answers = [line.strip() for line in open(sys.argv[2]) if line.count(" | ") == 1]
if len(names) != len(answers): sys.exit(f"{len(names)} names, {len(answers)} answers")
print("# " + sys.argv[3])
for name, answer in zip(names, answers): print("= " + name, answer, sep="\n")
