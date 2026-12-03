#!/usr/bin/env python3
"""Synthesize the game's sound effects and music into audio/*.ogg.

Everything is built from scratch here (numpy only; ffmpeg encodes the Ogg Vorbis files), so there
are no third-party recordings to license and any sound can be retuned by changing a number below
and rerunning:

    python pipeline/audio/make_audio.py            # all of them
    python pipeline/audio/make_audio.py rain drip  # just these

Loops (rain, wind, the tank's pump, ...) are made in the frequency domain or placed on a circular
buffer, and the music's reverb is a circular convolution, so every loop joins its own start without
a seam. scripts/audio/soundscape.gd plays the room's sounds and scripts/audio/music.gd the music;
their headers say what each file is for.

Loudness: loops are levelled to LOOP_RMS and one-shots to ONE_SHOT_PEAK, so the volumes in
soundscape.gd are the mix, not a correction for how loud each file came out.
"""
import subprocess
import sys
from pathlib import Path

import numpy as np

SR = 44100
OUT = Path(__file__).resolve().parents[2] / "audio"
LOOP_RMS = 0.10                 # -20 dBFS
ONE_SHOT_PEAK = 0.70            # -3 dBFS
MUSIC_PEAK = 0.80


# ---------------------------------------------------------------- building blocks
def rng(seed):
    return np.random.default_rng(seed)


def t_axis(n):
    return np.arange(n) / SR


def spectrum_noise(n, gain_of_freq, seed, channels=1):
    """noise of length n with |spectrum| = gain_of_freq(f), random phase. Circular: it loops."""
    r = rng(seed)
    f = np.fft.rfftfreq(n, 1.0 / SR)
    g = gain_of_freq(f)
    out = []
    for _ in range(channels):
        ph = r.uniform(0, 2 * np.pi, f.size)
        mag = g * (0.6 + 0.4 * r.rayleigh(1.0, f.size))
        x = np.fft.irfft(mag * np.exp(1j * ph), n)
        out.append(x / (np.std(x) + 1e-12))
    return np.stack(out) if channels > 1 else out[0]


def band(f, lo, hi, order=2):
    """a smooth band-pass gain curve (Butterworth-shaped magnitudes)"""
    f = np.maximum(f, 1e-3)
    g = np.ones_like(f)
    if lo:
        g = g / np.sqrt(1 + (lo / f) ** (2 * order))
    if hi:
        g = g / np.sqrt(1 + (f / hi) ** (2 * order))
    return g


def circ_filter(x, gain_of_freq):
    """filter a signal by multiplying its spectrum (circular, so a loop stays a loop)"""
    n = x.shape[-1]
    f = np.fft.rfftfreq(n, 1.0 / SR)
    return np.fft.irfft(np.fft.rfft(x, axis=-1) * gain_of_freq(f), n, axis=-1)


