"""swing.py IN MARKS.json OUT: writes into a file of extracts (.scores) or of lead sheets (.leads) where the page asks for swing.

MARKS.json: {file: {piece id: marks}}, the marks of an extract as [[bar of the extract from 0, 8 | 16 | 0], ...] for swung eighths, swung
sixteenths and straight; of extracts by "first bar-bars-line", of lead sheets a list in the order of their extracts, null where none.
In a .scores file each such extract gets the attribute `swing` on its root, "tick:8 tick:0" (Engraver.swift, Music), and the bits 13 and 14 of its
difficulties say 1 for swung eighths, 2 for sixteenths, 3 for a change inside. In a .leads file it gets `swing`, [[tick, 8], ...].
A whole song of a lead sheet has its marks under "id/song", by its bars as they are played; it gets the same `swing`.
"either" in place of the marks of an extract, or "id/either": true for a tune: even on the page, and as right when it is swung. The attribute is then
`swing="either"`, and the tune gets `either`.
Marks that IN has already stay, and everything else stays as it is, which is checked before OUT is written.
"""
import json, lzma, os, re, struct, sys
import xml.etree.ElementTree as ET

KINDS = {0: 0, 8: 1, 16: 2}


def begins(text):
    """Where each bar begins, in ticks."""
    out = [0]
    for bar in ET.fromstring(text).find('part').findall('measure'):
        now = longest = 0
        for e in bar:
            if e.tag in ('note', 'forward') and e.find('chord') is None: now += int(e.findtext('duration') or 0)
            elif e.tag == 'backup': now -= int(e.findtext('duration'))
            longest = max(longest, now)
        out.append(out[-1] + longest)
    return out


def scores(data, marks):
    count, end, length = struct.unpack_from('<III', data, 4); names = json.loads(lzma.decompress(data[end:end + length]))
    heads = [bytearray(data[16 + 28 * i:44 + 28 * i]) for i in range(count)]; texts, marked = {}, 0
    blocks = [data[n['offset']:n['offset'] + n['length']] for n in names]
    for head in heads:
        piece, bar, flags, line = struct.unpack_from('<HHHH', head); own = marks.get(names[piece]['id'], {}).get(f'{bar}-{head[8]}-{line}')
        if own is None: continue
        assert flags >> 13 == 0, 'marked already'
        if piece not in texts: texts[piece] = lzma.decompress(blocks[piece]).decode().split('\n')
        at = begins(texts[piece][line]); text = own if own == 'either' else ' '.join(f'{at[b]}:{kind}' for b, kind in own)
        texts[piece][line] = re.sub(r'^(<score-partwise[^>]*)>', lambda m: f'{m[1]} swing="{text}">', texts[piece][line], count=1)
        struct.pack_into('<H', head, 4, flags | (0 if own == 'either' else 3 if len(own) > 1 else KINDS[own[0][1]]) << 13); marked += 1
    for piece, lines in texts.items():
        was, now = [re.sub(r'(?m)^(<score-partwise[^>]*) swing="[\w: ]+"', r'\1', text) for text in (lzma.decompress(blocks[piece]).decode(), '\n'.join(lines))]
        assert now == was
        blocks[piece] = lzma.compress('\n'.join(lines).encode(), preset=6)
    offset = 16 + 28 * count
    for name, block in zip(names, blocks): name['offset'], name['length'] = offset, len(block); offset += len(block)
    last = lzma.compress(json.dumps(names, ensure_ascii=False).encode(), preset=6)
    return data[:4] + struct.pack('<III', count, offset, len(last)) + b''.join(heads) + b''.join(blocks) + last, count, marked


def leads(data, marks):
    works, count, marked = json.loads(lzma.decompress(data)), 0, 0
    def plain(): return json.dumps([{**{k: v for k, v in work.items() if k != 'either'}, 'extracts': [{k: v for k, v in e.items() if k != 'swing'} for e in work['extracts']], 'song': {k: v for k, v in work.get('song', {}).items() if k != 'swing'}} for work in works])
    was = plain()
    for work in works:
        own = marks.get(work['id']) or [None] * len(work['extracts'])
        for part, mark in [*zip(work['extracts'], own, strict=True)] + [(work.get('song'), marks.get(work['id'] + '/song'))]:
            if not mark: continue
            swing = [[bar * 1920 * part['time'][0] // part['time'][1], kind] for bar, kind in mark]
            assert part.get('swing', swing) == swing, 'marked otherwise'
            part['swing'] = swing; marked += 1
        if marks.get(work['id'] + '/either'): work['either'] = True; marked += 1
        count += len(work['extracts'])
    assert plain() == was
    return lzma.compress(json.dumps(works, ensure_ascii=False, separators=(',', ':')).encode(), preset=9), count, marked


if __name__ == '__main__':
    source, marks, target = sys.argv[1:4]; name = os.path.basename(source); data = open(source, 'rb').read()
    own = json.load(open(marks)).get(name, {}); new, count, marked = (leads if name.endswith('.leads') else scores)(data, own) if own else (data, None, 0)
    wanted = sum(1 if k.endswith(('/song', '/either')) else sum(1 for x in (v if isinstance(v, list) else v.values()) if x) for k, v in own.items()); assert marked == wanted, f'{marked} of {wanted} marks set'
    open(target, 'wb').write(new)
    print(f'{name}: {count} extracts, {marked} marked, {len(data)} bytes before, {len(new)} after')
