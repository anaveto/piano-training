#!/usr/bin/env python3
"""Makes PianoTraining/Meaning.vectors, the table of what words mean that the search looks up (Meaning.swift), from a model
of Model2Vec (MIT licence): a vector for each part of a word, with no runtime. Needs numpy.
    mkdir -p build/m2v/8M; cd build/m2v/8M
    for f in tokenizer.json model.safetensors; do curl -sSLO https://huggingface.co/minishlab/potion-base-8M/resolve/main/$f; done; cd -
    python3 tools/make-meaning.py build/m2v/8M PianoTraining/Meaning.vectors
The file: how many parts, how many numbers each, how many bytes of text (UInt32 each); the parts, sorted, a line each; the
place of each by how frequent it is (UInt16); what its numbers are multiplied by (Float32); the numbers, eight bits each.
"""
import json, struct, sys
import numpy as np

folder, to = sys.argv[1:3]
raw = open(f"{folder}/model.safetensors", "rb").read()
size = struct.unpack("<Q", raw[:8])[0]
table = json.loads(raw[8:8 + size])["embeddings"]
vectors = np.frombuffer(raw, np.float32, int(np.prod(table["shape"])), 8 + size + table["data_offsets"][0]).reshape(table["shape"])
vocabulary = json.load(open(f"{folder}/tokenizer.json"))["model"]["vocab"]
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
