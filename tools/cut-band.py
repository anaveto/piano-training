#!/usr/bin/env python3 -I
"""Makes Band.sf2, the drums, the bass and the strings, out of free sounds.

  cut-band.py MuseScore_General.sf2 OUT.sf2 [SETS]      (with SETS it needs numpy and ffmpeg)

MuseScore General (https://ftp.osuosl.org/pub/musescore/soundfont/MuseScore_General/, MIT licence) by S. Christian Collins, out of FluidR3 by Frank Wen
and Michael Cowgill. Of the drum kit only the drums that the app strikes stay (Styles.swift). Each sound keeps its own number among the melodic sounds
of General MIDI; the kit is number 0. Nothing is changed in the sounds but where they lie.

SETS: a folder with recordings of three free sets, which take the place of the kit, the violin and the cello: virtuosity_drums-files
(https://github.com/sfzinstruments/virtuosity_drums, CC0), three strengths of each drum in place of one; VSCO-2-CE-files (https://github.com/sgossner/VSCO-2-CE, CC0),
a violin whose tone is there after 30 ms in place of 70; sso-files (https://github.com/peastman/sso, CC Sampling Plus 1.0), a cello after 60 ms in place of 140.
Each recording begins where its sound begins; a drum is as loud as the one that it replaces, and the keys of the strings are as loud as each other. A held tone goes on in a loop of up to 3 s."""
import glob, math, mmap, os, re, struct, subprocess, sys

# From where (bank, program), as which program, and which keys of it.
WANTED = [((128, 0), 0, (36, 37, 38, 42, 44, 45, 51, 75)), ((0, 32), 32, None), ((0, 40), 40, None), ((0, 42), 42, None), ((0, 73), 73, None)]
INSTRUMENT, KEYS, SAMPLE = 41, 43, 53
source, out = sys.argv[1:3]
sets = sys.argv[3] if len(sys.argv) > 3 else None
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