def lin_filter(x, gain_of_freq, pad=SR // 2):
    """filter without wrapping (one-shots): pad, filter, trim"""
    y = circ_filter(np.concatenate([x, np.zeros(x.shape[:-1] + (pad,))], axis=-1), gain_of_freq)
    return y[..., :x.shape[-1]]


def place(buf, ev, at, gain=1.0, pan=None):
    """add ev into buf at sample `at`, wrapping round the end (loops). pan -1..1 for stereo bufs."""
    n = buf.shape[-1]
    idx = (at + np.arange(ev.size)) % n
    if buf.ndim == 1:
        np.add.at(buf, idx, ev * gain)
    else:
        p = 0.0 if pan is None else pan
        l, r = np.cos((p + 1) * np.pi / 4), np.sin((p + 1) * np.pi / 4)
        np.add.at(buf[0], idx, ev * gain * l * 1.41)
        np.add.at(buf[1], idx, ev * gain * r * 1.41)


def env_ar(n, attack, release_tau):
    """attack seconds of fade-in, then an exponential decay with time constant release_tau"""
    t = t_axis(n)
    a = np.clip(t / max(attack, 1e-4), 0, 1)
    return a * np.exp(-np.maximum(t - attack, 0) / release_tau)


def adsr(n, a, d, s, r):
    t = t_axis(n)
    dur = n / SR
    e = np.where(t < a, t / max(a, 1e-4), s + (1 - s) * np.exp(-(t - a) / max(d, 1e-4)))
    rel_start = max(dur - r, a)
    e = np.where(t > rel_start, e * np.clip(1 - (t - rel_start) / max(r, 1e-4), 0, 1), e)
    return e


def periodic_lfo(n, cycles, phase=0.0):
    """a sine that fits a whole number of times in the loop"""
    return np.sin(2 * np.pi * cycles * np.arange(n) / n + phase)


def bubble(freq, dur, seed=0, rise=1.6, tau=None):
    """a bubble's 'bloop': a sine gliding up as it decays (Minnaert resonance of a shrinking bubble)"""
    n = int(dur * SR)
    t = t_axis(n)
    tau = tau or dur / 4
    f = freq * (1 + (rise - 1) * (1 - np.exp(-t / (dur / 2))))
    ph = 2 * np.pi * np.cumsum(f) / SR
    return np.sin(ph) * env_ar(n, 0.0015, tau)


def burst(dur, lo, hi, tau, seed):
    """a short filtered noise burst"""
    n = int(dur * SR)
    x = rng(seed).standard_normal(n) * env_ar(n, 0.001, tau)
    return lin_filter(x, lambda f: band(f, lo, hi))


def ping(freq, dur, tau, partials=((1, 1.0),)):
    """a struck tone: decaying sine partials (ratio, level)"""
    n = int(dur * SR)
    t = t_axis(n)
    x = np.zeros(n)
    for ratio, lvl in partials:
        x += lvl * np.sin(2 * np.pi * freq * ratio * t) * np.exp(-t / (tau / ratio ** 0.5))
    return x * np.clip(t / 0.001, 0, 1)


def level_loop(x):
    return x * (LOOP_RMS / (np.sqrt(np.mean(x ** 2)) + 1e-12))


def level_peak(x, peak=ONE_SHOT_PEAK):
    return x * (peak / (np.max(np.abs(x)) + 1e-12))


def fade_ends(x, fin=0.003, fout=0.02):
    n = x.shape[-1]
    a, b = int(fin * SR), int(fout * SR)
    e = np.ones(n)
    if a:
        e[:a] = np.linspace(0, 1, a)
    if b:
        e[-b:] *= np.linspace(1, 0, b)
    return x * e


def write(name, x, quality=5):
    OUT.mkdir(parents=True, exist_ok=True)
    x = np.clip(np.atleast_2d(x), -1, 1)
    pcm = (x.T * 32767).astype("<i2").tobytes()
    path = OUT / f"{name}.ogg"
    subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-f", "s16le", "-ar", str(SR), "-ac", str(x.shape[0]),
                    "-i", "-", "-c:a", "libvorbis", "-q:a", str(quality), str(path)], input=pcm, check=True)
    print(f"  {path.name:24s} {x.shape[-1] / SR:6.2f} s  {x.shape[0]} ch")


# ---------------------------------------------------------------- weather
def rain():
    """steady rain on the roof and the window: a hiss bed plus thousands of drops (stereo loop)"""
    n = 12 * SR
    bed = spectrum_noise(n, lambda f: band(f, 250, 5000, 1) * (1000 / np.maximum(f, 200)) ** 0.6, 11, 2)
    bed *= 0.55 + 0.08 * periodic_lfo(n, 3) + 0.05 * periodic_lfo(n, 7, 1.0)
    drops = np.zeros((2, n))
    r = rng(12)
    for i in range(5200):
        d = burst(0.025, 1000, 6500, r.uniform(0.002, 0.006), 1000 + i)
        place(drops, d, int(r.integers(n)), r.uniform(0.05, 0.35), r.uniform(-0.9, 0.9))
    for i in range(380):                    # fatter drops on the sill: little pitched taps
        d = bubble(r.uniform(1800, 3600), 0.03, rise=1.3, tau=0.006)
        place(drops, d, int(r.integers(n)), r.uniform(0.1, 0.4), r.uniform(-0.6, 0.6))
    return level_loop(bed + drops)


def wind():
    """storm wind round the cabin: low roar with gusts and a faint moving whistle (stereo loop)"""
    n = 16 * SR
    roar = spectrum_noise(n, lambda f: band(f, 40, 500, 2) * (100 / np.maximum(f, 40)) ** 0.5, 21, 2)
    gust = 0.6 + 0.25 * periodic_lfo(n, 2) + 0.15 * periodic_lfo(n, 5, 2.0)
    whistle = spectrum_noise(n, lambda f: np.exp(-((f - 900) / 120) ** 2) + 0.6 * np.exp(-((f - 1350) / 90) ** 2), 22, 2)
    whistle *= 0.12 * np.clip(periodic_lfo(n, 3, 0.5), 0, 1) ** 2
    return level_loop(roar * gust + whistle)


def thunder(seed):
    """a strike: crack, then a rolling rumble (stereo one-shot)"""
    r = rng(seed)
    n = int(7.0 * SR)
    t = t_axis(n)
    rumble = rng(seed + 1).standard_normal((2, n))
    rumble = lin_filter(rumble, lambda f: band(f, 25, 260, 2) * (60 / np.maximum(f, 25)) ** 0.6)
    roll = np.zeros(n)
    for _ in range(9):                      # the rolls: bumps of rumble arriving later and later
        c, w = r.uniform(0.15, 4.5), r.uniform(0.25, 0.9)
        roll += r.uniform(0.3, 1.0) * np.exp(-((t - c) / w) ** 2)
    roll = (roll + 0.15) * np.exp(-t / 2.6) * np.clip(t / 0.05, 0, 1)
    crack = rng(seed + 2).standard_normal((2, n)) * np.exp(-t / 0.09) * (t < 0.6)
    crack = lin_filter(crack, lambda f: band(f, 200, 3500, 1))
    return level_peak(fade_ends(rumble * roll * 1.6 + crack * 0.5, 0.002, 0.8), 0.85)


