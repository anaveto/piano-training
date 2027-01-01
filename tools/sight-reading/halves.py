"""halves.py SOURCES.json NAME.scores... > Halves.list: the extracts in 4/4 that their page counts in halves, by the sign for it or by a tempo mark.

SOURCES.json: as for make-extracts.py, {path, id}. The extracts themselves hold neither. One line for each, as Library.id names it: PIECE:BAR-BARS.
"""
import json, lzma, struct, sys
from multiprocessing import Pool
sys.path[:0] = [__file__.rsplit('/', 1)[0]]
import features


def halves(source):
    """The numbers of the bars that are counted in halves."""
    id, path = source
    try: part = features.load(path).find('part')
    except Exception as error: return id, str(error), {}
    found, metre, sign, mark = {}, None, False, None
    for index, bar in enumerate(part.findall('measure') if part is not None else []):
        time = bar.find('attributes/time')
        if time is not None and time.findtext('beats'): metre, sign, mark = (time.findtext('beats'), time.findtext('beat-type')), time.get('symbol') == 'cut', None
        # A half note that equals another note is no tempo.
        for own in bar.iter('metronome'):
            if own.findtext('per-minute'): mark = own.findtext('beat-unit') + '.' * len(own.findall('beat-unit-dot'))
        found.setdefault(int(bar.get('number')) if (bar.get('number') or '').isdigit() else index + 1, metre == ('4', '4') and (sign or mark == 'half'))
    return id, None, found


if __name__ == '__main__':
    wanted = {}
    for name in sys.argv[2:]:
        data = open(name, 'rb').read(); count, end, length = struct.unpack_from('<3I', data, 4)
        works = json.loads(lzma.decompress(data[end:end + length]))
        for at in range(16, 16 + 28 * count, 28):
            work, bar = struct.unpack_from('<2H', data, at); bars, _, _, *metre = data[at + 8:at + 13]
            if metre == [4, 4]: wanted.setdefault(works[work]['id'], []).append((bar, bars))
    # An exercise of Rhythms.scores has the id of its piece with an r after it.
    sources = {x['id']: x['path'] for x in json.load(open(sys.argv[1]))}
    paths = {id: path for id in wanted if (path := sources.get(id) or (sources.get(id[:-1]) if id.endswith('r') else None))}
    out = []
    with Pool(3) as pool:
        for id, error, found in pool.imap_unordered(halves, sorted(paths.items()), chunksize=20):
            if error: print(id, error, file=sys.stderr)
            out += [f'{id}:{bar}-{bars}' for bar, bars in wanted[id] if found.get(bar)]
    print('\n'.join(sorted(out)))
    print(f'{len(out)} of {sum(map(len, wanted.values()))} extracts in 4/4; {len(wanted) - len(paths)} pieces without a source', file=sys.stderr)
