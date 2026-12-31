#!/usr/bin/env python3
"""Makes PianoTraining/Meaning.vectors, the table of what words mean that the search looks up (Meaning.swift), from a model
of Model2Vec (MIT licence): a vector for each part of a word, with no runtime. The table is then trained on the subject:
PianoTraining/Meaning.words has settings of piano apps, those of this app and invented ones, each with its explanation and
searches for it (name | explanation | search | search ...), and the parts of words that stand there move until a search
is nearer to its own setting than to the others. It learns the words, not the settings: one added later is found as well.
Needs numpy and torch.
    mkdir -p build/m2v/8M; cd build/m2v/8M
    for f in tokenizer.json model.safetensors; do curl -sSLO https://huggingface.co/minishlab/potion-base-8M/resolve/main/$f; done; cd -
    python3 tools/make-meaning.py build/m2v/8M PianoTraining/Meaning.vectors [names that are left out of the training, a line each]
The file: how many parts, how many numbers each, how many bytes of text (UInt32 each); the parts, sorted, a line each; the
place of each by how frequent it is (UInt16); what its numbers are multiplied by (Float32); the numbers, eight bits each.
"""
import json, random, re, struct, sys, unicodedata
from pathlib import Path
import numpy as np, torch
from torch.nn.functional import cross_entropy, embedding_bag, normalize

folder, to = sys.argv[1:3]
left_out = set(open(sys.argv[3]).read().splitlines()) if len(sys.argv) > 3 else set()
raw = open(f"{folder}/model.safetensors", "rb").read()
size = struct.unpack("<Q", raw[:8])[0]
table = json.loads(raw[8:8 + size])["embeddings"]
vectors = np.frombuffer(raw, np.float32, int(np.prod(table["shape"])), 8 + size + table["data_offsets"][0]).reshape(table["shape"])
vocabulary = json.load(open(f"{folder}/tokenizer.json"))["model"]["vocab"]

def parts_of(text):
    text = "".join(c for c in unicodedata.normalize("NFD", text.lower().replace("'", "").replace("’", "")) if not unicodedata.combining(c))
    found = []
    for word in re.findall(r"[a-z0-9]+", text):
        at = 0
        while at < len(word):
            end = next(end for end in range(len(word), at, -1) if ("##" if at else "") + word[at:end] in vocabulary)
            found.append(vocabulary[("##" if at else "") + word[at:end]]); at = end
    return found

torch.manual_seed(1); random.seed(1); torch.set_num_threads(4)
names, abouts, pairs = [], [], []
for line in open(Path(__file__).parent.parent / "PianoTraining/Meaning.words"):
    name, about, *searches = (part.strip() for part in line.split("|"))
    if name in left_out or not parts_of(name): continue
    pairs += [(parts, len(names)) for parts in map(parts_of, searches) if parts]
    names.append(parts_of(name)); abouts.append(parts_of(name + " " + about))
first, moved = torch.tensor(vectors), torch.zeros(vectors.shape, requires_grad=True)
ways = torch.optim.Adam([moved], lr=0.1)
def vector(lists, table):
    starts = torch.tensor(np.cumsum([0] + [len(one) for one in lists[:-1]]))
    return normalize(embedding_bag(torch.tensor([part for one in lists for part in one]), table, starts, mode="mean"), dim=1)
for _ in range(8):
    random.shuffle(pairs)
    for at in range(0, len(pairs), 256):
        some, now = pairs[at:at + 256], first + moved
        near = vector([parts for parts, _ in some], now) @ (vector(names, now) + vector(abouts, now)).T / 2
        loss = cross_entropy(9 * near, torch.tensor([own for _, own in some]), label_smoothing=0.05)
        ways.zero_grad(); loss.backward(); ways.step()
print(len(names), "settings,", len(pairs), "searches, loss", round(loss.item(), 2))
vectors = (first + moved).detach().numpy()

# What is typed in English: no other writings, no marks of the model's own.
parts = sorted((part.encode(), place) for part, place in vocabulary.items() if part.isascii() and not part.startswith("["))
chosen = vectors[[place for _, place in parts]]
scale = np.maximum(np.abs(chosen).max(axis=1), 1e-9) / 127
text = b"\n".join(part for part, _ in parts)
text += b"\n" * (4 - len(text) % 4)
with open(to, "wb") as file:
    file.write(struct.pack("<III", len(parts), vectors.shape[1], len(text)) + text)
    ranks = np.array([place for _, place in parts], "<u2")
    file.write(ranks.tobytes() + bytes(-len(ranks) * 2 % 4) + scale.astype("<f4").tobytes() + np.round(chosen / scale[:, None]).astype(np.int8).tobytes())
print(len(parts), "parts,", vectors.shape[1], "numbers each")
