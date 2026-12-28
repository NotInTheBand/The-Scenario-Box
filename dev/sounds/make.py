#!/usr/bin/env python3
"""Makes the sounds with which the editor's ready-made ones are tried (dev/sounds/made), out of nothing but numbers: no recording, so nobody
else has a say in them. The same script gives the same sounds, apart from what the encoder does. They are for tests only and don't go to players.

    python3 dev/sounds/make.py dev/sounds/made        needs numpy, and ffmpeg with libvorbis

Rain, wind, water, fire, birds and crickets begin anew without a seam, because their noise is made of waves that fit into them a whole number of times.
"""
import pathlib
import subprocess
import sys

import numpy as np

RATE = 32000


def noise(seconds, shape, rng):
    """Noise that repeats without a seam. `shape` gives the strength for each frequency."""
    count = int(seconds * RATE)
    hz = np.fft.rfftfreq(count, 1 / RATE)
    waves = shape(np.maximum(hz, 1.0)) * np.exp(2j * np.pi * rng.random(hz.size))
    waves[0] = 0
    made = np.fft.irfft(waves, count)
    return made / np.std(made)


def band(low, high, steep=2.0):
    return lambda hz: 1 / (1 + (low / hz) ** (2 * steep)) / (1 + (hz / high) ** (2 * steep))


def times(seconds):
    return np.arange(int(seconds * RATE)) / RATE


def at_ease(sound, loud=0.7):
    """No click at either end, and never too loud."""
    edge = int(0.01 * RATE)
    sound = sound.copy()
    sound[:edge] *= np.linspace(0, 1, edge)
    sound[-edge:] *= np.linspace(1, 0, edge)
    return sound / np.max(np.abs(sound)) * loud


def rain(rng):
    long = 12.0
    hiss = noise(long, lambda hz: band(500, 7000, 1.0)(hz) / np.sqrt(hz), rng)
    slow = 1 + 0.12 * noise(long, band(0.05, 0.4), rng)
    drops = np.zeros(int(long * RATE))
    for _ in range(900):
        size = int(rng.uniform(0.002, 0.008) * RATE)
        tone = np.sin(2 * np.pi * rng.uniform(1800, 6000) * np.arange(size) / RATE) * np.exp(-np.arange(size) / size * 5)
        places = (rng.integers(drops.size) + np.arange(size)) % drops.size
        drops[places] += tone * rng.uniform(0.2, 1.0) ** 2
    made = hiss * slow + drops * 1.6
    return made / np.max(np.abs(made)) * 0.6


def wind(rng):
    long = 16.0
    low = noise(long, band(80, 350, 1.5), rng)
    high = noise(long, band(400, 900, 3), rng)
    gusts = np.clip(1 + 0.45 * noise(long, band(0.06, 0.35), rng), 0.1, None)
    made = low * gusts + 0.35 * high * gusts ** 2
    return made / np.max(np.abs(made)) * 0.6


def crickets(rng):
    long = 8.0
    t = times(long)
    made = np.zeros(t.size)
    for _ in range(5):
        hz = round(rng.uniform(3900, 4700) * long) / long
        chirps = rng.integers(14, 22) / long                       # whole numbers, so that the end fits the beginning
        phase = (t * chirps + rng.random()) % 1
        pulse = np.where(phase < 0.35, np.sin(np.pi * phase / 0.35) * (0.5 + 0.5 * np.sin(2 * np.pi * phase * 10)), 0)
        made += np.sin(2 * np.pi * hz * t) * pulse * rng.uniform(0.3, 1)
    made += 0.02 * noise(long, band(300, 3000), rng)
    return made / np.max(np.abs(made)) * 0.45


