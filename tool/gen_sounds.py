#!/usr/bin/env python3
"""Synthesises the game's sound effects into assets/sounds/*.wav.

Pure standard library so it runs anywhere:  python3 tool/gen_sounds.py

Engine loops are an exact whole number of firing cycles long so they loop
without a click; the game changes their playback speed to follow RPM
(the loops are recorded at 1500 rpm of a 4-cylinder = 50 firings/s).
"""

import math
import os
import random
import struct
import wave

RATE = 44100
OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "sounds")


def write(name, samples, peak=0.85):
    m = max(1e-9, max(abs(s) for s in samples))
    k = peak / m
    path = os.path.join(OUT, name)
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(
            b"".join(struct.pack("<h", int(max(-1, min(1, s * k)) * 32767)) for s in samples)
        )
    print(f"{name}: {len(samples) / RATE:.2f}s")


def lowpass(x, cutoff, passes=1):
    a = 1 - math.exp(-2 * math.pi * cutoff / RATE)
    for _ in range(passes):
        y, out = x[-1] if x else 0.0, []
        # Two sweeps so a looped buffer starts from its own settled state.
        for _ in range(2):
            out = []
            for s in x:
                y += a * (s - y)
                out.append(y)
        x = out
    return x


def highpass(x, cutoff):
    lp = lowpass(x, cutoff)
    return [s - l for s, l in zip(x, lp)]


def engine(load, seed):
    """One second (50 firings) of a 4-cylinder petrol engine at 1500 rpm."""
    rnd = random.Random(seed)
    period = RATE // 50  # 882 samples, exact
    cycles = 50
    n = period * cycles
    x = [0.0] * n
    # Each cylinder has its own slight character, repeating every 4 firings.
    cyl = [(0.85 + 0.3 * rnd.random(), 0.9 + 0.2 * rnd.random()) for _ in range(4)]
    for c in range(cycles):
        amp, tone = cyl[c % 4]
        amp *= 0.92 + 0.16 * rnd.random()
        start = c * period
        for i in range(period):
            t = i / RATE
            # Combustion pulse: a damped low resonance plus a noisy crack.
            env = math.exp(-t * (55 if load else 80))
            body = math.sin(2 * math.pi * 95 * tone * t) * env
            crack = (rnd.random() * 2 - 1) * math.exp(-t * 260) * (0.55 if load else 0.25)
            x[start + i] += amp * (body + crack)
    # Crankshaft rumble (half order) and firing fundamental.
    for i in range(n):
        t = i / RATE
        x[i] += 0.35 * math.sin(2 * math.pi * 25 * t) + 0.25 * math.sin(2 * math.pi * 50 * t + 0.6)
        if load:
            x[i] += 0.12 * math.sin(2 * math.pi * 150 * t + 1.1)
    # Exhaust/intake hiss on load.
    if load:
        hiss = highpass([rnd.random() * 2 - 1 for _ in range(n)], 900)
        hiss = lowpass(hiss, 3200)
        x = [a + 0.08 * b for a, b in zip(x, hiss)]
    x = lowpass(x, 1400 if load else 700, passes=2)
    # Soft saturation for some grit.
    return [math.tanh(1.6 * s) for s in x]


def horn_tone(freqs, seconds, drive, attack, release, loop=False, buzz=0.0, seed=1):
    """Electric diaphragm horn: square-ish tones through a resonant body."""
    rnd = random.Random(seed)
    n = int(RATE * seconds)
    x = []
    for i in range(n):
        t = i / RATE
        s = 0.0
        for f in freqs:
            ph = (t * f) % 1.0
            # Asymmetric pulse like a vibrating diaphragm.
            s += (1.0 if ph < 0.42 else -0.72) + 0.25 * math.sin(2 * math.pi * f * 3 * t)
        s += buzz * (rnd.random() * 2 - 1)
        x.append(s)
    x = lowpass(x, 2000, passes=2)
    x = highpass(x, 180)
    x = [math.tanh(drive * s) for s in x]
    if not loop:
        for i in range(n):
            t = i / RATE
            a = min(1.0, t / attack) * min(1.0, (seconds - t) / release)
            x[i] *= max(0.0, a)
    return x


def main():
    os.makedirs(OUT, exist_ok=True)
    write("engine_idle.wav", engine(load=False, seed=3), peak=0.8)
    write("engine_load.wav", engine(load=True, seed=7), peak=0.8)
    # Player car: classic Indian twin-tone electric horn. 0.5 s = 50 periods
    # of the 100 Hz beat between 400 and 500 Hz, so it loops cleanly.
    write("horn_car.wav", horn_tone([400, 500], 0.5, 1.8, 0, 0, loop=True), peak=0.9)
    # Traffic: a scooter's thin "peep" and a truck's deep "paa-om".
    write("horn_scooter.wav", horn_tone([560], 0.32, 2.4, 0.01, 0.06, buzz=0.15, seed=4))
    write("horn_truck.wav", horn_tone([233, 294, 349], 0.7, 1.4, 0.03, 0.15, seed=5))


if __name__ == "__main__":
    main()