# ---------------------------------------------------------------- water
def leak():
    """rainwater spilling through the hole under the window onto the floor (mono loop)"""
    n = 6 * SR
    hiss = spectrum_noise(n, lambda f: band(f, 600, 4000, 2), 31)
    gurgle = spectrum_noise(n, lambda f: band(f, 3, 18, 2), 32)       # a slow wobble of the flow
    x = hiss * (0.5 + 0.25 * gurgle / (np.max(np.abs(gurgle)) + 1e-9)) * 0.5
    r = rng(33)
    for _ in range(420):
        place(x, bubble(r.uniform(350, 1400), r.uniform(0.02, 0.07)), int(r.integers(n)), r.uniform(0.15, 0.6))
    for _ in range(90):                     # splats on the puddle
        place(x, burst(0.05, 300, 3000, 0.01, int(r.integers(1e6))), int(r.integers(n)), r.uniform(0.2, 0.5))
    return level_loop(x)


def filter_hum():
    """the UV purifier: the lamp's ballast hum and the water running through it (mono loop)"""
    n = 4 * SR
    t = t_axis(n)
    hum = sum(a * np.sin(2 * np.pi * h * 120 * t + h) for h, a in ((1, 1.0), (2, 0.5), (3, 0.3), (4, 0.15), (6, 0.08)))
    buzz = np.sign(np.sin(2 * np.pi * 120 * t)) * 0.04
    buzz = circ_filter(buzz, lambda f: band(f, 0, 2500, 2))
    flow = spectrum_noise(n, lambda f: band(f, 500, 3500, 2), 41) * 0.25
    x = hum * 0.22 + buzz + flow
    r = rng(42)
    for _ in range(60):
        place(x, bubble(r.uniform(500, 1200), 0.04), int(r.integers(n)), r.uniform(0.05, 0.15))
    return level_loop(x)


def drip():
    """one drop from the purifier's tube into the jerrycan (one-shot; soundscape.gd raises its pitch
    as the can fills)"""
    x = bubble(900, 0.25, rise=2.0, tau=0.035) + 0.25 * burst(0.25, 1500, 7000, 0.006, 51)
    return level_peak(fade_ends(x))


def aquarium():
    """the reef tank: the return pump's motor, water falling back from the overflow, a few bubbles
    (mono loop)"""
    n = 8 * SR
    t = t_axis(n)
    motor = 0.18 * np.sin(2 * np.pi * 100 * t) + 0.08 * np.sin(2 * np.pi * 200 * t + 1) + 0.04 * np.sin(2 * np.pi * 300 * t)
    motor *= 1 + 0.1 * periodic_lfo(n, 16)
    flow = spectrum_noise(n, lambda f: band(f, 200, 2500, 2) * (400 / np.maximum(f, 200)) ** 0.5, 61) * 0.35
    flow *= 1 + 0.25 * spectrum_noise(n, lambda f: band(f, 0.5, 4, 2), 62) / 3
    x = motor + flow
    r = rng(63)
    for _ in range(70):
        place(x, bubble(r.uniform(300, 900), r.uniform(0.04, 0.09)), int(r.integers(n)), r.uniform(0.1, 0.3))
    return level_loop(x)


def bubbles():
    """the battery aerator: the air pump's buzz and a stream of bubbles off the airstone (mono loop)"""
    n = 6 * SR
    t = t_axis(n)
    pump = np.sign(np.sin(2 * np.pi * 60 * t)) * 0.5 + np.sin(2 * np.pi * 120 * t) * 0.5
    pump = circ_filter(pump, lambda f: band(f, 80, 700, 2)) * 0.08
    fizz = spectrum_noise(n, lambda f: band(f, 1500, 8000, 2), 71) * 0.10
    x = pump + fizz
    r = rng(72)
    for _ in range(1400):
        place(x, bubble(r.uniform(600, 2400), r.uniform(0.015, 0.05)), int(r.integers(n)), r.uniform(0.05, 0.35))
    return level_loop(x)


def pour():
    """pure water poured into the tank from the jerrycan (one-shot, ~2 s)"""
    n = int(2.2 * SR)
    t = t_axis(n)
    x = rng(81).standard_normal(n)
    # the splash's pitch rises as the jerrycan's glugs come faster
    x = lin_filter(x, lambda f: band(f, 400, 5000, 2)) * 0.4
    r = rng(82)
    g = 0.0
    while g < 1.9:
        place(x, bubble(r.uniform(180, 320) * (1 + 0.5 * g), 0.09, rise=1.4, tau=0.03), int(g * SR), 0.9)
        g += r.uniform(0.11, 0.2)
    for _ in range(160):
        place(x, bubble(r.uniform(600, 2000), 0.03), int(r.uniform(0, 2.0) * SR), r.uniform(0.1, 0.3))
    return level_peak(x * np.clip(t / 0.05, 0, 1) * np.clip((2.2 - t) / 0.35, 0, 1))


