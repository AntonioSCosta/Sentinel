"""
Generates crisp retro-historical procedural WAV SFX for SENTINEL: EAGLES' ROAD (2D).
"""
import math
import struct
import wave
from pathlib import Path
import random

OUT = Path(__file__).resolve().parent.parent / "assets" / "audio"
OUT.mkdir(parents=True, exist_ok=True)
SR = 22050


def save_wav(name: str, samples: list[float]):
    path = OUT / name
    with wave.open(str(path), "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(SR)
        frames = bytearray()
        for s in samples:
            v = max(-1.0, min(1.0, s))
            frames += struct.pack("<h", int(v * 30000))
        wf.writeframes(bytes(frames))


def gen_order():
    # Warm wooden drum / horn tap confirmation
    n = int(SR * 0.14)
    out = []
    for i in range(n):
        t = i / SR
        env = math.exp(-t * 24.0)
        freq = 220.0 + 110.0 * math.exp(-t * 40.0)
        out.append((math.sin(2 * math.pi * freq * t) * 0.6 + math.sin(2 * math.pi * freq * 1.5 * t) * 0.25) * env * 0.5)
    save_wav("order.wav", out)


def gen_horn():
    # Deep Lusitanian carnyx / war horn signal
    n = int(SR * 0.95)
    out = []
    for i in range(n):
        t = i / SR
        env = min(1.0, t / 0.08) * math.exp(-max(0.0, t - 0.55) * 4.5)
        f = 178.0 + 14.0 * math.sin(t * 7.0) + (28.0 if t > 0.22 else 0.0) * min(1.0, max(0.0, (t - 0.22) * 8.0))
        v = (math.sin(2 * math.pi * f * t) * 0.55 + math.sin(2 * math.pi * f * 2 * t) * 0.30 + math.sin(2 * math.pi * f * 3 * t) * 0.15)
        out.append(v * env * 0.52)
    save_wav("horn.wav", out)


def gen_clash():
    # Metallic sword/shield clash
    rng = random.Random(42)
    n = int(SR * 0.18)
    out = []
    for i in range(n):
        t = i / SR
        env = math.exp(-t * 26.0)
        ring = math.sin(2 * math.pi * 1380 * t) * 0.35 + math.sin(2 * math.pi * 2240 * t) * 0.25
        noise = (rng.random() * 2 - 1) * 0.5
        out.append((ring + noise) * env * 0.45)
    save_wav("clash.wav", out)


def gen_sling():
    rng = random.Random(7)
    n = int(SR * 0.16)
    out = []
    for i in range(n):
        t = i / SR
        env = math.sin(math.pi * (t / 0.16))
        f = 620.0 + 480.0 * (t / 0.16)
        out.append((math.sin(2 * math.pi * f * t) * 0.3 + (rng.random() * 2 - 1) * 0.25) * env * 0.35)
    save_wav("sling.wav", out)


def gen_loot():
    # Warm two-note bronze chime for captured provisions
    n = int(SR * 0.28)
    out = []
    for i in range(n):
        t = i / SR
        f = 392.0 if t < 0.11 else 523.25
        env = math.exp(-(t if t < 0.11 else t - 0.11) * 14.0)
        out.append((math.sin(2 * math.pi * f * t) * 0.65 + math.sin(2 * math.pi * f * 2 * t) * 0.2) * env * 0.45)
    save_wav("loot.wav", out)


def gen_invalid():
    n = int(SR * 0.12)
    out = []
    for i in range(n):
        t = i / SR
        env = math.exp(-t * 25.0)
        out.append(math.sin(2 * math.pi * 130.0 * t) * env * 0.45)
    save_wav("invalid.wav", out)


def main():
    gen_order()
    gen_horn()
    gen_clash()
    gen_sling()
    gen_loot()
    gen_invalid()
    print("SFX generated in", OUT)


if __name__ == "__main__":
    main()
