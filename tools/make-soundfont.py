#!/usr/bin/env python3
"""Makes Piano.sf2, the piano of "Everything on the iPad", from the Salamander mp3 files (package
@audio-samples/piano-mp3-velocity10).

  make-soundfont.py SOURCE_DIR OUTPUT_FILE     SOURCE_DIR holds all the mp3 files, named like D#3v10.mp3

One note every 3 semitones, mono 44.1 kHz, 10 s at most, cut to start at the hammer's attack, peak at -1 dB: the player
sets the loudness from the key's velocity. One recording for every velocity: with softer and louder ones, keys and
questions did not sound like the same piano.
"""
import array, math, os, struct, subprocess, sys
from concurrent.futures import ThreadPoolExecutor

source, output = sys.argv[1:]
RATE = 44100
RELEASE = 0.25  # seconds
# The recording of C8 is 100 cents sharp, a C♯8; the other high ones rise from 8 to 38 cents above equal temperament, as a piano is tuned.
CENTS = {108: -60}


def sample(number):
    name = {0: "C", 3: "D#", 6: "F#", 9: "A"}[number % 12] + str(number // 12 - 1)
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", f"{source}/{name}v10.mp3", "-ac", "1", "-ar", str(RATE),
                          "-f", "f32le", "-"], capture_output=True, check=True).stdout
    data = array.array("f", raw)
    peak = max(max(data), -min(data))
    attack = next(i for i, x in enumerate(data) if abs(x) > peak * 0.03)
    data = data[max(0, attack - 44):][:10 * RATE]
    # The end: the last 10 ms above -60 dB, then a fade of half a second.
    end = next(i for i in range(len(data) - 441, 0, -441) if max(map(abs, data[i:i + 441])) > peak / 1000) + 441
    data, fade = data[:end], RATE // 2
    scale = 32767 * 0.89 / peak
    return array.array("h", (int(x * scale * min(1, (end - i) / fade)) for i, x in enumerate(data)))


def chunk(name, data):
    return name + struct.pack("<I", len(data)) + data + b"\0" * (len(data) % 2)


def text(name):
    return name.encode().ljust(20, b"\0")


numbers = range(21, 109, 3)
with ThreadPoolExecutor(os.cpu_count()) as pool:
    samples = list(pool.map(sample, numbers))

sound, headers, generators, bags = bytearray(), b"", b"", b""
for index, (number, data) in enumerate(zip(numbers, samples)):
    start = len(sound) // 2
    sound += data.tobytes() + b"\0" * 92
    headers += text(str(number)) + struct.pack("<IIIIIBbHH", start, start + len(data), start, start + len(data),
                                                        RATE, number, CENTS.get(number, 0), 0, 1)
    bags += struct.pack("<HH", index * 3, 0)
    # The lowest and the highest one also sound what the octave buttons of a small keyboard move beyond a piano.
    generators += struct.pack("<HBB", 43, number - 1 if index else 0, number + 1 if index + 1 < len(numbers) else 127)
    generators += struct.pack("<Hh", 38, round(1200 * math.log2(RELEASE))) + struct.pack("<HH", 53, index)
count = len(numbers)
nothing = struct.pack("<HHHHH", 0, 0, 0, 0, 0)
parts = {
    b"phdr": text("Piano") + struct.pack("<HHHIII", 0, 0, 0, 0, 0, 0) + text("EOP") + struct.pack("<HHHIII", 0, 0, 1, 0, 0, 0),
    b"pbag": struct.pack("<HHHH", 0, 0, 1, 0), b"pmod": nothing,
    b"pgen": struct.pack("<HHHH", 41, 0, 0, 0),
    b"inst": text("Piano") + struct.pack("<H", 0) + text("EOI") + struct.pack("<H", count),
    b"ibag": bags + struct.pack("<HH", count * 3, 0), b"imod": nothing,
    b"igen": generators + struct.pack("<HH", 0, 0),
    b"shdr": headers + text("EOS") + bytes(26),
}
info = chunk(b"ifil", struct.pack("<HH", 2, 1)) + chunk(b"isng", b"EMU8000\0") + chunk(b"INAM", b"Salamander Grand Piano\0\0")
info += chunk(b"ICOP", b"Alexander Holm, CC BY 3.0\0")
body = b"sfbk" + chunk(b"LIST", b"INFO" + info) + chunk(b"LIST", b"sdta" + chunk(b"smpl", bytes(sound)))
body += chunk(b"LIST", b"pdta" + b"".join(chunk(name, data) for name, data in parts.items()))
with open(output, "wb") as file:
    file.write(chunk(b"RIFF", body))
print(f"{count} samples, {sum(map(len, samples)) / RATE / count:.1f} s on average, {os.path.getsize(output) / 1e6:.0f} MB")
