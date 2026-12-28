#!/usr/bin/env python3 -I
"""Makes Drums.sf2, the drums under a style, out of sines and noise alone: no recording of anyone is in it.

  make-drums.py OUT.sf2      (needs numpy)

One sound per key, as General MIDI numbers them. Each sound plays to its end, whenever the key is let go.
"""
import struct, sys
import numpy as np

RATE = 44100
random = np.random.default_rng(39)

def times(seconds): return np.arange(int(seconds * RATE)) / RATE
def falls(t, by): return np.exp(-t / by)
def band(wave, low, high):
    """What lies between two pitches (Hz), with soft edges."""
    at = np.fft.rfftfreq(len(wave), 1 / RATE)
    return np.fft.irfft(np.fft.rfft(wave) / (1 + (low / np.maximum(at, 1)) ** 6) / (1 + (at / high) ** 6), len(wave))
def hiss(t, low, high):
    wave = band(random.standard_normal(len(t)), low, high)
    return wave / np.sqrt(np.mean(wave ** 2))
def slide(t, high, low, by):
    """A tone that falls from one pitch to another."""
    return np.sin(2 * np.pi * np.cumsum(low + (high - low) * falls(t, by)) / RATE)
def metal(t, low, high):
    """Many tones that fit to no key, as a cymbal has them."""
    tones = random.uniform(low, high, 40)
    return sum(np.sin(2 * np.pi * tone * t + turn) for tone, turn in zip(tones, random.uniform(0, 7, 40))) / np.sqrt(20)

def kick():
    t = times(0.4); return slide(t, 150, 52, 0.022) * falls(t, 0.09) + 0.12 * hiss(t, 1500, 5000) * falls(t, 0.004)
def side():
    t = times(0.12); return (np.sin(2 * np.pi * 1750 * t) + 0.6 * np.sin(2 * np.pi * 820 * t)) * falls(t, 0.012) + 0.25 * hiss(t, 2000, 8000) * falls(t, 0.006)
def snare():
    t = times(0.35); return 0.55 * slide(t, 260, 185, 0.02) * falls(t, 0.05) + 0.33 * hiss(t, 1200, 9000) * falls(t, 0.065)
def hat(by, length):
    t = times(length); return (0.30 * hiss(t, 7000, 15000) + 0.22 * metal(t, 5500, 11500)) * falls(t, by)
def tom():
    t = times(0.45); return slide(t, 165, 118, 0.03) * falls(t, 0.11) + 0.08 * hiss(t, 800, 3000) * falls(t, 0.008)
def ride():
    t = times(1.3); return 0.16 * metal(t, 3200, 9500) * (0.45 * falls(t, 0.04) + 0.55 * falls(t, 0.38)) + 0.20 * np.sin(2 * np.pi * 3130 * t) * falls(t, 0.03)
def clave():
    t = times(0.15); return np.sin(2 * np.pi * 2480 * t) * falls(t, 0.022)

SOUNDS = [(36, "Kick", kick(), 1.0), (37, "Side stick", side(), 0.55), (38, "Snare", snare(), 0.75), (42, "Closed hat", hat(0.022, 0.12), 0.4),
          (44, "Pedal hat", hat(0.012, 0.08), 0.35), (45, "Low tom", tom(), 0.8), (51, "Ride", ride(), 0.45), (75, "Claves", clave(), 0.5)]

def chunk(name, data): return name + struct.pack("<I", len(data)) + data + b"\0" * (len(data) % 2)
def text(name): return name.encode()[:19].ljust(20, b"\0")
def even(name): return name.encode() + b"\0" * (2 - len(name.encode()) % 2)

def write(path, name, rights):
    samples, heads, values, bags, count = bytearray(), b"", b"", b"", 0
    for index, (key, called, wave, peak) in enumerate(SOUNDS):
        start = len(samples) // 2
        wave = wave / np.abs(wave).max() * peak; wave[-400:] *= np.linspace(1, 0, 400); wave[:20] *= np.linspace(0, 1, 20)
        samples += np.round(wave * 32767 * 0.89).astype("<i2").tobytes() + b"\0" * 92
        heads += text(called) + struct.pack("<IIIIIBbHH", start, start + len(wave), start, start + len(wave), RATE, key, 0, 0, 1)
        # Which key; no other pitch by key; the volume falls in 100 s and, let go, too: each sound ends by itself.
        own = (struct.pack("<HBB", 43, key, key) + struct.pack("<Hh", 36, 7973) + struct.pack("<Hh", 38, 7973) + struct.pack("<HH", 54, 0)
               + struct.pack("<Hh", 56, 0) + struct.pack("<HH", 58, key) + struct.pack("<HH", 53, index))
        bags += struct.pack("<HH", count, 0); count += len(own) // 4; values += own
    none = bytes(10)
    parts = [(b"phdr", text(name) + bytes(18) + text("EOP") + struct.pack("<HHHIII", 0, 0, 1, 0, 0, 0)), (b"pbag", struct.pack("<HHHH", 0, 0, 1, 0)), (b"pmod", none),
             (b"pgen", struct.pack("<HHHH", 41, 0, 0, 0)), (b"inst", text(name) + struct.pack("<H", 0) + text("EOI") + struct.pack("<H", len(SOUNDS))),
             (b"ibag", bags + struct.pack("<HH", count, 0)), (b"imod", none), (b"igen", values + bytes(4)), (b"shdr", heads + text("EOS") + bytes(26))]
    about = chunk(b"ifil", struct.pack("<HH", 2, 1)) + chunk(b"isng", b"EMU8000\0") + chunk(b"INAM", even(name)) + chunk(b"ICOP", even(rights))
    body = (b"sfbk" + chunk(b"LIST", b"INFO" + about) + chunk(b"LIST", b"sdta" + chunk(b"smpl", bytes(samples))) + chunk(b"LIST", b"pdta" + b"".join(chunk(*part) for part in parts)))
    open(path, "wb").write(chunk(b"RIFF", body))

write(sys.argv[1], "Drums", "Made by tools/make-drums.py, no recordings")
print(sys.argv[1], len(SOUNDS), "sounds")
