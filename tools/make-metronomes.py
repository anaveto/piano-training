#!/usr/bin/env python3 -I
"""Synthesises the selectable metronome clicks for the iPad, in public domain, from scratch.

  make-metronomes.py OUT_DIR

Writes, for every sound, a beat click and a subdivision click of the same voice, slightly higher and shorter:
KDM3 (modelled on the Korg KDM-3 of metronomes.wav), Marvel (modelled on the Piano Marvel click of the same
recording), Wood and Beep. The current mechanical clicks (Tick.wav and Between.wav) are cut by make-ticks.py and
stay where they are. Each file is 44.1 kHz mono 16-bit, begins 1 ms before the strike, peaks at 0.9 and ends in a
short fade, like Tick.wav and Between.wav.
"""
import math, random, struct, sys, wave

RATE = 44100
PEAK = 0.9


def lowpass(x, fc):
    a = 1 - math.exp(-2 * math.pi * fc / RATE)
    y = 0.0
    out = []
    for v in x:
        y += a * (v - y)
        out.append(y)
    return out


def highpass(x, fc):
    low = lowpass(x, fc)
    return [a - b for a, b in zip(x, low)]


def normalize_peak(x, peak=1.0):
    p = max(abs(v) for v in x) or 1.0
    return [v * peak / p for v in x]


def modal_part(n, modes, pitch=1.0, decay=1.0):
    out = []
    for i in range(n):
        t = i / RATE
        v = 0.0
        for f, amp, tau in modes:
            v += amp * math.exp(-t / (tau * decay)) * math.sin(2 * math.pi * f * pitch * t)
        out.append(v)
    return normalize_peak(out)


def noise_part(n, band, tau, seed, slope=1):
    rnd = random.Random(seed)
    x = [rnd.uniform(-1, 1) for _ in range(n)]
    for _ in range(slope):
        x = highpass(x, band[0])
        x = lowpass(x, band[1])
    return normalize_peak([v * math.exp(-i / (tau * RATE)) for i, v in enumerate(x)])