def plop():
    """something dropped into the tank (one-shot)"""
    x = bubble(260, 0.3, rise=2.4, tau=0.06) + 0.4 * burst(0.3, 500, 6000, 0.03, 91)
    r = rng(92)
    for i in range(10):
        place(x, bubble(r.uniform(700, 1800), 0.04), int(r.uniform(0.05, 0.25) * SR), r.uniform(0.1, 0.3))
    return level_peak(fade_ends(x))


def lantern():
    """the pressure lantern burning: the steady hiss of the mantle and a soft roar (mono loop)"""
    n = 4 * SR
    hiss = spectrum_noise(n, lambda f: band(f, 1800, 6500, 2), 101)
    roar = spectrum_noise(n, lambda f: band(f, 120, 500, 2), 102) * 0.8
    x = hiss * (1 + 0.04 * periodic_lfo(n, 9)) + roar * (1 + 0.15 * periodic_lfo(n, 5))
    return level_loop(x)


# ---------------------------------------------------------------- radio
def squelch():
    """the radio's squelch opening as a transmission comes in: a click, then a burst of static,
    cut off clean (one-shot)"""
    n = int(0.42 * SR)
    t = t_axis(n)
    click = np.zeros(n)
    click[:40] = np.hanning(80)[40:] * 1.0
    noise = rng(111).standard_normal(n)
    noise = lin_filter(noise, lambda f: band(f, 500, 4200, 3))
    shape = np.clip(t / 0.004, 0, 1) * (0.85 + 0.15 * np.sin(2 * np.pi * 31 * t)) * (t < 0.36)
    tone = 0.25 * np.sin(2 * np.pi * 1200 * t) * (t < 0.07)          # the set's alert pip
    return level_peak(fade_ends(click * 0.6 + noise * shape * 0.5 + tone, 0.0, 0.004))


def squelch_tail():
    """the squelch tail as a transmission ends: a short rush of static, then silence (one-shot)"""
    n = int(0.22 * SR)
    t = t_axis(n)
    noise = lin_filter(rng(121).standard_normal(n), lambda f: band(f, 600, 5000, 3))
    return level_peak(fade_ends(noise * np.clip(t / 0.002, 0, 1) * (t < 0.18), 0.0, 0.006), 0.55)


def radio_static():
    """the open channel's hiss and crackle under a transmission (mono loop)"""
    n = 4 * SR
    hiss = spectrum_noise(n, lambda f: band(f, 400, 3800, 3), 131)
    x = hiss * (0.8 + 0.2 * periodic_lfo(n, 11))
    r = rng(132)
    for _ in range(160):
        c = np.zeros(int(r.uniform(0.001, 0.004) * SR)) + r.choice([-1, 1])
        place(x, c * env_ar(c.size, 0.0002, 0.001), int(r.integers(n)), r.uniform(0.6, 2.0))
    return level_loop(x)


# ---------------------------------------------------------------- the room
def shutters():
    """the storm shutters rolling: a metal slat rattle that slows to a stop (one-shot)"""
    n = int(1.1 * SR)
    t = t_axis(n)
    x = lin_filter(rng(141).standard_normal(n), lambda f: band(f, 150, 1500, 2)) * 0.25 * (t < 0.95)
    r = rng(142)
    at = 0.0
    gap = 0.035
    while at < 0.9:
        k = ping(r.uniform(900, 1500), 0.08, 0.015, ((1, 1), (2.7, 0.5), (5.1, 0.25)))
        place(x, k + 0.3 * burst(0.08, 1000, 6000, 0.004, int(r.integers(1e6))), int(at * SR), r.uniform(0.3, 0.6))
        at += gap
        gap *= 1.06
    place(x, ping(220, 0.4, 0.08, ((1, 1), (2.3, 0.4))) + burst(0.4, 60, 600, 0.04, 143), int(0.95 * SR), 1.0)
    return level_peak(fade_ends(x))


def sandbag():
    """a sandbag dropped into the hole: a heavy, gritty thump (one-shot)"""
    n = int(0.6 * SR)
    t = t_axis(n)
    thump = np.sin(2 * np.pi * (55 + 40 * np.exp(-t / 0.03)) * t) * np.exp(-t / 0.09)
    grit = burst(0.6, 150, 2500, 0.07, 151)
    return level_peak(fade_ends(thump + grit * 0.6))


def chain():
    """the pendant lamp's pull chain: a few small links clinking (one-shot)"""
    n = int(0.5 * SR)
    x = np.zeros(n)
    r = rng(161)
    for i, at in enumerate((0.0, 0.03, 0.07, 0.15, 0.24)):
        place(x, ping(r.uniform(3000, 4200), 0.2, 0.03, ((1, 1), (2.4, 0.4))), int(at * SR), 1.0 / (1 + i * 0.5))
    place(x, burst(0.03, 1000, 5000, 0.003, 162), 0, 0.8)           # the switch inside
    return level_peak(fade_ends(x), 0.5)


