#!/usr/bin/env python3
"""Sons et ambiances originaux d'ETERNAL, synthétisés de façon reproductible (graine fixe).
Aucune source externe : œuvres originales du projet (licence du dépôt), pas d'enregistrement tiers.
Sortie : assets/audio/sfx/*.ogg et assets/audio/ambience/*.ogg (OGG Vorbis 44,1 kHz) + SOURCE.json.
Les boucles sont rendues circulaires (fondu enchaîné fin -> début) pour boucler sans clic.
Usage : python3 tools/synth_audio.py"""
import json, os, subprocess, tempfile, wave
import numpy as np
from scipy import signal

SR = 44100
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
rng = np.random.default_rng(20261201)

def noise(n): return rng.standard_normal(n)
def t_(d): return np.arange(int(d * SR)) / SR
def env_adsr(n, a, d, s, r):
    e = np.ones(n) * s
    A, D, R = int(a * SR), int(d * SR), int(r * SR)
    e[:A] = np.linspace(0, 1, A, endpoint=False) if A else e[:A]
    e[A:A + D] = np.linspace(1, s, D, endpoint=False)
    if R: e[-R:] *= np.linspace(1, 0, R)
    return e
def bp(x, lo, hi, order=2): return signal.sosfilt(signal.butter(order, [lo, hi], 'band', fs=SR, output='sos'), x)
def lp(x, f, order=2): return signal.sosfilt(signal.butter(order, f, 'low', fs=SR, output='sos'), x)
def hp(x, f, order=2): return signal.sosfilt(signal.butter(order, f, 'high', fs=SR, output='sos'), x)
def norm(x, peak=0.89): m = np.max(np.abs(x)) + 1e-9; return x / m * peak
def brown(n):
    b = np.cumsum(noise(n)); b -= signal.savgol_filter(b, 4001, 1) if n > 4001 else b.mean(); return b
def reverb(x, decay=1.2, mix=0.25, pre=0.02):
    n = int(decay * SR); ir = noise(n) * np.exp(-np.linspace(0, 7, n)); ir = lp(ir, 5000)
    wet = signal.fftconvolve(x, ir)[:len(x)]; wet = np.roll(wet, int(pre * SR))
    return x * (1 - mix) + norm(wet, np.max(np.abs(x))) * mix
def loopify(x, fade=1.5):
    f = int(fade * SR); head, tail = x[:f], x[-f:]; w = np.linspace(0, 1, f)
    out = x[f:].copy(); out[-f:] = tail * (1 - w) + head * w
    return out

def write(path, x, stereo=None, q=4):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    data = x if stereo is None else np.stack([x, stereo], 1)
    data = np.clip(data, -1, 1); pcm = (data * 32767).astype(np.int16)
    with tempfile.NamedTemporaryFile(suffix='.wav', delete=False) as tf:
        with wave.open(tf.name, 'wb') as w:
            w.setnchannels(1 if stereo is None else 2); w.setsampwidth(2); w.setframerate(SR); w.writeframes(pcm.tobytes())
        subprocess.run(['ffmpeg', '-y', '-loglevel', 'error', '-i', tf.name, '-c:a', 'libvorbis', '-q:a', str(q), path], check=True)
    os.unlink(tf.name)