def thunder(rng):
    long = rng.uniform(6.0, 8.5)
    t = times(long)
    made = np.zeros(t.size)
    begins = 0.05
    for i in range(rng.integers(6, 10)):
        after = np.maximum(t - begins, 0)
        body = noise(long, band(25, rng.uniform(90, 260) / (1 + 0.25 * i), 1.2), rng)
        made += body * (t > begins) * (1 - np.exp(-after * 30)) * np.exp(-after * rng.uniform(0.8, 2.2)) * rng.uniform(0.4, 1.0) * 0.86 ** i
        begins += rng.uniform(0.15, 0.7)
    crack = noise(long, band(300, 3000, 1.0), rng) * np.exp(-t * 7) * 0.25
    return at_ease((made + crack) * np.minimum(1, (long - t) / 2.0), 0.8)


def guns(rng):
    """A few shots of guns that stand kilometres away: only the deep part arrives, and an echo."""
    long = 5.0
    t = times(long)
    made = np.zeros(t.size)
    begins = 0.05
    for _ in range(rng.integers(2, 5)):
        for wait, loud, high in [(0, 1.0, 120), (rng.uniform(0.35, 0.6), 0.35, 80)]:
            after = np.maximum(t - begins - wait, 0)
            made += noise(long, band(30, high, 1.5), rng) * (after > 0) * (1 - np.exp(-after * 60)) * np.exp(-after * 5) * loud
        begins += rng.uniform(0.4, 1.0)
    return at_ease(made, 0.7)


def siren(_rng):
    """Up and down once, like the sirens in towns that are turned by a motor."""
    long = 8.0
    t = times(long)
    hz = 200 + 260 * np.where(t < 4, 1 - np.exp(-t / 1.1), (1 - np.exp(-4 / 1.1)) * np.exp(-np.maximum(t - 4, 0) / 1.7))
    phase = 2 * np.pi * np.cumsum(hz) / RATE
    made = sum(np.sin(phase * n) / n ** 1.3 for n in range(1, 9)) + 0.6 * sum(np.sin(phase * 1.2 * n) / n ** 1.3 for n in range(1, 7))
    return at_ease(made * np.minimum(1, t / 0.8) * np.minimum(1, (long - t) / 1.5), 0.5)


def bell(_rng):
    long = 5.0
    t = times(long)
    made = sum(loud * np.sin(2 * np.pi * 220 * of * t) * np.exp(-t * fast) for of, loud, fast in
        [(0.5, 0.5, 0.6), (1.0, 1.0, 0.8), (1.19, 0.6, 1.1), (1.5, 0.4, 1.4), (2.0, 0.7, 1.6), (2.51, 0.3, 2.4), (3.01, 0.25, 3.0), (4.1, 0.15, 5.0)])
    return at_ease(made * np.minimum(1, (long - t) / 1.0), 0.6)


def drop_in(made, sound, at):
    """What doesn't fit at the end goes on at the beginning."""
    made[(at + np.arange(sound.size)) % made.size] += sound


def water(rng):
    long = 10.0
    made = noise(long, lambda hz: band(250, 3000, 1.0)(hz) / np.sqrt(hz), rng) * (1 + 0.15 * noise(long, band(0.2, 1.5), rng))
    for _ in range(260):                                          # bubbles: short tones that rise
        size = int(rng.uniform(0.02, 0.07) * RATE)
        t = np.arange(size) / size
        hz = rng.uniform(350, 1300) * (1 + 0.5 * t)
        drop_in(made, np.sin(2 * np.pi * np.cumsum(hz) / RATE) * np.sin(np.pi * t) ** 2 * rng.uniform(0.2, 1.3), int(rng.integers(made.size)))
    return made / np.max(np.abs(made)) * 0.55


def fire(rng):
    long = 10.0
    made = 0.35 * noise(long, band(40, 260, 1.0), rng) * np.clip(1 + 0.4 * noise(long, band(0.5, 4), rng), 0.1, None)
    made += 0.05 * noise(long, band(900, 6000, 1.0), rng)
    for _ in range(170):                                          # crackling
        size = int(rng.uniform(0.004, 0.03) * RATE)
        crack = rng.normal(size=size) * np.exp(-np.arange(size) / size * 7)
        drop_in(made, crack * rng.uniform(0.2, 1.0) ** 3 * 0.9, int(rng.integers(made.size)))
    return made / np.max(np.abs(made)) * 0.6


