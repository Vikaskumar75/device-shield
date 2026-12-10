"""Synthesize a quiet ambient pad (royalty-free, generated) for the video bed.

Usage: music.py seconds out.wav
Am9 - Fmaj7 - Cadd9 - G6, 8 s per chord, soft attack, slightly detuned partials,
plus a gentle low pulse. Reverb/EQ are added later with ffmpeg.
"""
import sys, wave
import numpy as np

SR = 48000
dur = float(sys.argv[1]); out = sys.argv[2]
n = int(dur * SR)
t = np.arange(n) / SR

def hz(m): return 440.0 * 2 ** ((m - 69) / 12)
chords = [[45, 57, 60, 64, 67, 71], [41, 53, 57, 60, 64, 69], [48, 55, 60, 62, 64, 67], [43, 55, 59, 62, 64, 69]]
seg = 8.0
mix = np.zeros(n)
k = 0
start = 0.0
while start < dur:
    notes = chords[k % 4]
    s0 = int(start * SR); s1 = min(n, int((start + seg + 3.0) * SR))
    tt = t[s0:s1] - start
    env = np.minimum(1, tt / 2.5) * np.clip((seg + 3.0 - tt) / 3.0, 0, 1)
    sig = np.zeros(s1 - s0)
    for i, m in enumerate(notes):
        f = hz(m)
        amp = 0.55 if i == 0 else 0.32
        for det in (-0.12, 0.12):
            ph = 2 * np.pi * f * (1 + det / 100) * tt
            sig += amp * (np.sin(ph) + 0.18 * np.sin(2 * ph) + 0.06 * np.sin(3 * ph))
    # slow shimmer
    sig *= 1 + 0.08 * np.sin(2 * np.pi * 0.17 * tt)
    mix[s0:s1] += sig * env
    start += seg; k += 1
# soft pulse on the root every beat (90 bpm), very low
beat = 60 / 90
pulse = np.zeros(n)
for b in np.arange(0, dur, beat):
    s0 = int(b * SR); s1 = min(n, s0 + int(0.6 * SR))
    tt = t[s0:s1] - b
    root = hz(chords[int(b // seg) % 4][0] + 12)
    pulse[s0:s1] += np.sin(2 * np.pi * root * tt) * np.exp(-tt * 6) * 0.5
mix += pulse
# master fades
fade = int(3 * SR)
mix[:fade] *= np.linspace(0, 1, fade); mix[-fade:] *= np.linspace(1, 0, fade)
mix /= np.max(np.abs(mix)) + 1e-9
stereo = np.stack([mix, np.roll(mix, int(0.011 * SR))], axis=1) * 0.8
with wave.open(out, "wb") as w:
    w.setnchannels(2); w.setsampwidth(2); w.setframerate(SR)
    w.writeframes((stereo * 32767).astype(np.int16).tobytes())
