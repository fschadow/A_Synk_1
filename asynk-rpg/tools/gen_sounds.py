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


# ======================================================================
# Spiel-Effekte (44.1 kHz). Ab hier wird RATE umgestellt; die Helfer lesen RATE zur Laufzeit.
# ======================================================================
RATE = 44100
rng = random.Random(4321)


def write_norm(name, samples, peak=0.5, fade=0.004):
    """Auf feste Spitze normieren (leise genug fuer haeufige Wiederholung), kurzes Ausblenden."""
    f = max(1, n(fade))
    samples = list(samples)
    for i in range(min(f, len(samples))):
        samples[-1 - i] *= i / f
    p = max(1e-6, max(abs(s) for s in samples))
    write(name, [s * peak / p for s in samples])


def hp(samples, alpha):
    return [s - l for s, l in zip(samples, lowpass(samples, alpha))]


def burst(seconds, curve, attack=0.002):
    return shaped(noise(n(seconds)), attack=attack, curve=curve)


def bell2(freq, seconds, curve=6.0):
    c = n(seconds)
    return shaped(mix((tone(freq, freq, c), 1.0), (tone(freq * 2.0, freq * 2.0, c), 0.3),
                      (tone(freq * 3.01, freq * 3.01, c), 0.1)), attack=0.002, curve=curve)


def at(delay, samples):
    return [0.0] * n(delay) + samples


# step: weicher dumpfer Tritt + leises Gras-Rauschen
c = n(0.12)
write_norm("step", mix((shaped(tone(110, 60, c), 0.002, 7.0), 1.0),
                       (shaped(lowpass(noise(c), 0.25), 0.003, 6.0), 0.9)), peak=0.35)

# collect: Rascheln (mehrere kurze, gefilterte Rauschstoesse)
parts = []
for k, d in enumerate([0.0, 0.07, 0.15, 0.21]):
    parts.append((at(d, hp(lowpass(burst(0.07, 5.0, 0.004), 0.5), 0.3)), 0.8 - 0.1 * k))
write_norm("collect", mix(*parts), peak=0.4)

# chop: dumpfer Holzschlag
c = n(0.3)
write_norm("chop", mix((shaped(tone(160, 70, c), 0.001, 9.0), 1.0),
                       (shaped(lowpass(noise(c), 0.12), 0.001, 14.0), 0.8),
                       (at(0.0, shaped(tone(420, 300, n(0.08)), 0.001, 12.0)), 0.3)), peak=0.5)

# mine: heller Klick auf Stein + kurzes metallisches Klingeln
c = n(0.3)
write_norm("mine", mix((shaped(hp(noise(n(0.03)), 0.3), 0.0005, 6.0), 0.6),
                       (shaped(tone(1900, 1850, c), 0.0005, 14.0), 0.5),
                       (shaped(tone(2850, 2800, c), 0.0005, 18.0), 0.25),
                       (shaped(tone(300, 200, n(0.06)), 0.001, 10.0), 0.4)), peak=0.4)

# fish: kleines Platschen (Blubb nach oben + Rauschen)
c = n(0.4)
blub = shaped(tone(300, 900, n(0.12)), 0.003, 5.0)
blub2 = shaped(tone(450, 1100, n(0.1)), 0.003, 5.0)
write_norm("fish", mix((shaped(lowpass(noise(c), 0.3), 0.003, 7.0), 0.5),
                       (blub, 0.8), (at(0.09, blub2), 0.5)), peak=0.4)

# click: sehr kurzer weicher Holzklick
c = n(0.05)
write_norm("click", mix((shaped(tone(900, 600, c), 0.0005, 12.0), 1.0),
                        (shaped(lowpass(noise(c), 0.3), 0.0005, 15.0), 0.4)), peak=0.3)

# error: zwei kurze absteigende tiefe Toene
def low(f, s):
    c = n(s)
    return shaped(mix((tone(f, f * 0.95, c), 1.0), (tone(f * 2, f * 1.9, c, lambda x: 0.5 * math.sin(x)), 0.2)),
                  0.004, 6.0)
write_norm("error", mix((low(220, 0.12), 1.0), (at(0.12, low(165, 0.13)), 1.0)), peak=0.4)

# village: freundliches 3-Ton-Glockenspiel aufsteigend (C5, E5, G5)
write_norm("village", mix((bell2(523.25, 0.4), 0.8), (at(0.15, bell2(659.25, 0.4)), 0.8),
                          (at(0.3, bell2(783.99, 0.3)), 0.9)), peak=0.4)

# coins: mehrere helle, kurze Metall-Klingeln
parts = []
for d, f in [(0.0, 2637), (0.06, 3136), (0.11, 2349), (0.18, 3520), (0.24, 2794)]:
    parts.append((at(d, mix((shaped(tone(f, f, n(0.14)), 0.0005, 12.0), 1.0),
                            (shaped(tone(f * 1.5, f * 1.5, n(0.14)), 0.0005, 14.0), 0.3))), 0.7))
write_norm("coins", mix(*parts), peak=0.35)

# menu_open: sanftes Papier-/Pergament-Wischen (gefiltertes Rauschen mit weicher Huellkurve)
c = n(0.2)
sw = hp(lowpass(noise(c), 0.35), 0.1)
write_norm("menu_open", [s * math.sin(math.pi * i / c) ** 1.5 for i, s in enumerate(sw)], peak=0.25)
