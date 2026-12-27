#!/usr/bin/env python3 -I
"""Cuts Tick.wav, Tock.wav and Between.wav for the metronome out of a recording of a mechanical metronome.

  make-ticks.py RECORDING OUT_DIR      (needs ffmpeg)

RECORDING: https://commons.wikimedia.org/wiki/File:Sound_Classic_Metronome_96.ogg (Olga Ernst, CC BY-SA 4.0).
Each file begins 1 ms before the beat is struck. Tick and Tock last 0.2 s and have the same loudness. Between, for the ticks between two beats, is the
same strike as that of a much smaller clock: twice as fast, so an octave higher, without the wood below 3 kHz, and over after 0.04 s.
"""
import array, math, subprocess, sys, wave
RATE = 44100

def read(*filters):
    return array.array('f', subprocess.run(['ffmpeg', '-v', 'error', '-i', sys.argv[1], '-ac', '1', *filters, '-ar', str(RATE), '-f', 'f32le', '-'], capture_output=True, check=True).stdout)

sound = read()
small = read('-af', f'asetrate={2 * RATE},aresample={RATE},highpass=f=3000,highpass=f=3000')
peak = max(map(abs, sound))
beats, at = [], 0
while at < len(sound):
    if abs(sound[at]) > 0.1 * peak:
        beats.append(at)
        at += RATE // 3
    at += 1
gaps = [b - a for a, b in zip(beats, beats[1:])]
print(f'{len(beats)} beats, every {sum(gaps) / len(gaps) / RATE:.3f} s; even {sum(gaps[::2]) / len(gaps[::2]) / RATE:.3f}, odd {sum(gaps[1::2]) / len(gaps[1::2]) / RATE:.3f}')
for name, start, sound, length in (('Tick', beats[8], sound, RATE // 5), ('Tock', beats[9], sound, RATE // 5), ('Between', beats[8] // 2, small, RATE // 25)):
    part = sound[start - RATE // 1000:start - RATE // 1000 + length]
    fade = length // 10
    # The rattling after the strike goes.
    if sound is small:
        for i in range(RATE // 250, length): part[i] *= math.exp((RATE // 250 - i) / (0.006 * RATE))
    for i in range(fade): part[-1 - i] *= i / fade
    level = 0.9 / max(map(abs, part))
    with wave.open(f'{sys.argv[2]}/{name}.wav', 'wb') as out:
        out.setnchannels(1); out.setsampwidth(2); out.setframerate(RATE)
        out.writeframes(array.array('h', (round(x * level * 32767) for x in part)).tobytes())
    loud = [math.sqrt(sum((x * level) ** 2 for x in part[i:i + 441]) / 441) for i in range(0, len(part) - 441, 441)]
    print(name, f'at {start / RATE:.3f} s; loudness by 10 ms:', ' '.join(f'{20 * math.log10(max(v, 1e-6)):.0f}' for v in loud))
