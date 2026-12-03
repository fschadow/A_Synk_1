"""Erzeugt die Soundeffekte von AsynkRPG (synthetisch, ohne fremde Dateien).

Aufruf:  py tools/gen_sounds.py (aus asynk-rpg/)
Schreibt WAV-Dateien (22050 Hz, mono, 16 Bit) nach asynk-rpg/assets/sounds/.
Feste Zufallsquelle, damit die Dateien bei jedem Lauf gleich sind.
"""
import math
import os
import random
import struct
import wave

RATE = 22050
OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "sounds")
rng = random.Random(1234)


def write(name, samples):
    os.makedirs(OUT, exist_ok=True)
    peak = max(1e-6, max(abs(s) for s in samples))
    scale = 0.9 / peak if peak > 0.9 else 1.0
    path = os.path.join(OUT, name + ".wav")
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(b"".join(
            struct.pack("<h", int(max(-1.0, min(1.0, s * scale)) * 32767)) for s in samples))
    print("geschrieben:", path)


def n(seconds):
    return int(RATE * seconds)


def env(i, total, attack=0.005, curve=4.0):
    """Hüllkurve: kurzer Anstieg, exponentielles Abklingen."""
    t = i / RATE
    a = min(1.0, t / attack) if attack > 0 else 1.0
    return a * math.exp(-curve * i / total)


def lowpass(samples, alpha):
    out, y = [], 0.0
    for s in samples:
        y += alpha * (s - y)
        out.append(y)
    return out


def noise(count):
    return [rng.uniform(-1.0, 1.0) for _ in range(count)]


def tone(freq_start, freq_end, count, wave_fn=math.sin):
    out, phase = [], 0.0
    for i in range(count):
        f = freq_start + (freq_end - freq_start) * i / count
        phase += 2 * math.pi * f / RATE
        out.append(wave_fn(phase))
    return out


def mix(*parts):
    length = max(len(p) for p, _ in parts)
    out = [0.0] * length
    for p, gain in parts:
        for i, s in enumerate(p):
            out[i] += s * gain
    return out


def shaped(samples, attack=0.003, curve=5.0):
    total = len(samples)
    return [s * env(i, total, attack, curve) for i, s in enumerate(samples)]


# --- "Du bist dran": heller Zwei-Ton-Pling (Glocke: Grundton + Obertoene) ---
def bell(freq, seconds, curve=5.0):
    c = n(seconds)
    return shaped(mix((tone(freq, freq, c), 1.0), (tone(freq * 2.0, freq * 2.0, c), 0.35),
                      (tone(freq * 3.01, freq * 3.01, c), 0.12)), attack=0.002, curve=curve)

first = bell(880.0, 0.35)
second = bell(1318.5, 0.6)
gap = [0.0] * n(0.11)
write("turn_ping", mix((first, 0.6), (gap + second, 0.6)))

# --- Besonderer Fund (Seltenes/Erz/Kraeuter): kurzes aufsteigendes Glitzern ---
parts = []
for k, f in enumerate([1046.5, 1318.5, 1568.0, 2093.0]):
    parts.append(([0.0] * n(0.06 * k) + bell(f, 0.3, curve=7.0), 0.4))
write("find_special", mix(*parts))