# --- Effets -------------------------------------------------------------------------
def whoosh(d=0.32, lo=500, hi=3200, seed_shift=0):
    n = int(d * SR); x = noise(n); out = np.zeros(n); seg = 512
    freqs = np.concatenate([np.linspace(lo, hi, n // 2), np.linspace(hi, lo * 0.7, n - n // 2)])
    for i in range(0, n, seg):
        f = freqs[i]; out[i:i + seg] = bp(x[max(0, i - 2048):i + seg], max(80, f * 0.6), min(18000, f * 1.6))[-len(out[i:i + seg]):]
    e = np.sin(np.linspace(0, np.pi, n)) ** 2
    return norm(out * e, 0.7)

def fire_cast():
    d = 0.6; t = t_(d); x = bp(noise(len(t)), 200, 2400) * np.exp(-t * 3) * (1 - np.exp(-t * 40))
    crack = np.zeros(len(t))
    for _ in range(25):
        i = rng.integers(0, len(t) - 400); crack[i:i + 300] += noise(300) * np.exp(-np.arange(300) / 40) * rng.uniform(0.2, 0.7)
    return norm(x + hp(crack, 1500) * 0.6 + whoosh(d, 300, 1800) * 0.6)
def fire_explode():
    d = 1.1; t = t_(d); boom = lp(noise(len(t)), 900) * np.exp(-t * 5)
    sub = np.sin(2 * np.pi * (60 * np.exp(-t * 2)) * t) * np.exp(-t * 6)
    crackle = hp(noise(len(t)), 2500) * np.exp(-t * 4) * 0.3
    return norm(reverb(boom + sub * 0.8 + crackle, 0.8, 0.2))
def heal():
    d = 1.4; t = t_(d); x = np.zeros(len(t))
    for i, f in enumerate([523.25, 659.25, 783.99, 1046.5]):
        st = i * 0.09; e = np.clip((t - st) * 30, 0, 1) * np.exp(-np.clip(t - st, 0, None) * 2.4)
        x += np.sin(2 * np.pi * f * t) * e * 0.4 + np.sin(2 * np.pi * f * 2.01 * t) * e * 0.12
    shimmer = bp(noise(len(t)), 5000, 9000) * np.exp(-t * 3) * 0.08
    return norm(reverb(x + shimmer, 1.4, 0.35))
def level_up():
    d = 2.2; t = t_(d); x = np.zeros(len(t))
    for i, f in enumerate([392.0, 523.25, 659.25, 783.99, 1046.5]):
        st = i * 0.12; e = np.clip((t - st) * 25, 0, 1) * np.exp(-np.clip(t - st, 0, None) * 1.6)
        x += (np.sin(2 * np.pi * f * t) + 0.3 * np.sin(2 * np.pi * f * 3 * t)) * e * 0.3
    return norm(reverb(x, 1.8, 0.35))
def reward():
    d = 1.6; t = t_(d); x = np.zeros(len(t))
    for i, f in enumerate([659.25, 880.0, 1318.5]):
        st = i * 0.07; e = np.clip((t - st) * 40, 0, 1) * np.exp(-np.clip(t - st, 0, None) * 2.8)
        x += np.sin(2 * np.pi * f * t) * e * (0.5 - i * 0.1)
    return norm(reverb(x, 1.2, 0.3))
def quest():
    d = 1.3; t = t_(d); x = np.zeros(len(t))
    for i, f in enumerate([293.66, 440.0, 587.33]):
        st = i * 0.14; e = np.clip((t - st) * 20, 0, 1) * np.exp(-np.clip(t - st, 0, None) * 2.0)
        x += (np.sin(2 * np.pi * f * t) + 0.25 * np.sin(2 * np.pi * f * 2 * t)) * e * 0.35
    return norm(reverb(x, 1.3, 0.3))
def growl(d=1.2, base=70):
    t = t_(d); f = base * (1 + 0.15 * np.sin(2 * np.pi * 3 * t)); ph = 2 * np.pi * np.cumsum(f) / SR
    saw = signal.sawtooth(ph) * (1 + 0.6 * bp(noise(len(t)), 20, 60) * 5)
    x = bp(saw, 80, 1400) + bp(noise(len(t)), 200, 900) * 0.3
    return norm(x * env_adsr(len(t), 0.08, 0.2, 0.8, 0.4))
def boss_roar():
    a = growl(2.4, 48); b = growl(2.4, 72)
    return norm(reverb(a + 0.6 * b, 2.0, 0.35))
def shockwave():
    d = 1.6; t = t_(d); sub = np.sin(2 * np.pi * (45 * np.exp(-t)) * t) * np.exp(-t * 2.5)
    rumble = lp(noise(len(t)), 300) * np.exp(-t * 2.2); debris = bp(noise(len(t)), 1500, 6000) * np.exp(-t * 5) * 0.2
    return norm(reverb(sub + rumble * 1.4 + debris, 1.5, 0.3))
def whimper():
    d = 0.7; t = t_(d); f = 900 * np.exp(-t * 1.5) + 300; ph = 2 * np.pi * np.cumsum(f) / SR
    return norm((np.sin(ph) + 0.4 * np.sin(2 * ph)) * env_adsr(len(t), 0.02, 0.1, 0.6, 0.4) * (1 + 0.2 * np.sin(2 * np.pi * 9 * t)))

# --- Ambiances (boucles) ---------------------------------------------------------------
def birds(dur, density):
    out = np.zeros(int(dur * SR)); t0 = 0.0
    while t0 < dur - 1:
        t0 += rng.exponential(1 / density); n = rng.integers(2, 6); f0 = rng.uniform(2600, 4800)
        for k in range(n):
            d = rng.uniform(0.04, 0.12); tt = t_(d); f = f0 * (1 + rng.uniform(-0.25, 0.25)) * (1 + 0.35 * np.sin(np.pi * tt / d))
            s = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.sin(np.pi * tt / d) ** 2
            i = int((t0 + k * rng.uniform(0.08, 0.16)) * SR)
            if i + len(s) < len(out): out[i:i + len(s)] += s * rng.uniform(0.05, 0.16)
    return out
def wind(dur, strength=1.0):
    n = int(dur * SR); x = bp(noise(n), 150, 1200); g = lp(noise(n), 0.4); g = 0.55 + 0.45 * norm(g, 1.0)
    leaves = bp(noise(n), 2500, 7000) * (g ** 3) * 0.18
    return x * g * 0.5 * strength + leaves
def forest(dur=60):
    w = wind(dur, 0.9); b = birds(dur, 0.7); insects = bp(noise(int(dur * SR)), 4500, 6500) * 0.02 * (1 + np.sin(2 * np.pi * 0.2 * t_(dur)))
    l = w + b + insects; r = wind(dur, 0.9) * 0.6 + w * 0.4 + birds(dur, 0.5) + insects
    return loopify(norm(l, 0.5)), loopify(norm(r, 0.5))
def village(dur=60):
    w = wind(dur, 0.5) * 0.6; b = birds(dur, 0.45)
    # Rumeur lointaine : bruit filtré dans la bande des voix, modulé en syllabes, très bas.
    n = int(dur * SR); murmur = bp(noise(n), 250, 1100) * (0.5 + 0.5 * np.abs(lp(noise(n), 6)) * 20).clip(0, 1) * 0.08
    l = w + b + murmur; r = wind(dur, 0.5) * 0.6 + birds(dur, 0.35) + murmur
    return loopify(norm(l, 0.45)), loopify(norm(r, 0.45))
def stream(dur=30):
    n = int(dur * SR); x = bp(noise(n), 300, 3000) * 0.4 + bp(noise(n), 3000, 9000) * 0.15
    bub = np.zeros(n)
    for _ in range(int(dur * 18)):
        i = rng.integers(0, n - 3000); d = int(rng.uniform(0.01, 0.04) * SR); f = rng.uniform(500, 1800)
        tt = np.arange(d) / SR; bub[i:i + d] += np.sin(2 * np.pi * f * (1 + 4 * tt / (d / SR)) * tt) * np.exp(-tt * 60) * rng.uniform(0.1, 0.4)
    return loopify(norm(x * (0.8 + 0.2 * lp(noise(n), 2) * 30) + bub, 0.6))
def fountain(dur=30):
    n = int(dur * SR); splash = hp(noise(n), 1500) * 0.35 + bp(noise(n), 400, 1500) * 0.25
    return loopify(norm(splash * (0.85 + 0.15 * np.sin(2 * np.pi * 0.7 * t_(dur))), 0.55))
def fire_loop(dur=30):
    n = int(dur * SR); base = lp(noise(n), 400) * 0.5; crack = np.zeros(n)
    for _ in range(int(dur * 14)):
        i = rng.integers(0, n - 800); crack[i:i + 600] += noise(600) * np.exp(-np.arange(600) / rng.uniform(20, 120)) * rng.uniform(0.1, 0.9)
    return loopify(norm(base + hp(crack, 1200) * 0.7, 0.6))
def crypt(dur=60):
    n = int(dur * SR); tt = t_(dur)
    drone = sum(np.sin(2 * np.pi * f * tt + rng.uniform(0, 6)) * a for f, a in [(41.2, 0.5), (55.0, 0.35), (82.4, 0.15)]) * (0.75 + 0.25 * np.sin(2 * np.pi * 0.05 * tt))
    air = lp(noise(n), 250) * 0.6
    drips = np.zeros(n)
    for _ in range(int(dur * 0.8)):
        i = rng.integers(0, n - 8000); f = rng.uniform(900, 2200); d = 3000; ts = np.arange(d) / SR
        drips[i:i + d] += np.sin(2 * np.pi * f * (1 + 2.5 * ts) * ts) * np.exp(-ts * 45) * rng.uniform(0.2, 0.5)
    x = drone * 0.4 + air + reverb(drips, 2.5, 0.5)
    return loopify(norm(x, 0.5))
def tavern(dur=45):
    n = int(dur * SR); tt = t_(dur)
    voices = np.zeros(n)
    for k in range(6):
        g = (np.abs(lp(noise(n), rng.uniform(3, 7))) * 25).clip(0, 1); f = rng.uniform(300, 700)
        voices += bp(noise(n), f * 0.6, f * 2.2) * g * rng.uniform(0.3, 0.6)
    clinks = np.zeros(n)
    for _ in range(int(dur * 0.6)):
        i = rng.integers(0, n - 6000); f = rng.uniform(2200, 3800); ts = np.arange(5000) / SR
        clinks[i:i + 5000] += (np.sin(2 * np.pi * f * ts) + 0.5 * np.sin(2 * np.pi * f * 2.7 * ts)) * np.exp(-ts * 25) * rng.uniform(0.05, 0.15)
    fire = fire_loop(dur + 1.5)[:n] * 0.25
    x = reverb(voices * 0.5 + clinks, 0.9, 0.3) + fire
    return loopify(norm(x, 0.45))
def forge(dur=24):
    n = int(dur * SR); x = fire_loop(dur + 1.5)[:n] * 0.5
    for k in range(int(dur / 2.2)):
        i = int((k * 2.2 + rng.uniform(0, 0.3)) * SR); ts = np.arange(int(1.2 * SR)) / SR
        ring = sum(np.sin(2 * np.pi * f * ts) * a * np.exp(-ts * dcy) for f, a, dcy in [(1180, 0.5, 4), (2950, 0.3, 6), (4410, 0.2, 9), (650, 0.25, 7)])
        hit = hp(noise(len(ts)), 2000) * np.exp(-ts * 80) * 0.6
        if i + len(ts) < n: x[i:i + len(ts)] += (ring + hit) * 0.6
    return loopify(norm(x, 0.6))

def main():
    S = os.path.join(ROOT, 'assets/audio/sfx/'); A = os.path.join(ROOT, 'assets/audio/ambience/')
    sfx = {"whoosh_1": whoosh(0.28, 600, 3400), "whoosh_2": whoosh(0.32, 450, 2800), "whoosh_3": whoosh(0.3, 700, 3800),
           "whoosh_heavy": whoosh(0.5, 250, 1800), "fire_cast": fire_cast(), "fire_explode": fire_explode(), "heal": heal(),
           "level_up": level_up(), "reward": reward(), "quest": quest(), "growl": growl(), "boss_roar": boss_roar(),
           "shockwave": shockwave(), "whimper": whimper()}
    for k, v in sfx.items():
        write(S + k + ".ogg", v)
    f_l, f_r = forest(); write(A + "forest.ogg", f_l, f_r, 3)
    v_l, v_r = village(); write(A + "village.ogg", v_l, v_r, 3)
    write(A + "stream.ogg", stream(), q=3); write(A + "fountain.ogg", fountain(), q=3)
    write(A + "fire.ogg", fire_loop(), q=3); write(A + "crypt.ogg", crypt(), q=3)
    write(A + "tavern.ogg", tavern(), q=3); write(A + "forge.ogg", forge(), q=3)
    for d in (S, A):
        files = sorted(f for f in os.listdir(d) if f.endswith('.ogg'))
        json.dump({"author": "ETERNAL (synthèse originale, tools/synth_audio.py)", "license": "Œuvre originale du projet ETERNAL",
                   "method": "Synthèse numérique reproductible (graine 20261201) : bruits filtrés, oscillateurs, réverbération par convolution. Aucun enregistrement tiers.",
                   "format": "OGG Vorbis 44,1 kHz", "files": files, "note": "À remplacer par des enregistrements CC0 vérifiés quand ils seront livrés (REQ-002/007)."},
                  open(d + "SOURCE.json", "w"), ensure_ascii=False, indent=1)
    print("ok", len(sfx), "effets, 8 ambiances")

main()