extra = {}                               # a sample's own name: (name, sound, loop from, loop to, rate, key, cents)
if sets:
    import numpy as np
    RATE = 44100
    def recording(path): return np.frombuffer(subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-ac", "1", "-ar", str(RATE), "-f", "f32le", "-"], capture_output=True, check=True).stdout, dtype="<f4").astype(float)
    def strength(x, rate, held):
        """How loud: of a held tone the middle of what is held, of a stroke its loudest 50 ms."""
        w = int(rate * 0.05); n = max(1, len(x) // w); power = np.mean(x[:n * w].reshape(-1, w) ** 2, axis=1) if len(x) >= w else np.array([np.mean(x ** 2)])
        return math.sqrt(np.median(power[n // 5:]) if held else power.max())
    def before(number): name, start, end, *_, rate, key, cents, _, _ = samples[number]; return np.frombuffer(data, dtype="<i2", count=end - start, offset=parts[b"smpl"][0] + 2 * start) / 32768, rate
    def add(name, x, key, loop=None):
        extra[name] = (name, np.clip(np.round(x * 32767), -32767, 32767).astype("<i2").tobytes(), *(loop or (0, 0)), RATE, key, 0); sounds[name] = len(sounds); return sounds[name]
    def used(program): return [n for (_, p, own) in made if p == program for z, _ in own for g, v in z if g == INSTRUMENT for k in kept.values() if k[0] == v for g2, _ in k[2] for a, b in g2 if a == SAMPLE for n, new in sounds.items() if new == b]
    LOW, STRONG, LOOPED, ROOT, RELEASE = KEYS, 44, 54, 58, 38
    def seconds(t): return round(1200 * math.log2(t)) & 0xFFFF
    # The drums: folder and name, the strengths taken as soft, middle and loud, seconds.
    KIT = {36: ("mid/kick/mid_kick_snon_vl{}_rr1.flac", (2, 3, 4), 0.8), 38: ("mid/snare/mid_snare_center_vl{}.flac", (10, 20, 30), 0.6), 37: ("mid/snare/mid_snare_crossstick_vl{}.flac", (5, 9, 14), 0.4), 42: ("mid/hh/mid_hh_closed_vl{}_rr1.flac", (2, 3, 4), 0.5),
           44: ("mid/hh/mid_hh_pedal_vl{}_rr1.flac", (1, 2, 3), 0.5), 45: ("mid/ltom/mid_ltom_center_vl{}.flac", (5, 9, 14), 1.4), 51: ("mid/ride/mid_ride_ride_vl{}_rr1.flac", (1, 2, 3), 3.0), 75: ("perc/mid/claves/Claves1_Hit_v{}_rr1_Mid.wav", (1, 2, 3), 0.4)}
    own = {k: next(b for (_, p, z0) in made if p == 0 for z, _ in z0 for g, v in z if g == INSTRUMENT for i in kept.values() if i[0] == v for g2, _ in i[2] if any(a == KEYS and (c & 255) <= k <= c >> 8 for a, c in g2) for a, b in g2 if a == SAMPLE) for k in KIT}
    number = {new: n for n, new in sounds.items()}; inner = []
    for key, (name, layers, long) in KIT.items():
        loud = strength(*before(number[own[key]]), False)
        for (low, high), layer in zip(((0, 50), (51, 88), (89, 127)), layers):
            x = recording(f"{sets}/virtuosity_drums-files/Samples/{name.format(layer)}"); top = np.abs(x).max(); x = x[max(0, int(np.argmax(np.abs(x) > 0.05 * top)) - 44):][:int(long * RATE)]
            fade = min(len(x) // 3, RATE // 5); x[-fade:] *= np.linspace(1, 0, fade) ** 2; x *= loud / strength(x, RATE, False); x *= min(1, 0.98 / np.abs(x).max())
            inner.append(([(KEYS, key | key << 8), (STRONG, low | high << 8), (RELEASE, seconds(long)), (LOOPED, 0), (ROOT, key), (SAMPLE, add(f"drum {key} {layer}", x, key))], []))
    kits = {"drums": ("Kit", inner)}
    LETTERS = dict(zip("cdefgab", (0, 2, 4, 5, 7, 9, 11)))
    for program, called, pattern, long in ((40, "Violin", "VSCO-2-CE-files/Strings/Solo Violin/Arco Vib/*_f.wav", 4.0), (42, "Cello", "sso-files/Sonatina Symphonic Orchestra/Samples-looped/Cello/cello-[a-g]*", 3.5)):
        tones = []
        for path in glob.glob(f"{sets}/{pattern}"):
            m = re.search(r"[_-]([a-gA-G])(#?)(\d)[_.]", os.path.basename(path)); tones.append((LETTERS[m[1].lower()] + (m[2] == "#") + 12 * (int(m[3]) + 1), path))
        tones = sorted(dict(tones).items()); inner = []; cut = []
        for key, path in tones:
            x = recording(path); top = np.abs(x[:RATE]).max(); x = x[max(0, int(np.argmax(np.abs(x) > 0.02 * top)) - 44):][:int(long * RATE)]; end = len(x) - RATE // 20; into = min(RATE, end // 3); turn = min(RATE // 4, into // 2)
            # The end of the loop goes over into what comes before its beginning.
            x = x[:end].copy(); ramp = np.linspace(0, 1, turn); x[end - turn:] = x[end - turn:] * np.sqrt(1 - ramp) + x[into - turn:into] * np.sqrt(ramp)
            # All keys are as loud as each other in what a note of a tune has of them, the first 0.8 s; the app sets how loud the instrument is.
            cut.append((key, x / math.sqrt(np.mean(x[RATE // 20:RATE * 4 // 5] ** 2)), into, end))
        most = max(np.abs(x).max() for _, x, _, _ in cut); print(called, "at", round(20 * math.log10(0.98 / most), 1), "dB, before", *(round(20 * math.log10(strength(*before(n), True)), 1) for n in used(program)))
        for i, (key, x, into, end) in enumerate(cut):
            x = x * 0.98 / most
            low = 0 if i == 0 else (tones[i - 1][0] + key) // 2 + 1; high = 127 if i + 1 == len(tones) else (key + tones[i + 1][0]) // 2
            inner.append(([(KEYS, low | high << 8), (RELEASE, seconds(0.25)), (LOOPED, 1), (ROOT, key), (SAMPLE, add(f"{called} {key}", np.concatenate([x, x[into:into + 64]]), key, (into, end)))], []))
        kits[program] = (called, inner)
    for what, (called, inner) in kits.items():
        program = 0 if what == "drums" else what
        kept[what, "set"] = (len(kept), called.encode(), inner); place = next(i for i, m in enumerate(made) if m[1] == program); made[place] = (called.encode(), program, [([(INSTRUMENT, kept[what, "set"][0])], [])])
    # What nothing uses any more goes out.
    used_ = {v for m in made for z, _ in m[2] for g, v in z if g == INSTRUMENT}; order = {k[0]: i for i, k in enumerate(k for k in kept.values() if k[0] in used_)}
    left = {b for k in kept.values() if k[0] in used_ for g, _ in k[2] for a, b in g if a == SAMPLE}; new = {}
    for n, old in list(sounds.items()):
        if old in left or (n not in extra and samples[n][9] & 0xE and sounds.get(samples[n][8]) in left): new[old] = len(new); sounds[n] = new[old]
        else: del sounds[n]
    kept = {i: (order[k[0]], k[1], [([(a, new[b] if a == SAMPLE else b) for a, b in g], m) for g, m in k[2]]) for i, k in enumerate(kept.values()) if k[0] in used_}
    made = [(name, program, [([(g, order[v] if g == INSTRUMENT else v) for g, v in z], m) for z, m in zones_]) for name, program, zones_ in made]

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
    if number in extra:
        name, body, loop, loop_end, rate, key, cents = extra[number]; at = len(sound) // 2; sound += body + bytes(2 * 46)
        heads += struct.pack("<20sIIIIIBbHH", name.encode(), at, at + len(body) // 2, at + loop, at + loop_end, rate, key, cents, 0, 1)
        continue
    name, start, end, loop, loop_end, rate, key, cents, link, kind = samples[number]; at = len(sound) // 2
    sound += data[parts[b"smpl"][0] + 2 * start:parts[b"smpl"][0] + 2 * end] + bytes(2 * 46)
    heads += struct.pack("<20sIIIIIBbHH", name, at, at + end - start, at + loop - start, at + loop_end - start, rate, key, cents, sounds.get(link, 0) if kind & 0xE else 0, kind)
heads += struct.pack("<20sIIIIIBbHH", b"EOS", *[0] * 9)
body = b"sfbk" + block(b"LIST", b"INFO" + b"".join(block(*x) for x in info)) + block(b"LIST", b"sdta" + block(b"smpl", bytes(sound))) + block(b"LIST", b"pdta" + b"".join(
    block(n, b) for n, b in ((b"phdr", p[0]), (b"pbag", p[1]), (b"pmod", p[2]), (b"pgen", p[3]), (b"inst", i[0]), (b"ibag", i[1]), (b"imod", i[2]), (b"igen", i[3]), (b"shdr", heads))))
open(out, "wb").write(block(b"RIFF", body))
print(len(made), "sounds,", len(kept), "instruments,", len(sounds), "samples,", len(body) + 8, "bytes")
for (_, number, own) in made: print(number, sum(len(extra[n][1]) if n in extra else 2 * (samples[n][2] - samples[n][1]) for n, new in sounds.items() if any((SAMPLE, new) in g for k in kept.values() for g, _ in k[2] if any((INSTRUMENT, k[0]) in z for z, _ in own))), "bytes")
