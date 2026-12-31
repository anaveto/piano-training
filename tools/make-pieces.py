#!/usr/bin/env python3
"""Your own scores as one file for the app's page "My scores".   make-pieces.py LIST.json FOLDER OUT.pieces

LIST.json: the MuseScore files in the order of FOLDER/0000.musicxml, 0001.musicxml ..., or {"id", "title", "composer"} of each, which then
stand by composer and number; with "group" beside them they stay in their order, under these headings, and "whole" says that all of it is one exercise.
OUT.pieces: "PCS1", the length of the list, the list as JSON (id, title, composer, offset, length), then each score as MusicXML
without line breaks, packed with LZMA (xz) for iOS's own unpacker."""
import json, lzma, pathlib, re, struct, sys
import xml.etree.ElementTree as ET

names, folder, out = json.load(open(sys.argv[1])), pathlib.Path(sys.argv[2]), sys.argv[3]
found, seen = [], {}
for i, name in enumerate(names):
    file = folder / f"{i:04}.musicxml"
    if not file.exists():
        continue
    root = ET.parse(file).getroot()
    # What the app does not read: places on the page, sounds, breaks.
    for parent in root.iter():
        for child in list(parent):
            if child.tag in ("print", "defaults", "credit", "lyric", "harmony", "encoding", "supports", "stem"):
                parent.remove(child)
        for key in [k for k in parent.attrib if k.startswith(("default-", "relative-", "font-")) or k in ("width", "color", "placement", "bracket")]:
            del parent.attrib[key]
        if parent.text and not parent.text.strip():
            parent.text = None
        parent.tail = None
    if isinstance(name, dict):
        found.append((name["id"], name["title"], name["composer"], lzma.compress(ET.tostring(root, encoding="utf-8"), format=lzma.FORMAT_XZ, preset=6), {k: name[k] for k in ("group", "whole") if k in name}))
        continue
    path = pathlib.Path(name)
    title = re.sub(r"\s+", " ", path.stem.replace("_", " ")).strip()
    composer = next((c.text or "" for c in root.iter("creator") if c.get("type") == "composer"), "")
    composer = re.sub(r"(?i)^(composed|written|music|composer|words and music|comp\.?) ?(by|:)? ?", "", composer.split("\n")[0].strip())
    if len(composer) > 40 or re.search(r"(?i)arr[a.]|transcri|http|www", composer):
        composer = ""
    data = lzma.compress(ET.tostring(root, encoding="utf-8"), format=lzma.FORMAT_XZ, preset=6)
    ident = path.parent.name
    seen[ident] = seen.get(ident, 0) + 1
    if seen[ident] > 1:
        ident += f"-{seen[ident]}"
    found.append((ident, title, composer, data, {}))
if names and isinstance(names[0], dict) and "group" in names[0]:
    pass
elif names and isinstance(names[0], dict):
    found.sort(key=lambda f: (f[2].split()[-1], [int(n) for n in re.findall(r"(?:Op\. |No\. )(\d+)", f[1])], f[1].casefold()))
else:
    found.sort(key=lambda f: f[1].casefold())
offset, entries = 0, []
for ident, title, composer, data, more in found:
    entries.append({"id": ident, "title": title, "composer": composer, "offset": offset, "length": len(data), **more})
    offset += len(data)
for _ in range(3):      # the offsets count from the beginning of the file
    head = json.dumps(entries, ensure_ascii=False, separators=(",", ":")).encode()
    base, at = 8 + len(head), 0
    for e in entries:
        e["offset"], at = base + at, at + e["length"]
head = json.dumps(entries, ensure_ascii=False, separators=(",", ":")).encode()
assert 8 + len(head) == entries[0]["offset"], (len(head) + 8, entries[0]["offset"])
with open(out, "wb") as f:
    f.write(b"PCS1" + struct.pack("<I", len(head)) + head + b"".join(f[3] for f in found))
print(len(entries), "scores,", pathlib.Path(out).stat().st_size, "bytes; without composer:", sum(not e["composer"] for e in entries))
print([(e["title"], e["composer"]) for e in entries[::60]])
