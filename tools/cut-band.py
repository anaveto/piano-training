#!/usr/bin/env python3 -I
"""Cuts Band.sf2, the drums, the bass and the strings, out of a free sound file.

  cut-band.py MuseScore_General.sf2 OUT.sf2

MuseScore General (https://ftp.osuosl.org/pub/musescore/soundfont/MuseScore_General/, MIT licence) by S. Christian Collins, out of FluidR3 by Frank Wen
and Michael Cowgill. Of the drum kit only the drums that the app strikes stay (Styles.swift). Each sound keeps its own number among the melodic sounds
of General MIDI; the kit is number 0. Nothing is changed in the sounds but where they lie."""
import mmap, struct, sys

# From where (bank, program), as which program, and which keys of it.
WANTED = [((128, 0), 0, (36, 37, 38, 42, 44, 45, 51, 75)), ((0, 32), 32, None), ((0, 40), 40, None), ((0, 42), 42, None), ((0, 73), 73, None)]
INSTRUMENT, KEYS, SAMPLE = 41, 43, 53
source, out = sys.argv[1:3]
file = open(source, "rb"); data = mmap.mmap(file.fileno(), 0, access=mmap.ACCESS_READ)

def chunks(at, end):
    while at < end:
        size = struct.unpack_from("<I", data, at + 4)[0]
        yield data[at:at + 4], at + 8, size
        at += 8 + size + (size & 1)
parts, info = {}, []
for _, at, size in chunks(12, len(data)):
    for name, begin, long in chunks(at + 4, at + size):
        if data[at:at + 4] == b"INFO": info.append((name, data[begin:begin + long]))
        else: parts[name] = (begin, long)
def rows(name, form):
    begin, long = parts[name]; size = struct.calcsize(form)
    return [struct.unpack_from(form, data, begin + size * i) for i in range(long // size)]
MOD = "<HHhHH"
presets, pbags, pmods, pgens = rows(b"phdr", "<20sHHHIII"), rows(b"pbag", "<HH"), rows(b"pmod", MOD), rows(b"pgen", "<HH")
instruments, ibags, imods, igens, samples = rows(b"inst", "<20sH"), rows(b"ibag", "<HH"), rows(b"imod", MOD), rows(b"igen", "<HH"), rows(b"shdr", "<20sIIIIIBbHH")

def zones(first, last, bags, gens, mods):
    return [(gens[bags[z][0]:bags[z + 1][0]], mods[bags[z][1]:bags[z + 1][1]]) for z in range(first, last)]
def strikes(gens, keys):
    """Whether the zone has one of these keys; without a range it has all."""
    own = next((v for g, v in gens if g == KEYS), None)
    return keys is None or own is None or any((own & 255) <= k <= own >> 8 for k in keys)

made, kept, sounds = [], {}, {}          # presets; (instrument, keys) and samples with their new numbers
def sample(number):
    if number not in sounds:
        sounds[number] = len(sounds)
        if samples[number][9] & 0xE and samples[number][8] != number: sample(samples[number][8])   # the other side of a stereo sound
    return sounds[number]
for (bank, program), number, keys in WANTED:
    at = next(i for i, p in enumerate(presets[:-1]) if (p[2], p[1]) == (bank, program))
    own = []
    for gens, mods in zones(presets[at][3], presets[at + 1][3], pbags, pgens, pmods):
        if not strikes(gens, keys): continue
        out_gens = []
        for g, v in gens:
            if g == INSTRUMENT:
                if (v, keys) not in kept:
                    inner = [([(a, sample(b) if a == SAMPLE else b) for a, b in z], m) for z, m in zones(instruments[v][1], instruments[v + 1][1], ibags, igens, imods) if strikes(z, keys)]
                    kept[v, keys] = (len(kept), instruments[v][0], inner)
                v = kept[v, keys][0]
            out_gens.append((g, v))
        own.append((out_gens, mods))
    made.append((presets[at][0], number, own))

def block(name, body): return name + struct.pack("<I", len(body)) + body + b"\0" * (len(body) & 1)
def written(all_, head):
    """Heads, bags, modulators and generators of presets or instruments, each with its last row."""
    heads, bags, mods, gens = b"", b"", b"", b""; count = [0, 0, 0]
    for row in all_:
        heads += head(row, count[0])
        for g, m in row[-1]:
            bags += struct.pack("<HH", count[2], count[1]); count[0] += 1; count[1] += len(m); count[2] += len(g)
            mods += b"".join(struct.pack(MOD, *x) for x in m); gens += b"".join(struct.pack("<HH", *x) for x in g)
    return heads + head(None, count[0]), bags + struct.pack("<HH", count[2], count[1]), mods + bytes(10), gens + bytes(4)
p = written(sorted(made, key=lambda m: m[1]), lambda r, n: struct.pack("<20sHHHIII", r[0] if r else b"EOP", r[1] if r else 0, 0, n, 0, 0, 0))
i = written(list(kept.values()), lambda r, n: struct.pack("<20sH", r[1] if r else b"EOI", n))
sound, heads = bytearray(), b""
for number, new in sounds.items():
    name, start, end, loop, loop_end, rate, key, cents, link, kind = samples[number]; at = len(sound) // 2
    sound += data[parts[b"smpl"][0] + 2 * start:parts[b"smpl"][0] + 2 * end] + bytes(2 * 46)
    heads += struct.pack("<20sIIIIIBbHH", name, at, at + end - start, at + loop - start, at + loop_end - start, rate, key, cents, sounds.get(link, 0) if kind & 0xE else 0, kind)
heads += struct.pack("<20sIIIIIBbHH", b"EOS", *[0] * 9)
body = b"sfbk" + block(b"LIST", b"INFO" + b"".join(block(*x) for x in info)) + block(b"LIST", b"sdta" + block(b"smpl", bytes(sound))) + block(b"LIST", b"pdta" + b"".join(
    block(n, b) for n, b in ((b"phdr", p[0]), (b"pbag", p[1]), (b"pmod", p[2]), (b"pgen", p[3]), (b"inst", i[0]), (b"ibag", i[1]), (b"imod", i[2]), (b"igen", i[3]), (b"shdr", heads))))
open(out, "wb").write(block(b"RIFF", body))
print(len(made), "sounds,", len(kept), "instruments,", len(sounds), "samples,", len(body) + 8, "bytes")
for (_, number, own) in made: print(number, sum(2 * (samples[n][2] - samples[n][1]) for n, new in sounds.items() if any((SAMPLE, new) in g for k in kept.values() for g, _ in k[2] if any((INSTRUMENT, k[0]) in z for z, _ in own))), "bytes")