def birds(rng):
    long = 14.0
    made = 0.012 * noise(long, band(400, 3000, 1.0), rng)
    for _ in range(4):                                            # four birds, each with a call of its own
        low, wide, notes, loud = rng.uniform(2300, 4200), rng.uniform(300, 1300), rng.integers(2, 6), rng.uniform(0.2, 1.0)
        turns = [rng.uniform(-1, 1) for _ in range(notes)]
        at = rng.uniform(0, 3)
        while at < long - 1.5:
            for k in range(notes):
                size = int(rng.uniform(0.07, 0.13) * RATE)
                t = np.arange(size) / size
                hz = low + wide * (0.5 + 0.5 * turns[k] * np.cos(np.pi * t)) + 60 * np.sin(2 * np.pi * 3 * t)
                drop_in(made, np.sin(2 * np.pi * np.cumsum(hz) / RATE) * np.sin(np.pi * t) ** 1.5 * loud, int((at + k * 0.15) * RATE))
            at += rng.uniform(2.0, 4.5)
    return made / np.max(np.abs(made)) * 0.4


def static(rng):
    """A radio on which nobody speaks: hiss that breaks off, and whistling."""
    long = 5.0
    t = times(long)
    made = noise(long, band(400, 3000, 2.0), rng) * (0.6 + 0.4 * np.sign(noise(long, band(1, 9), rng) + 0.7))
    made += 0.5 * np.sin(2 * np.pi * np.cumsum(1100 + 350 * np.sin(2 * np.pi * 0.7 * t) + 90 * np.sin(2 * np.pi * 5 * t)) / RATE) * (noise(long, band(0.3, 2), rng) > 0.6)
    return at_ease(made, 0.45)


EVEN = -20.0       # LUFS: how loud each of them is, so that 100 % in the editor means the same for all
KNEE, MOST = 0.45, 0.66      # above the one peaks are pressed together, and none gets over the other


def loudness(sound):
    """In LUFS, as ffmpeg measures it."""
    said = subprocess.run(["ffmpeg", "-nostats", "-f", "s16le", "-ar", str(RATE), "-ac", "1", "-i", "-", "-af", "ebur128", "-f", "null", "-"],
        input=(sound * 32767).astype("<i2").tobytes(), capture_output=True, check=True).stderr.decode()
    return float(said.split("Summary:")[1].split("I:")[1].split()[0])


def even(sound):
    """As loud as the others. Every point is changed by itself, so what fits together at its ends still does."""
    strong = MOST / np.max(np.abs(sound))
    made = sound * strong
    for _ in range(6):
        strong *= 10 ** ((EVEN - loudness(made)) / 20)
        size = np.abs(sound * strong)
        size = np.where(size > KNEE, KNEE + (MOST - KNEE) * np.tanh((size - KNEE) / (MOST - KNEE)), size)
        made = np.sign(sound) * size
    return made


ALL = {"rain": (rain, 1), "wind": (wind, 1), "crickets": (crickets, 1), "thunder": (thunder, 3), "guns": (guns, 3), "siren": (siren, 1), "bell": (bell, 1),
    "water": (water, 1), "fire": (fire, 1), "birds": (birds, 1), "static": (static, 2)}


def main():
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    folder = pathlib.Path(sys.argv[1])
    folder.mkdir(parents=True, exist_ok=True)
    for number, (name, (make, count)) in enumerate(ALL.items()):
        for i in range(count):
            made = even(make(np.random.default_rng([number, i])))
            path = folder / (name + ("_%d" % (i + 1) if count > 1 else "") + ".ogg")
            subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-f", "s16le", "-ar", str(RATE), "-ac", "1", "-i", "-", "-map_metadata", "-1", "-fflags", "+bitexact",
                "-flags:a", "+bitexact", "-c:a", "libvorbis", "-q:a", "1", str(path)], input=(made * 32767).astype("<i2").tobytes(), check=True)
            print("%-14s %5.1f s %6.1f KB" % (path.name, made.size / RATE, path.stat().st_size / 1024))


if __name__ == "__main__":
    main()
