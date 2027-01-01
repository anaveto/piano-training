"""add-reach.py OUT FILE.scores...: the same files in the folder OUT with how far one hand has to reach in each extract, bits 1 to 7 of byte 9 of its row, where a file does
not have it yet (make-extracts.py writes it since version 37). The music stays as it is, byte for byte. The first four letters become SRB4: an app before version 37 takes these
bits for a part of the mode, and does not open such a file. Hymns, music in four parts and masses are played by both hands as they share the voices."""
import sys, os, struct, lzma, json, collections, xml.etree.ElementTree as ET
from multiprocessing import Pool
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import extracts

SHARED = {'Hymns', 'Four parts'}


def piece(job):
    """How far each extract of a piece reaches."""
    block, shared = job
    return [min(127, extracts.reach(ET.fromstring(text), shared=shared)) for text in lzma.decompress(block).decode().split('\n')]


if __name__ == '__main__':
    out, paths = sys.argv[1], sys.argv[2:]; os.makedirs(out, exist_ok=True)
    with Pool(int(os.environ.get('JOBS', 8))) as pool:
        for path in paths:
            data = bytearray(open(path, 'rb').read()); count, offset, length = struct.unpack('<III', data[4:16]); name = os.path.basename(path)
            works = json.loads(lzma.decompress(data[offset:offset + length]))
            jobs = [(bytes(data[w['offset']:w['offset'] + w['length']]), w['style'] in SHARED or name == 'Masses.scores') for w in works]
            far = pool.map(piece, jobs, chunksize=8); reaches = collections.Counter()
            for at in range(16, 16 + 28 * count, 28):
                own, line = struct.unpack('<H', data[at:at + 2])[0], struct.unpack('<H', data[at + 6:at + 8])[0]
                data[at + 9] = data[at + 9] & 1 | far[own][line] << 1; reaches[far[own][line]] += 1
            data[:4] = b'SRB4'
            with open(os.path.join(out, name), 'wb') as f: f.write(data)
            print(f'{name}: {count} extracts; up to an octave {sum(n for r, n in reaches.items() if r <= 12)}, a ninth {sum(n for r, n in reaches.items() if 12 < r <= 14)}, '
                  f'a tenth {sum(n for r, n in reaches.items() if 14 < r <= 16)}, wider {sum(n for r, n in reaches.items() if r > 16)}', flush=True)