def mix_click(duration, modes, body, tail, burst, tail_band, tail_tau, tail_slope, burst_band, burst_tau, burst_slope,
              seed, pitch=1.0, decay=1.0, fade=0.006, attack=0.00012):
    n = int(duration * RATE)
    m = modal_part(n, modes, pitch, decay)
    t = noise_part(n, tail_band, tail_tau, seed, tail_slope) if tail else [0.0] * n
    b = noise_part(n, burst_band, burst_tau, seed + 1, burst_slope) if burst else [0.0] * n
    out = [body * a + tail * c + burst * d for a, c, d in zip(m, t, b)]
    ramp = max(1, int(attack * RATE))
    for i in range(min(n, ramp)):
        out[i] *= i / ramp
    f = min(n, int(fade * RATE))
    for j in range(f):
        out[n - 1 - j] *= j / f
    return [0.0] * (RATE // 1000) + normalize_peak(out)


def write_wav(path, samples):
    scale = PEAK / (max(abs(v) for v in samples) or 1.0)
    with wave.open(path, 'wb') as out:
        out.setnchannels(1)
        out.setsampwidth(2)
        out.setframerate(RATE)
        out.writeframes(b''.join(struct.pack('<h', max(-32768, min(32767, round(v * scale * 32767)))) for v in samples))


# Resonances measured from the first metronome of metronomes.wav (Korg KDM-3): wood around 1-2.1 kHz, a little upper body.
KDM_MODES = [
    (350, 0.50, 0.020), (1001, 0.62, 0.040), (1174, 0.72, 0.046), (1206, 0.66, 0.038),
    (1292, 0.60, 0.040), (1400, 0.50, 0.032), (2035, 0.72, 0.036), (2078, 0.64, 0.032),
    (2336, 0.42, 0.026), (2681, 0.30, 0.020), (3400, 0.55, 0.022), (3800, 0.55, 0.020),
    (4300, 0.65, 0.018), (4900, 0.45, 0.014), (5700, 0.35, 0.010),
]
# Resonances measured from the second metronome of metronomes.wav (Piano Marvel): bright, 4-12 kHz.
MARVEL_MODES = [
    (1800, 0.30, 0.020), (2400, 0.40, 0.019), (3000, 0.55, 0.018), (3400, 0.55, 0.020),
    (3920, 0.50, 0.022), (3962, 0.60, 0.022), (4307, 0.70, 0.020), (4350, 0.75, 0.019),
    (4436, 0.65, 0.018), (4910, 0.65, 0.017), (5771, 0.70, 0.016), (6780, 0.60, 0.014),
    (7200, 0.50, 0.013), (7900, 0.70, 0.012), (8355, 0.65, 0.011), (9200, 0.45, 0.010),
    (9800, 0.40, 0.009), (10500, 0.30, 0.008), (11500, 0.22, 0.007),
]
WOOD_MODES = [(720, 0.60, 0.030), (1080, 1.00, 0.024), (1560, 0.55, 0.016), (2380, 0.42, 0.012), (3350, 0.25, 0.008)]
BEEP_MODES = [(880, 1.0, 0.045), (1760, 0.25, 0.035), (2640, 0.08, 0.020)]


def build(outdir):
    p2 = 2 ** (2 / 12)  # two semitones up for the subdivision of the same voice
    # Korg KDM-3: woody mid click with a short noisy attack and a ring of about 100 ms.
    kdm = dict(modes=KDM_MODES, body=0.50, tail=0.45, burst=1.20, tail_band=(1500, 5200), tail_tau=0.030,
               tail_slope=10, burst_band=(500, 6000), burst_tau=0.006, burst_slope=3)
    write_wav(f'{outdir}/KDM3Beat.wav', mix_click(0.20, seed=11, **kdm))
    write_wav(f'{outdir}/KDM3Sub.wav', mix_click(0.090, pitch=p2, decay=0.62, seed=12,
              **{**kdm, 'tail_band': (1700, 5800), 'burst_band': (600, 6500), 'burst_tau': 0.0035}))
    # Piano Marvel: bright high click spread up to about 12 kHz.
    marvel = dict(modes=MARVEL_MODES, body=0.85, tail=0.45, burst=0.08, tail_band=(2800, 9500), tail_tau=0.014,
                  tail_slope=8, burst_band=(2800, 9500), burst_tau=0.003, burst_slope=4)
    write_wav(f'{outdir}/MarvelBeat.wav', mix_click(0.15, seed=21, decay=0.8, **marvel))
    write_wav(f'{outdir}/MarvelSub.wav', mix_click(0.085, pitch=p2, decay=0.55, seed=22, **marvel))
    # Woodblock: a dry wooden tok.
    wood = dict(modes=WOOD_MODES, body=0.8, tail=0.0, burst=0.5, tail_band=(800, 5000), tail_tau=0.0025,
                tail_slope=2, burst_band=(800, 5000), burst_tau=0.0025, burst_slope=2)
    write_wav(f'{outdir}/WoodBeat.wav', mix_click(0.11, seed=31, **wood))
    write_wav(f'{outdir}/WoodSub.wav', mix_click(0.070, pitch=p2, decay=0.6, seed=32,
              **{**wood, 'burst_band': (1000, 6000), 'burst_tau': 0.0018}))
    # Beep: a clean tone of an electronic metronome.
    beep = dict(modes=BEEP_MODES, body=1.0, tail=0.0, burst=0.0, tail_band=(400, 6000), tail_tau=0.002,
                tail_slope=1, burst_band=(400, 6000), burst_tau=0.002, burst_slope=1, fade=0.012)
    write_wav(f'{outdir}/BeepBeat.wav', mix_click(0.11, seed=41, **beep))
    write_wav(f'{outdir}/BeepSub.wav', mix_click(0.075, pitch=p2, decay=0.7, seed=42, **{**beep, 'fade': 0.010}))


if __name__ == '__main__':
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    build(sys.argv[1])