def cabinet_open():
    """the supply cabinet's door swinging open: a short wooden creak (one-shot)"""
    n = int(0.8 * SR)
    t = t_axis(n)
    f = 160 + 120 * np.sin(np.pi * t / 0.8) + 15 * np.sin(2 * np.pi * 9 * t)
    ph = np.cumsum(f) / SR
    creak = (ph % 1.0) ** 6                  # stick-slip pulses, one per cycle
    creak = lin_filter(creak - creak.mean(), lambda f_: band(f_, 300, 3000, 2) + 0.8 * np.exp(-((f_ - 1100) / 200) ** 2))
    creak *= np.clip(t / 0.08, 0, 1) * np.clip((0.8 - t) / 0.2, 0, 1)
    latch = ping(1800, 0.1, 0.01, ((1, 1), (2.6, 0.5))) + burst(0.1, 800, 6000, 0.005, 171)
    x = creak * 0.6
    place(x, latch, 0, 0.7)
    return level_peak(fade_ends(x), 0.55)


def cabinet_close():
    """the cabinet door shutting: a wooden knock and the latch (one-shot)"""
    n = int(0.4 * SR)
    t = t_axis(n)
    knock = np.sin(2 * np.pi * (140 + 60 * np.exp(-t / 0.01)) * t) * np.exp(-t / 0.04)
    knock += 0.5 * burst(0.4, 200, 3000, 0.02, 181)
    place(knock, ping(2000, 0.1, 0.008, ((1, 1), (2.6, 0.5))), int(0.02 * SR), 0.4)
    return level_peak(fade_ends(knock), 0.6)


def clunk():
    """a heavy battery set down or picked up: a dull metallic clunk (one-shot)"""
    n = int(0.35 * SR)
    x = ping(180, 0.35, 0.05, ((1, 1), (2.1, 0.5), (3.9, 0.3), (6.3, 0.15))) + 0.4 * burst(0.35, 100, 2500, 0.02, 191)
    return level_peak(fade_ends(x), 0.6)


def scoop():
    """a scoop of salt from the sack: dry grains shifting (one-shot)"""
    n = int(0.45 * SR)
    t = t_axis(n)
    x = np.zeros(n)
    r = rng(201)
    for _ in range(500):
        place(x, burst(0.01, 2000, 10000, 0.001, int(r.integers(1e6))), int(r.uniform(0, 0.4) * SR),
              r.uniform(0.1, 1.0) * np.exp(-r.uniform(0, 0.4) / 0.2))
    return level_peak(fade_ends(x), 0.45)


# ---------------------------------------------------------------- music
NOTE = {n: i for i, n in enumerate(["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"])}
NOTE.update({"Db": 1, "Eb": 3, "Gb": 6, "Ab": 8, "Bb": 10})


def hz(name):
    """'A4' -> 440.0"""
    pitch, octave = name[:-1], int(name[-1])
    return 440.0 * 2 ** ((NOTE[pitch] + 12 * (octave + 1) - 69) / 12)


def tri_voice(freq, dur, vib=0.0, vib_rate=5.0, steps=8):
    """the UI's voice: a triangle in `steps` levels each side, softened (a chip triangle channel)"""
    n = int(dur * SR)
    t = t_axis(n)
    f = freq * (1 + vib * np.sin(2 * np.pi * vib_rate * t) * np.clip(t / 0.4, 0, 1))
    ph = (np.cumsum(f) / SR + 0.25) % 1.0
    x = 1 - 4 * np.abs(ph - 0.5)
    x = np.round(x * steps) / steps
    return lin_filter(x, lambda f_: band(f_, 0, 5000, 1))           # round the steps' edges off


def pulse_voice(freq, dur, duty=0.25, vib=0.0):
    n = int(dur * SR)
    t = t_axis(n)
    f = freq * (1 + vib * np.sin(2 * np.pi * 5.2 * t) * np.clip(t / 0.5, 0, 1))
    ph = (np.cumsum(f) / SR) % 1.0
    return np.where(ph < duty, 1.0, -1.0) - (2 * duty - 1)


def saw_partials(freq, n, detune_cents=(-7, 0, 7), top=6000.0):
    """band-limited detuned saws, built from their harmonics"""
    t = t_axis(n)
    x = np.zeros(n)
    for c in detune_cents:
        f0 = freq * 2 ** (c / 1200)
        ph0 = rng(int(f0 * 10)).uniform(0, 2 * np.pi)
        k = 1
        while f0 * k < top:
            x += np.sin(2 * np.pi * f0 * k * t + ph0 * k) / k * np.exp(-k / 6)
            k += 1
    return x / len(detune_cents)


