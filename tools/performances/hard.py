"""How hard a recording is to play, from its notes: learned from the pieces whose level is known, levels 0 to 10."""
import json, lzma, struct, sys
import numpy as np

def features(a):
    """a: seconds, key, velocity, length of each note"""
    on, key = a[:, 0], a[:, 1]; first = np.concatenate([[True], np.diff(on) > 0.045]); group = np.cumsum(first) - 1; times = on[first]; size = np.bincount(group)
    top = np.full(len(times), -1.0); np.maximum.at(top, group, key); low = np.full(len(times), 200.0); np.minimum.at(low, group, key); whole = max(5.0, on[-1] - on[0])
    # notes and strokes in each stretch of 3 s
    bins = np.arange(on[0], on[-1] + 3, 3); notes = np.histogram(on, bins)[0] / 3; strikes = np.histogram(times, bins)[0] / 3; notes = notes[notes > 0]; strikes = strikes[strikes > 0]
    split = np.median(key); left, right = key[key < split], key[key >= split]
    return np.array([1, np.median(notes), np.percentile(notes, 90), np.median(strikes), np.percentile(strikes, 90), size.mean(), np.percentile(size, 90), np.mean(top - low), np.percentile(top - low, 90), np.abs(np.diff(top)).mean(), np.abs(np.diff(low)).mean(),
                     key.max() - key.min(), len(set(key.tolist())), np.log(whole), np.log(len(on)), np.std(a[:, 2]), len(set((key % 12).tolist())) , np.log1p(np.percentile(strikes, 97))])

def learn(X, y, weight=3.0):
    # Few pieces of known level are easy: without weights every easy one is reckoned a level too hard.
    band = np.clip(y.astype(int), 2, 9); w = (1 / np.bincount(band, minlength=10)[band]) ** 0.75; w *= len(y) / w.sum()
    middle, spread = np.average(X[:, 1:], axis=0, weights=w), X[:, 1:].std(0) + 1e-9; Z = np.c_[np.ones(len(X)), (X[:, 1:] - middle) / spread]
    own = np.linalg.solve((Z * w[:, None]).T @ Z + weight * np.diag([0] + [1] * (Z.shape[1] - 1)), (Z * w[:, None]).T @ y)
    return lambda x: np.clip(np.c_[np.ones(len(np.atleast_2d(x))), (np.atleast_2d(x)[:, 1:] - middle) / spread] @ own, 0.5, 10)

def read(path):
    """(entry, notes) of a Performances.data"""
    data = open(path, "rb").read(); size = struct.unpack("<I", data[4:8])[0]; head = json.loads(data[8:8 + size])
    files = {1: data} | {n: open(path.replace(".data", "-%d.data" % n), "rb").read() for n in {e["part"] for e in head["performances"] if "part" in e}}
    def notes(e):
        raw = lzma.decompress(files[e.get("part", 1)][e["offset"]:e["offset"] + e["length"]]); n = len(raw) // 6; return np.c_[np.cumsum(np.frombuffer(raw, "<u2", n)) / 1000, np.frombuffer(raw, "u1", n, 4 * n), np.frombuffer(raw, "u1", n, 5 * n), np.frombuffer(raw, "<u2", n, 2 * n) / 250]
    return head, notes

def known(path, levels, shares, most=3):
    head, notes = read(path); X, y, piece, seen = [], [], [], {}
    for e in head["performances"]:
        p = e["piece"]
        if p.endswith(("-prelude", "-fugue")): continue   # 90 pieces of one work would weigh too much
        if levels.get(p, 99) > 10 or shares.get((p, e["id"]), (0, 0))[0] < 0.85 or shares[(p, e["id"])][1] < 0.8 or shares[(p, e["id"])][2] < 0.6 or seen.get(p, 0) >= most: continue
        seen[p] = seen.get(p, 0) + 1; X.append(features(notes(e))); y.append(levels[p]); piece.append(p)
    return np.array(X), np.array(y), np.array(piece)

if __name__ == "__main__":
    folder = sys.argv[1] + "/"; levels = json.load(open(folder + "levels.json")); shares = {}
    for line in open(folder + "shares.tsv"):
        f = line.rstrip("\n").split("\t")
        if len(f) == 9: shares[(f[0], f[1])] = (float(f[2]), float(f[3]), float(f[4]))
    X, y, piece = known(folder + "Candidates.data", levels, shares); names = sorted(set(piece)); rng = np.random.default_rng(1); fold = dict(zip(names, rng.integers(0, 5, len(names)))); f = np.array([fold[p] for p in piece]); out = np.zeros(len(y))
    for k in range(5): out[f == k] = learn(X[f != k], y[f != k])(X[f == k])
    print(len(names), "pieces,", len(y), "recordings; off by", np.round(np.percentile(np.abs(out - y), [50, 80, 95]), 2), "levels; correlation", round(np.corrcoef(out, y)[0, 1], 2), "against always the middle:", round(float(np.median(np.abs(y - np.median(y)))), 2))
