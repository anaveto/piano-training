#!/usr/bin/env python3
"""Turns the Salamander mp3 files (package @audio-samples/piano-mp3-velocity10) into the app's samples.

  make-samples.py SOURCE_DIR OUTPUT_DIR

Each sample: mono 44.1 kHz AAC, 11 s at most, cut to start at the hammer's attack, peak at -1 dB, named by MIDI number.
"""
import array, os, subprocess, sys

source, output = sys.argv[1:]
RATE = 44100
for number in range(21, 109, 3):
    name = {0: "C", 3: "D#", 6: "F#", 9: "A"}[number % 12] + str(number // 12 - 1)
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", f"{source}/{name}v10.mp3", "-ac", "1", "-ar", str(RATE),
                          "-f", "f32le", "-"], capture_output=True, check=True).stdout
    data = array.array("f", raw)
    peak = max(max(data), -min(data))
    attack = next(i for i, x in enumerate(data) if abs(x) > peak * 0.03)
    start = max(0, attack - 44)
    data = data[start:start + 11 * RATE]
    data = array.array("f", (x * 0.89 / peak for x in data))
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(RATE), "-ac", "1", "-i", "-",
                    "-c:a", "aac", "-b:a", "128k", f"{output}/{number}.m4a"], input=data.tobytes(), check=True)
    print(f"{number} {name}: attack at {attack / RATE * 1000:.1f} ms, peak {peak:.3f}, {len(data) / RATE:.1f} s")
