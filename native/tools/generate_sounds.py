#!/usr/bin/env python3
"""Synthesises every sound effect of the app (no third-party audio, so no licences).
Output: Resources/Sounds/*.wav   Requires: pip install numpy"""
import os, wave
import numpy as np

SR = 44100
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'Resources', 'Sounds')
os.makedirs(OUT, exist_ok=True)
rng = np.random.default_rng(7)

def t_axis(d): return np.arange(int(SR * d)) / SR
def env(n, attack=0.01, release=0.05):
    e = np.ones(n); a = max(1, int(SR * attack)); r = max(1, int(SR * release))
    e[:a] = np.linspace(0, 1, a); e[-r:] = np.minimum(e[-r:], np.linspace(1, 0, r)); return e
def lowpass(x, k):
    kern = np.ones(k) / k; return np.convolve(x, kern, mode='same')
def save(name, x, peak=0.8):
    x = x / (np.max(np.abs(x)) + 1e-9) * peak
    with wave.open(os.path.join(OUT, name + '.wav'), 'wb') as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes((x * 32767).astype(np.int16).tobytes())

# Engine pulling away: rising pitch, harmonics, a little roughness.
d = 3.2; t = t_axis(d)
f = 52 + 78 * (t / d) ** 0.8
phase = 2 * np.pi * np.cumsum(f) / SR
x = sum((1.0 / k) * np.sin(k * phase + k) for k in range(1, 8))
x *= 1 + 0.25 * np.sin(2 * np.pi * (18 + 40 * t / d) * t)
x += 0.35 * lowpass(rng.standard_normal(len(t)), 25)
save('engine_drive', x * env(len(t), 0.15, 0.6), 0.55)

# Car horn: two tones (G4 + B4), slightly rough.
def horn(d):
    t = t_axis(d)
    x = sum(np.sign(np.sin(2 * np.pi * f * t)) * 0.4 + np.sin(2 * np.pi * f * t) for f in (392, 494))
    return x * env(len(t), 0.01, 0.06)
save('horn', horn(0.7), 0.6)
save('horn_short', horn(0.28), 0.6)

# Turn-signal relay: tick-tock.
def click(freq, d=0.035):
    t = t_axis(d); return (np.sin(2 * np.pi * freq * t) + 0.5 * rng.standard_normal(len(t))) * np.exp(-t * 140)
tick = np.concatenate([click(2400), np.zeros(int(SR * 0.09)), click(1700)])
save('tick', tick, 0.5)

# Correct tap: short rising pop.
t = t_axis(0.14); f = 520 + 520 * t / 0.14
save('tap_ok', np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t * 14), 0.6)

# Too early: low blip.
t = t_axis(0.12); save('blip_low', np.sin(2 * np.pi * 200 * t) * np.exp(-t * 22), 0.5)

# Success: C major arpeggio chime.
notes = [523.25, 659.25, 783.99, 1046.5]; out = np.zeros(int(SR * 1.6))
for i, fr in enumerate(notes):
    tt = t_axis(1.0); s = (np.sin(2 * np.pi * fr * tt) + 0.3 * np.sin(2 * np.pi * 2 * fr * tt)) * np.exp(-tt * 4.2)
    o = int(SR * 0.11 * i); out[o:o + len(s)] += s
save('success', out, 0.7)

# Placement whoosh + settle.
t = t_axis(0.7); n = lowpass(rng.standard_normal(len(t)), 9)
sweep = np.sin(2 * np.pi * np.cumsum(180 + 420 * (t / 0.7) ** 2) / SR)
save('place', (n * 0.8 + sweep * 0.5) * np.sin(np.pi * np.minimum(t / 0.7, 1)) ** 1.5, 0.6)

# Traffic-light phase change: soft relay click.
save('signal_change', click(700, 0.08) * 1.0, 0.5)

# Emergency siren (European two-tone "nee-naw"): 2.4 s, alternating 466 / 622 Hz every 0.5 s.
t = t_axis(2.4)
freq = np.where((t // 0.5) % 2 == 0, 466.0, 622.0)
phase = 2 * np.pi * np.cumsum(freq) / SR
x = np.sin(phase) + 0.35 * np.sign(np.sin(phase)) + 0.2 * np.sin(2 * phase)
save('siren', x * env(len(t), 0.03, 0.15), 0.55)

print('sounds written to', os.path.abspath(OUT))
