#!/usr/bin/env python3
"""The list that check-search.swift searches in, read from the code: every name of a setting with its explanation and its
page, every kind of chord with its other writings, every key, and chords by root as an order has them.
    python3 -I tools/list-findables.py > build/findables.json
"""
import json, re, sys
from pathlib import Path

app = Path(__file__).resolve().parent.parent / "PianoTraining"
rows = r"Toggle|Picker|Menued|Choice|Labeled|Number|BareNumber|Levels|OwnLevel|Factor|Seconds|Limit|ChordCount|Tint|Typed|Words"
text = r'"((?:[^"\\]|\\\([^()]*(?:\([^()]*\))?[^()]*\)|\\.)*)"'
row = re.compile(rf'\b(?:{rows})\((?:Words\()?{text}(?:, (?:{text}|nil))?|(?:Section|navigationTitle)\({text}')
pages = {"SightReadingView": "Sight reading", "ReadingView": "Sight reading", "RhythmView": "Rhythm", "TechniqueView": "Technique", "HarmonyView": "Progressions",
         "LeadView": "Lead sheets", "SoloView": "Improvisation", "PiecesView": "Pieces", "RepertoireView": "Repertoire", "PrintView": "Print",
         "StatisticsView": "Statistics", "QuizView": "Theory", "OptionsView": "Options while playing", "SheetEditor": "Note editor"}

def plain(s): return re.sub(r"\\\((.*?\)?)\)", "chords", s or "").replace('\\"', '"').strip()

# The values of a choice, by the name of its setting, as the tree of the app gives them.
code, values = {file.stem: file.read_text() for file in sorted(app.glob("*.swift"))}, {}
whole = "\n".join(code.values())
named = {m[1]: m[2] for m in re.finditer(r'static let (\w+) = Words\("([^"]+)"', whole)}
cases = {}
for m in re.finditer(r"enum (\w+): String[^{]*\{(.*?)\n(?=\s*\n|\s*(?:var|static|func|init)\b|\s*\})", whole, re.S):
    cases.setdefault(m[1], re.findall(r'(?:case |, )\w+ = "([^"]+)"', m[2]))
for m in re.finditer(r'(?:Menued|Choice)\((?:\.(\w+)|"([^"]+)")[^\n]*?([A-Z]\w*)\.allCases', whole):
    if (name := m[2] or named.get(m[1])): values.setdefault(name, []).extend(cases.get(m[3], []))
for m in re.finditer(r'\bPicker\((?:\.(\w+)|"([^"]+)")[^\n]*\{\n((?:\s*Text\("[^\n]*\n)+)', whole):
    if (name := m[2] or named.get(m[1])): values.setdefault(name, []).extend(re.findall(r'Text\("([^"\\]+)"\)', m[3]))

found, seen = [], set()
def add(name, about, place, also=()):
    key = (name, tuple(place))
    if not name or key in seen: return
    seen.add(key)
    found.append(dict(id=str(len(found)), name=name, about=about or None, place=place, also=list(dict.fromkeys([*also, *(values.get(name, []) if name else [])]))))

for file in sorted(app.glob("*.swift")):
    page, section = pages.get(file.stem, "General"), None
    for m in row.finditer(file.read_text()):
        name, about, head = m.groups()
        if head is not None:
            section = plain(head)
            add(section, None, [page])
        else: add(plain(name), plain(about), [page] + ([section] if section and section != page else []))

settings = len(found)
roots = ["C", "D♭", "D", "E♭", "E", "F", "F♯", "G", "A♭", "A", "B♭", "B"]
spoken = lambda s: s.replace("♭", " flat").replace("♯", " sharp")
for root in roots:
    for mode in ("major", "minor"): add(f"{root} {mode}", None, ["Sight reading", "Keys"], [f"{spoken(root)} {mode}"] if len(root) > 1 else [])
types, group = [], ""
for line in re.search(r'let table = """\n(.*?)\n\s*"""', (app / "ChordTypes.swift").read_text(), re.S)[1].splitlines():
    if "|" not in line: group = line.strip(" #"); continue
    name, notes, also = (part.strip() for part in line.split("|"))
    types.append((name, notes, also.split()))
    add(name or "major", None, ["Chord notation", "Chosen chords", group], also.split())
for root in roots:
    for name, notes, also in types: add(root + name, None, ["Chord notation", "Order"], [root + other for other in also])
print(len(found), "in all,", settings, "of them settings and pages", file=sys.stderr)
json.dump(found, sys.stdout, ensure_ascii=False, indent=0)
