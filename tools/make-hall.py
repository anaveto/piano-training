#!/usr/bin/env python3 -I
"""Cuts Applause.m4a, Cough1.m4a and Cough2.m4a for Performing out of three free recordings.

  make-hall.py APPLAUSE MAN WOMAN OUT_DIR      (needs ffmpeg and macOS's afconvert)

APPLAUSE: https://commons.wikimedia.org/wiki/File:Sound_Effects_-_Applause_after_a_concert.ogg (Amada44, CC0).
MAN: https://commons.wikimedia.org/wiki/File:Man_coughing.ogg (stilgar, public domain).
WOMAN: https://commons.wikimedia.org/wiki/File:Woman_coughing_three_times.wav (Ashe Kirk, CC0).
"""
import array, math, os, subprocess, sys, tempfile, wave
RATE = 44100
applause, man, woman, folder = sys.argv[1:]

def read(file, start, length):
    return array.array('f', subprocess.run(['ffmpeg', '-v', 'error', '-ss', str(start), '-t', str(length), '-i', file, '-ac', '1', '-ar', str(RATE), '-f', 'f32le', '-'], capture_output=True, check=True).stdout)

for name, file, start, length, begin, end in (('Applause', applause, 1, 12, 0.6, 4), ('Cough1', man, 0.24, 1.1, 0.005, 0.2), ('Cough2', woman, 0.08, 1.2, 0.005, 0.2)):
    sound = read(file, start, length)
    for i in range(int(begin * RATE)): sound[i] *= i / (begin * RATE)
    for i in range(int(end * RATE)): sound[-1 - i] *= i / (end * RATE)
    level = 0.9 / max(map(abs, sound))
    with tempfile.TemporaryDirectory() as work:
        with wave.open(f'{work}/a.wav', 'wb') as out:
            out.setnchannels(1); out.setsampwidth(2); out.setframerate(RATE)
            out.writeframes(array.array('h', (round(x * level * 32767) for x in sound)).tobytes())
        subprocess.run(['afconvert', '-f', 'm4af', '-d', 'aac', '-b', '64000', f'{work}/a.wav', f'{folder}/{name}.m4a'], check=True)
    loud = [math.sqrt(sum((x * level) ** 2 for x in sound[i:i + RATE // 10]) / (RATE // 10)) for i in range(0, len(sound) - RATE // 10, RATE // 10)]
    print(name, f'{len(sound) / RATE:.2f} s, {os.path.getsize(f"{folder}/{name}.m4a")} bytes; loudness by 0.1 s in dB:', ' '.join(f'{20 * math.log10(max(v, 1e-6)):.0f}' for v in loud[:40]))
