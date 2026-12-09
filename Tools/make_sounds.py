"""Soft chime sounds for Feedback.swift (Wanderkin/Resources/Sounds). Synthesized, no samples, no licences.
Run: python3 Tools/make_sounds.py   (numpy only)"""
import numpy as np, wave, os, sys

SR = 22050
OUT = sys.argv[1] if len(sys.argv) > 1 else "Wanderkin/Resources/Sounds"

def note(freq, dur, vol=1.0):
    t = np.arange(int(SR * dur)) / SR
    # Bell-ish: fundamental + soft overtones, fast attack, exponential decay.
    w = np.sin(2*np.pi*freq*t) + 0.35*np.sin(2*np.pi*freq*2*t)*np.exp(-t*6) + 0.12*np.sin(2*np.pi*freq*3.01*t)*np.exp(-t*9)
    env = np.minimum(1, t / 0.006) * np.exp(-t * 4.5)
    return vol * w * env

def seq(notes, total):
    out = np.zeros(int(SR * total))
    for start, freq, dur, vol in notes:
        n = note(freq, dur, vol)
        i = int(start * SR)
        out[i:i+len(n)] += n[:len(out)-i]
    return out

def save(name, x, peak=0.32):
    x = x / max(1e-9, np.abs(x).max()) * peak
    fade = int(SR * 0.03)
    x[-fade:] *= np.linspace(1, 0, fade)
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as f:
        f.setnchannels(1); f.setsampwidth(2); f.setframerate(SR)
        f.writeframes((x * 32767).astype(np.int16).tobytes())

C5, D5, E5, G5, A5, C6, D6, E6, G6 = 523.25, 587.33, 659.25, 783.99, 880.0, 1046.5, 1174.66, 1318.5, 1568.0
os.makedirs(OUT, exist_ok=True)
save("hatch", seq([(0, C5, 1.0, .8), (0.09, E5, 1.0, .8), (0.18, G5, 1.2, .9)], 1.4))
save("rarityReveal", seq([(0, G5, .9, .6), (0.07, A5, .9, .6), (0.14, C6, .9, .7), (0.21, D6, .9, .7), (0.28, G6, 1.4, .9)], 1.7))
save("tradeComplete", seq([(0, E5, 1.0, .8), (0.16, A5, 1.3, .9)], 1.5))
save("elder", seq([(0, C5, 1.8, .7), (0.0, E5, 1.8, .5), (0.0, G5, 1.8, .5), (0.25, C6, 1.6, .7)], 2.0))
save("tripHome", seq([(0, G5, .7, .8), (0.11, D6, .9, .7)], 1.0))
print("ok", sorted(os.listdir(OUT)))
