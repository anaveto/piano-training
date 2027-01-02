"""one-hand.py LEVELS.pkl OUT FILE.scores...: the same files in the folder OUT with the level of each hand alone, in every key, for an exercise in which one hand plays. Needs scikit-learn (pip).

LEVELS.pkl: the model for the level (levels.py), the same as for both hands; it reads the notes of one staff as it reads those of both. The file stays as it is, byte for byte, and gets behind its names: "HND1", UInt32 number of extracts, and as
xz 30 bytes for each extract: the level of the right hand in 15 keys, from seven flats to seven sharps, then that of the left, in 25ths; 0 where a hand has fewer than four notes. An app that does not know it reads what stands before.
A tool that writes a .scores file anew (make-extracts.py, same.py, slurs.py, titles.py, swing.py) leaves it out: this one runs last. JOBS: how many processes (4).
"""
import importlib.util, json, lzma, os, pickle, struct, sys, xml.etree.ElementTree as ET
os.environ.setdefault('OMP_NUM_THREADS', '1')
from multiprocessing import Pool
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, HERE)
import extracts, features

MARK, KEYS = b'HND1', range(-7, 8)


def wholes():
    """make-wholes.py, for a score that is read once for all keys."""
    spec = importlib.util.spec_from_file_location('make_wholes', f'{HERE}/make-wholes.py'); module = importlib.util.module_from_spec(spec); spec.loader.exec_module(module); return module


def alone(bars, staff): return [[[n for n in notes if n[3] == staff], *more] for notes, *more in bars]


def each(block):
    """Of each extract of a piece the features of the right and of the left hand alone in every key, or nothing."""
    out = []
    for text in lzma.decompress(block).decode().split('\n'):
        root = ET.fromstring(text); shape, old, places = tool.Shape(root), int(root.findtext('.//key/fifths')), extracts.places(root)
        rows = [shape.rows(sharps, extracts.way(*places, sharps - old) if sharps != old else 0) for sharps in KEYS]
        out.append([[features.feats(alone(own, staff)) for own in rows] for staff in (1, 2)])
    return out


def without(data):
    """The file without what this tool has put behind it before."""
    _, end, length = struct.unpack_from('<3I', data, 4); return data[:end + length]


def levels(model, found):
    """30 bytes for each extract."""
    flat = [row for hands in found for hand in hands for row in hand]; there = [i for i, row in enumerate(flat) if row]; out = bytearray(len(flat))
    for i, level in zip(there, model.level([flat[i] for i in there]) if there else []): out[i] = round(25 * min(10, max(.5, level)))
    return bytes(out)


tool = wholes()

if __name__ == '__main__':
    model, out, paths = pickle.load(open(sys.argv[1], 'rb')), sys.argv[2], sys.argv[3:]; os.makedirs(out, exist_ok=True)
    with Pool(int(os.environ.get('JOBS', 4))) as pool:
        for path in paths:
            data = without(open(path, 'rb').read()); count, end, length = struct.unpack_from('<3I', data, 4); works = json.loads(lzma.decompress(data[end:end + length]))
            found = pool.map(each, [data[w['offset']:w['offset'] + w['length']] for w in works], chunksize=8)
            at = [struct.unpack_from('<4H', data, 16 + 28 * i) for i in range(count)]; own = levels(model, [found[work][line] for work, _, _, line in at])
            with open(os.path.join(out, os.path.basename(path)), 'wb') as f: f.write(data + MARK + struct.pack('<I', count) + lzma.compress(own, preset=9))
            print(f'{os.path.basename(path)}: {count} extracts; without a level: right hand {sum(not any(own[30 * i:30 * i + 15]) for i in range(count))}, left hand {sum(not any(own[30 * i + 15:30 * i + 30]) for i in range(count))}', flush=True)
