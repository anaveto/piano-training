#!/usr/bin/env python3 -I
"""Makes Voice.sf2, the singer of a song, from three long tones of one real singer.

  make-voice.py VOCALSET_FOLDER OUT.sf2      (needs numpy, soundfile and pyworld)

VOCALSET_FOLDER holds the file f5_long_straight_o.wav of VocalSet (https://zenodo.org/records/1442513, CC BY 4.0). WORLD takes the tones C4, C5 and F5
apart into pitch and vowel; so a note every three half steps, from A2 to E♭6, has the vowel of the tones next to it and not that of a tape at another
speed. Each note begins as it was sung and goes on in a loop of 1.09 s with six turns of a vibrato of 30 cents.
"""
import glob, math, struct, sys
import numpy as np, pyworld, soundfile

FRAME = 5.0  # ms
SUNG = [60, 72, 77]
ONSET, LOOP, FADE = int(350 / FRAME), int(1090 / FRAME), 40
VIBRATO, TURNS = 30, 6

folder, out = sys.argv[1:3]
sound, rate = soundfile.read(glob.glob(f"{folder}/*f5_long_straight_o.wav")[0])
sound = (sound if sound.ndim == 1 else sound.mean(1)).astype(float)
pitch, times = pyworld.harvest(sound, rate, f0_floor=100, f0_ceil=1100, frame_period=FRAME)
pitch = pyworld.stonemask(sound, pitch, times, rate)
vowel, breath = pyworld.cheaptrick(sound, pitch, times, rate), pyworld.d4c(sound, pitch, times, rate)
keys = np.where(pitch > 0, 69 + 12 * np.log2(np.maximum(pitch, 1) / 440), np.nan)

def held(key):
    """The longest stretch on this key: its first frame and how many."""
    best, begin = (0, 0), None
    for i, on in enumerate([*(np.abs(keys - key) < 1.3), False]):
        if on and begin is None: begin = i
        if not on and begin is not None: best, begin = max(best, (i - begin, begin)), None
    return best[1], best[0]

def frames(key):
    """The onset as sung, then three times a stretch of the steady middle whose end goes over into its beginning."""
    begin, count = held(key)
    middle = max(ONSET, min(int(0.35 * count), count - LOOP - 60)); length = min(LOOP, count - middle - FADE - 10)
    def cycle(rows):
        own, over = rows[middle:middle + length].copy(), np.linspace(0, 1, FADE)[:, None]
        own[length - FADE:] = (1 - over) * own[length - FADE:] + over * rows[middle - FADE:middle]
        at = np.linspace(0, length, LOOP, endpoint=False); low = at.astype(int)
        return own[low] + (own[(low + 1) % length] - own[low]) * (at - low)[:, None]
    def whole(rows):
        steady, over = cycle(rows), np.linspace(0, 1, ONSET)[:, None] ** 2
        return np.vstack([rows[:ONSET] * (1 - over) + over * steady[np.arange(-ONSET, 0) % LOOP], steady, steady, steady])
    part = slice(begin, begin + count)
    return whole(np.log(vowel[part] + 1e-16)), whole(breath[part])

def loudness(wave):
    at = np.fft.rfftfreq(len(wave), 1 / rate); high = (at / 1500) ** 2 / (1 + (at / 1500) ** 2)
    weight = (at / 100) ** 2 / (1 + (at / 100) ** 2) * (1 + 0.585 * high)
    return np.sqrt(np.mean(np.fft.irfft(np.fft.rfft(wave) * weight, len(wave)) ** 2) + 1e-20)