def pad_chord(names, dur, attack=1.2, release=1.5):
    n = int(dur * SR)
    x = sum(saw_partials(hz(nm), n) for nm in names) / len(names)
    return x * adsr(n, attack, 1.0, 0.85, release)


def bell(freq, dur=2.5):
    """a soft music-box / glass bell"""
    return ping(freq, dur, 0.9, ((1, 1.0), (2.0, 0.35), (3.01, 0.12), (4.2, 0.06)))


def pluck(freq, dur=0.9):
    """a short chip pluck for arpeggios: triangle with a fast decay"""
    n = int(dur * SR)
    return tri_voice(freq, dur) * env_ar(n, 0.004, 0.22)


def sub(freq, dur):
    n = int(dur * SR)
    t = t_axis(n)
    return (0.4 * np.sin(2 * np.pi * freq * t) + 0.2 * np.sin(4 * np.pi * freq * t)) * adsr(n, 0.08, 0.5, 0.8, 0.6)


def reverb_ir(seconds, seed, brightness=4500.0):
    """a synthetic room: decaying stereo noise that darkens as it fades, plus a few early echoes"""
    n = int(seconds * SR)
    t = t_axis(n)
    r = rng(seed)
    ir = r.standard_normal((2, n)) * np.exp(-t / (seconds / 6.5))
    dark = lin_filter(ir, lambda f: band(f, 80, brightness * 0.35, 1))
    mix = np.clip(t / seconds * 3, 0, 1)
    ir = ir * (1 - mix) + dark * mix
    ir = lin_filter(ir, lambda f: band(f, 60, brightness, 1))
    for d, g in ((0.011, 0.5), (0.023, 0.35), (0.037, 0.25)):
        ir[:, int(d * SR)] += g * np.array([1.0, 0.8]) * 3
    ir[:, 0] = 0
    return ir / np.sqrt(np.sum(ir ** 2) / 2)


def mix_reverb(dry, ir, wet, loop):
    """add reverb: circular for a loop (its tail wraps into its start), linear otherwise"""
    n = dry.shape[-1]
    if loop:
        m = n
        a, b = dry, np.pad(ir, ((0, 0), (0, max(0, n - ir.shape[-1]))))[:, :n]
    else:
        m = n + ir.shape[-1]
        a, b = np.pad(dry, ((0, 0), (0, ir.shape[-1]))), np.pad(ir, ((0, 0), (0, n)))
    y = np.fft.irfft(np.fft.rfft(a, axis=-1) * np.fft.rfft(b, axis=-1), m, axis=-1)
    out = (np.pad(dry, ((0, 0), (0, m - n))) if not loop else dry) + wet * y
    return out


class Track:
    """a stereo buffer that notes get written into by beat"""

    def __init__(self, bpm, beats, tail=0.0):
        self.beat = 60.0 / bpm
        self.n = int((beats * self.beat + tail) * SR)
        self.buf = np.zeros((2, self.n))

    def add(self, x, beat, gain=1.0, pan=0.0, wrap=True):
        at = int(beat * self.beat * SR)
        if not wrap:
            x = x[: max(0, self.n - at)]
        place(self.buf, x, at, gain, pan)

    def dur(self, beats):
        return beats * self.beat


def title_theme():
    """'Ouroboros', the title screen: D minor going round i-VI-III-VII and back into itself.
    The first pass is pads, bass and a chip arpeggio; the second adds the melody. Loops."""
    tr = Track(72, 64)
    chords = [["D3", "F3", "A3", "C4", "E4"], ["Bb2", "D3", "F3", "A3"], ["F3", "A3", "C4", "E4"], ["C3", "E3", "G3", "A3"]]
    roots = ["D2", "Bb1", "F2", "C2"]
    arp_notes = [["D4", "F4", "A4", "C5", "E5"], ["Bb3", "D4", "F4", "A4", "D5"], ["F4", "A4", "C5", "E5", "A4"], ["C4", "E4", "G4", "A4", "E5"]]
    pattern = [0, 2, 4, 1, 3, 4, 2, 1]
    for cycle in range(2):
        for ci in range(4):
            b0 = cycle * 32 + ci * 8
            tr.add(pad_chord(chords[ci], tr.dur(8) + 1.5, 1.5, 2.0), b0, 0.22)
            tr.add(sub(hz(roots[ci]), tr.dur(6)), b0, 0.35)
            tr.add(sub(hz(roots[ci]), tr.dur(2)), b0 + 6, 0.25)
            for k in range(16):                                  # 8th-note arpeggio over 2 bars
                note = arp_notes[ci][pattern[k % 8]]
                g = 0.26 if k % 2 == 0 else 0.18
                if cycle == 0 and ci == 0 and k < 8:
                    g *= (k + 1) / 8                             # (the loop's start eases in)
                tr.add(pluck(hz(note)), b0 + k * 0.5, g, -0.35 if k % 2 else 0.35)
            if cycle == 0:
                tr.add(bell(hz(arp_notes[ci][4]) * 2), b0, 0.18, 0.2)
    melody = [("A4", 2), ("C5", 1), ("D5", 1), ("E5", 3), ("D5", 1),
              ("F5", 2), ("E5", 1), ("D5", 1), ("A4", 4),
              ("C5", 2), ("D5", 1), ("E5", 1), ("F5", 2), ("E5", 1), ("C5", 1),
              ("D5", 3), ("C5", 1), ("A4", 4)]
    b = 32
    for note, beats in melody:
        d = tr.dur(beats)
        x = tri_voice(hz(note), d + 0.3, vib=0.004) * adsr(int((d + 0.3) * SR), 0.03, 0.4, 0.7, 0.25)
        tr.add(x, b, 0.30, 0.0)
        b += beats
    out = mix_reverb(tr.buf, reverb_ir(3.2, 301), 0.35, loop=True)
    out = circ_filter(out, lambda f: band(f, 30, 9000, 1))
    return level_peak(out, MUSIC_PEAK)


def cabin_a():
    """'Tide Log', in the cabin: slow A minor, pads and a sparse music-box line built from the title's
    motif. Plays through once and ends."""
    tr = Track(60, 96, tail=4.0)
    chords = [["A2", "E3", "B3", "C4"], ["F2", "C3", "E3", "A3"], ["C3", "G3", "B3", "E4"], ["G2", "D3", "A3", "B3"],
              ["A2", "E3", "B3", "C4"], ["F2", "C3", "E3", "A3"], ["E2", "B2", "D3", "A3"], ["A2", "E3", "A3", "C4"]]
    roots = ["A1", "F1", "C2", "G1", "A1", "F1", "E1", "A1"]
    for i, ch in enumerate(chords):
        b0 = i * 12
        last = i == len(chords) - 1
        tr.add(pad_chord(ch, tr.dur(12) + (4 if last else 2), 2.5, 3.5 if last else 2.0), b0, 0.24, wrap=False)
        tr.add(sub(hz(roots[i]), tr.dur(12) + (2 if last else 0)), b0, 0.30, wrap=False)
    # the motif (the title's A C D E D, here E G A B A) and its answers, on a music box
    phrases = {
        4: [("E5", 1), ("G5", 1), ("A5", 1), ("B5", 3)],
        16: [("A5", 1), ("G5", 1), ("E5", 2), ("D5", 2)],
        28: [("E5", 1), ("G5", 1), ("A5", 1), ("B5", 1.5), ("A5", 2.5)],
        40: [("G5", 2), ("E5", 1), ("D5", 1), ("C5", 2)],
        52: [("E5", 1), ("G5", 1), ("A5", 1), ("B5", 3)],
        64: [("C6", 2), ("B5", 1), ("A5", 1), ("G5", 2)],
        76: [("E5", 1), ("G5", 1), ("A5", 1), ("B5", 1), ("A5", 2)],
        86: [("E5", 2), ("C5", 2), ("A4", 4)],
    }
    for start, notes in phrases.items():
        b = start
        for note, beats in notes:
            tr.add(bell(hz(note), 3.0), b, 0.28, 0.15, wrap=False)
            b += beats
    r = rng(311)
    for i in range(14):                           # stray low plucks, like water dripping in the dark
        b = r.uniform(2, 88)
        note = r.choice(["A3", "C4", "E4", "G4", "B3"])
        tr.add(pluck(hz(note), 1.2), b, 0.12, r.uniform(-0.6, 0.6), wrap=False)
    out = mix_reverb(tr.buf, reverb_ir(4.0, 312, 4000), 0.45, loop=False)
    out = lin_filter(out, lambda f: band(f, 30, 8000, 1))
    out = fade_ends(out, 0.5, 4.0)
    return level_peak(out, MUSIC_PEAK * 0.9)