def note(key, sources):
    low = max([k for k in SUNG if k <= key], default=SUNG[0]); high = min([k for k in SUNG if k >= key], default=SUNG[-1])
    part = 0 if low == high else (key - low) / (high - low)
    spectrum = np.exp((1 - part) * sources[low][0] + part * sources[high][0])
    noise = np.clip((1 - part) * sources[low][1] + part * sources[high][1], 0, 1)
    count, seconds = len(spectrum), LOOP * FRAME / 1000
    # Whole waves in a loop.
    tone = round(440 * 2 ** ((key - 69) / 12) * seconds) / seconds
    grows = np.clip((np.arange(count) - 30) / 60, 0, 1)
    line = tone * 2 ** (VIBRATO * grows * np.sin(2 * np.pi * TURNS * (np.arange(count) - ONSET) / LOOP) / 1200)
    line[ONSET:] *= tone / line[ONSET:ONSET + LOOP].mean()
    wave = pyworld.synthesize(line.astype(float), np.ascontiguousarray(spectrum), np.ascontiguousarray(noise), rate, FRAME)
    turn = round(seconds * rate); begin = round(ONSET * FRAME / 1000 * rate) + turn; end = begin + turn
    # The last 30 ms of the loop go over into what stands before its beginning.
    fade = int(0.03 * rate); over = np.linspace(0, 1, fade)
    wave[end - fade:end] = wave[end - fade:end] * (1 - over) + wave[begin - fade:begin] * over
    wave = wave[:end + 8]; wave[end:] = wave[begin:begin + 8]
    level = np.sqrt(np.convolve(wave * wave, np.ones(220) / 220, "same"))
    cut = max(0, int(np.argmax(level > 0.06 * np.median(level[begin:end]))) - 100)
    wave = wave[cut:]; wave[:100] *= np.linspace(0, 1, 100)
    return wave / loudness(wave[begin - cut:end - cut]), begin - cut, end - cut, 69 + 12 * math.log2(tone / 440)

def chunk(name, data): return name + struct.pack("<I", len(data)) + data + b"\0" * (len(data) % 2)
def text(name): return name.encode()[:19].ljust(20, b"\0")
def even(name): return name.encode() + b"\0" * (2 - len(name.encode()) % 2)
def seconds(value): return max(-12000, round(1200 * math.log2(value)))

def write(path, name, rights, zones, attack=0.002, release=0.18):
    """A sound font of one instrument. `zones`: lowest and highest key, wave, loop, and the key that the wave sounds."""
    samples, heads, values, bags, count = bytearray(), b"", b"", b"", 0
    peak = max(np.abs(zone[2]).max() for zone in zones)
    for index, (low, high, wave, begin, end, key) in enumerate(zones):
        start, root = len(samples) // 2, round(key)
        samples += np.round(wave / peak * 32767 * 0.89).astype("<i2").tobytes() + b"\0" * 92
        heads += text(f"{name[:12]} {root}") + struct.pack("<IIIIIBbHH", start, start + len(wave), start + begin, start + end, rate, root, round((root - key) * 100), 0, 1)
        own = struct.pack("<HBB", 43, low, high) + struct.pack("<Hh", 34, seconds(attack)) + struct.pack("<Hh", 38, seconds(release)) + struct.pack("<HHHH", 54, 1, 53, index)
        bags += struct.pack("<HH", count, 0); count += len(own) // 4; values += own
    none = bytes(10)
    parts = [(b"phdr", text(name) + bytes(18) + text("EOP") + struct.pack("<HHHIII", 0, 0, 1, 0, 0, 0)), (b"pbag", struct.pack("<HHHH", 0, 0, 1, 0)), (b"pmod", none),
             (b"pgen", struct.pack("<HHHH", 41, 0, 0, 0)), (b"inst", text(name) + struct.pack("<H", 0) + text("EOI") + struct.pack("<H", len(zones))),
             (b"ibag", bags + struct.pack("<HH", count, 0)), (b"imod", none), (b"igen", values + bytes(4)), (b"shdr", heads + text("EOS") + bytes(26))]
    about = chunk(b"ifil", struct.pack("<HH", 2, 1)) + chunk(b"isng", b"EMU8000\0") + chunk(b"INAM", even(name)) + chunk(b"ICOP", even(rights))
    body = (b"sfbk" + chunk(b"LIST", b"INFO" + about) + chunk(b"LIST", b"sdta" + chunk(b"smpl", bytes(samples))) + chunk(b"LIST", b"pdta" + b"".join(chunk(*part) for part in parts)))
    open(path, "wb").write(chunk(b"RIFF", body))

sources = {key: frames(key) for key in SUNG}
lowest, highest = 45, 87
zones = [(0 if key == lowest else key - 1, 127 if key == highest else key + 1, *note(key, sources)) for key in range(lowest, highest + 1, 3)]
write(out, "Voice", "VocalSet, Wilkins et al. 2018, CC BY 4.0, changed", zones)
print(out, len(zones), "notes")