def cabin_b():
    """'Low Water', in the cabin: F lydian drifting to C, plucked arpeggios under a soft pulse-wave
    line. Plays through once and ends."""
    tr = Track(66, 80, tail=4.0)
    chords = [["F2", "C3", "E3", "G3", "B3"], ["E2", "B2", "D3", "G3"], ["D2", "A2", "C3", "F3"], ["C2", "G2", "B2", "E3"],
              ["F2", "C3", "E3", "A3"], ["E2", "B2", "D3", "G3"], ["D2", "A2", "C3", "F3"], ["C2", "G2", "C3", "E3"],
              ["F2", "C3", "E3", "G3"], ["C2", "G2", "C3", "E3"]]
    arps = [["F4", "A4", "C5", "E5", "B4"], ["E4", "G4", "B4", "D5"], ["D4", "F4", "A4", "C5"], ["C4", "E4", "G4", "B4"],
            ["F4", "A4", "C5", "E5"], ["E4", "G4", "B4", "D5"], ["D4", "F4", "A4", "C5"], ["C4", "E4", "G4", "C5"],
            ["F4", "A4", "C5", "G5"], ["C4", "E4", "G4", "C5"]]
    for i, ch in enumerate(chords):
        b0 = i * 8
        last = i == len(chords) - 1
        tr.add(pad_chord(ch, tr.dur(8) + (4 if last else 1.5), 1.8, 3.5 if last else 1.8), b0, 0.20, wrap=False)
        tr.add(sub(hz(ch[0]), tr.dur(8)), b0, 0.28, wrap=False)
        seq = arps[i]
        steps = 8 if last else 16
        for k in range(steps):
            note = seq[[0, 1, 2, 3, 2, 1][k % 6] % len(seq)]
            g = 0.18 * (1 - k / steps * 0.6 if last else 1)
            tr.add(pluck(hz(note), 1.0), b0 + k * 0.5, g, 0.4 * np.sin(k * 0.9), wrap=False)
    melody = {
        16: [("C5", 2), ("B4", 1), ("G4", 1), ("A4", 4)],
        24: [("E5", 2), ("D5", 1), ("C5", 1), ("B4", 3), ("G4", 1)],
        40: [("A4", 1), ("C5", 1), ("E5", 2), ("D5", 2), ("B4", 2)],
        48: [("C5", 2), ("E5", 2), ("G5", 3), ("E5", 1)],
        56: [("D5", 2), ("C5", 1), ("A4", 1), ("B4", 2), ("G4", 2)],
        64: [("A4", 2), ("C5", 2), ("E5", 4)],
        72: [("D5", 2), ("C5", 2), ("C5", 4)],
    }
    for start, notes in melody.items():
        b = start
        for note, beats in notes:
            d = tr.dur(beats)
            n = int((d + 0.3) * SR)
            x = pulse_voice(hz(note), d + 0.3, 0.3, vib=0.003) * adsr(n, 0.05, 0.5, 0.6, 0.3)
            x = lin_filter(x, lambda f: band(f, 0, 2600, 2))
            tr.add(x, b, 0.22, -0.1, wrap=False)
            b += beats
    out = mix_reverb(tr.buf, reverb_ir(3.6, 321, 4200), 0.4, loop=False)
    out = lin_filter(out, lambda f: band(f, 30, 8500, 1))
    out = fade_ends(out, 0.5, 4.0)
    return level_peak(out, MUSIC_PEAK * 0.9)


def night():
    """lights out: a falling figure over a Dm chord, fading into the dark (sting)"""
    tr = Track(60, 6, tail=3.0)
    tr.add(pad_chord(["D3", "F3", "A3", "C4"], 6.0, 1.0, 3.5), 0, 0.25, wrap=False)
    for i, nt in enumerate(["A4", "F4", "D4", "A3"]):
        d = 1.4
        x = tri_voice(hz(nt), d) * adsr(int(d * SR), 0.02, 0.4, 0.5, 0.6)
        tr.add(x, 0.3 + i * 1.0, 0.18 * (1 - i * 0.12), 0.0, wrap=False)
    out = mix_reverb(tr.buf, reverb_ir(4.0, 331, 3500), 0.5, loop=False)
    return level_peak(fade_ends(out, 0.01, 2.0), MUSIC_PEAK * 0.8)


def morning():
    """the morning: a rising F major arpeggio on bells (sting)"""
    tr = Track(90, 6, tail=2.0)
    tr.add(pad_chord(["F3", "A3", "C4", "E4"], 4.5, 0.6, 2.5), 0, 0.18, wrap=False)
    for i, nt in enumerate(["C5", "F5", "A5", "C6", "E6"]):
        tr.add(bell(hz(nt), 3.0), i * 0.5, 0.3, -0.3 + 0.15 * i, wrap=False)
    out = mix_reverb(tr.buf, reverb_ir(3.0, 341), 0.4, loop=False)
    return level_peak(fade_ends(out, 0.01, 1.5), MUSIC_PEAK * 0.8)


def mono(x):
    return x if x.ndim == 1 else x.mean(axis=0)


SOUNDS = {
    "rain": rain, "wind": wind,
    "thunder1": lambda: thunder(1), "thunder2": lambda: thunder(7),
    "leak": leak, "filter_hum": filter_hum, "drip": drip,
    "aquarium": aquarium, "bubbles": bubbles, "pour": pour, "plop": plop,
    "lantern": lantern,
    "squelch": squelch, "squelch_tail": squelch_tail, "radio_static": radio_static,
    "shutters": shutters, "sandbag": sandbag, "chain": chain,
    "cabinet_open": cabinet_open, "cabinet_close": cabinet_close, "clunk": clunk, "scoop": scoop,
    "music_title": title_theme, "music_cabin_a": cabin_a, "music_cabin_b": cabin_b,
    "music_night": night, "music_morning": morning,
}


def main(names):
    print(f"writing to {OUT}")
    for name in names or SOUNDS:
        x = SOUNDS[name]()
        write(name, x, 6 if name.startswith("music") else 4)


if __name__ == "__main__":
    main(sys.argv[1:])
