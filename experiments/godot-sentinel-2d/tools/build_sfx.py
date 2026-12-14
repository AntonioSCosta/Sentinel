"""
Generates crisp retro-historical procedural WAV SFX for SENTINEL 2D V2.
Covers tactile combat impact (shield blocks, flank cleaves, kills, routs, rallies,
disengage bursts, trap snaps, order completion, prisoner rescue).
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
    # Crisp war-drum tap + snap
    n = int(SR * 0.14)
    out = []
    for i in range(n):
        t = i / SR
        env = math.exp(-t * 24.0)
        freq = 210.0 + 120.0 * math.exp(-t * 42.0)
        out.append((math.sin(2 * math.pi * freq * t) * 0.65 + math.sin(2 * math.pi * freq * 1.5 * t) * 0.25) * env * 0.55)
    save_wav("order.wav", out)


def gen_order_done():
    # Subtle affirmative bronze double-tap when a squad completes an order/formation
    n = int(SR * 0.20)
    out = []
    for i in range(n):
        t = i / SR
        if t < 0.08:
            env = math.exp(-t * 32.0)
            f = 440.0
        else:
            env = math.exp(-(t - 0.08) * 20.0)
            f = 587.33
        out.append((math.sin(2 * math.pi * f * t) * 0.6 + math.sin(2 * math.pi * f * 2 * t) * 0.18) * env * 0.36)
    save_wav("order_done.wav", out)


def gen_horn():
    # Deep Lusitanian carnyx / ambush war horn
    n = int(SR * 0.95)
    out = []
    for i in range(n):
        t = i / SR
        env = min(1.0, t / 0.07) * math.exp(-max(0.0, t - 0.56) * 4.5)
        f = 172.0 + 12.0 * math.sin(t * 7.5) + (32.0 if t > 0.22 else 0.0) * min(1.0, max(0.0, (t - 0.22) * 8.0))
        v = (math.sin(2 * math.pi * f * t) * 0.52 + math.sin(2 * math.pi * f * 2 * t) * 0.32 + math.sin(2 * math.pi * f * 3 * t) * 0.16)
        out.append(v * env * 0.56)
    save_wav("horn.wav", out)


def gen_rally():
    # Heroic ascending carnyx & drum swell for Viriato's Rally
    n = int(SR * 0.72)
    out = []
    for i in range(n):
        t = i / SR
        env = min(1.0, t / 0.05) * math.exp(-max(0.0, t - 0.42) * 5.0)
        f = 220.0 if t < 0.20 else (277.18 if t < 0.40 else 329.63)
        drum = math.sin(2 * math.pi * (95.0 * math.exp(-t * 14.0)) * t) * math.exp(-t * 12.0) * 0.5
        horn = (math.sin(2 * math.pi * f * t) * 0.55 + math.sin(2 * math.pi * f * 2 * t) * 0.25) * env * 0.48
        out.append(drum + horn)
    save_wav("rally.wav", out)


def gen_clash():
    # Steel-on-steel blade strike
    rng = random.Random(42)
    n = int(SR * 0.16)
    out = []
    for i in range(n):
        t = i / SR
        env = math.exp(-t * 28.0)
        ring = math.sin(2 * math.pi * 1420 * t) * 0.35 + math.sin(2 * math.pi * 2340 * t) * 0.25
        noise = (rng.random() * 2 - 1) * 0.48
        out.append((ring + noise) * env * 0.45)
    save_wav("clash.wav", out)


def gen_shield_block():
    # Heavy metallic iron-rimmed wooden scutum clang + dull impact thud
    rng = random.Random(101)
    n = int(SR * 0.22)
    out = []
    for i in range(n):
        t = i / SR
        thud = math.sin(2 * math.pi * (145.0 * math.exp(-t * 22.0)) * t) * math.exp(-t * 26.0) * 0.65
        clang = (math.sin(2 * math.pi * 880 * t) * 0.30 + math.sin(2 * math.pi * 1318 * t) * 0.22) * math.exp(-t * 18.0)
        grit = (rng.random() * 2 - 1) * math.exp(-t * 45.0) * 0.35
        out.append((thud + clang + grit) * 0.62)
    save_wav("shield_block.wav", out)


def gen_crit_cleave():
    # Visceral flank/ambush heavy cleave: low punch + sharp blade bite
    rng = random.Random(77)
    n = int(SR * 0.24)
    out = []
    for i in range(n):
        t = i / SR
        punch = math.sin(2 * math.pi * (115.0 * math.exp(-t * 16.0)) * t) * math.exp(-t * 16.0) * 0.80
        bite = (rng.random() * 2 - 1) * math.exp(-t * 24.0) * 0.55
        steel = math.sin(2 * math.pi * 1860 * t) * math.exp(-t * 32.0) * 0.28
        out.append((punch + bite + steel) * 0.68)
    save_wav("crit_cleave.wav", out)


def gen_kill_drop():
    # Low armor rattle & thud when a soldier drops
    rng = random.Random(99)
    n = int(SR * 0.26)
    out = []
    for i in range(n):
        t = i / SR
        thud = math.sin(2 * math.pi * (82.0 * math.exp(-t * 12.0)) * t) * math.exp(-t * 15.0) * 0.7
        rattle = (rng.random() * 2 - 1) * math.exp(-abs(t - 0.08) * 35.0) * 0.35
        out.append((thud + rattle) * 0.52)
    save_wav("kill_drop.wav", out)


def gen_rout():
    # Dissonant falling brass terror signal when an enemy section breaks!
    n = int(SR * 0.62)
    out = []
    for i in range(n):
        t = i / SR
        env = min(1.0, t / 0.04) * math.exp(-max(0.0, t - 0.25) * 5.2)
        f = 310.0 - 135.0 * (t / 0.62)
        v = math.sin(2 * math.pi * f * t) * 0.5 + math.sin(2 * math.pi * (f * 1.414) * t) * 0.28
        out.append(v * env * 0.48)
    save_wav("rout.wav", out)


def gen_disengage():
    # Fast smoke/dust whoosh + sharp tap for breaking melee lock
    rng = random.Random(19)
    n = int(SR * 0.25)
    out = []
    for i in range(n):
        t = i / SR
        env = math.sin(math.pi * (t / 0.25)) * math.exp(-t * 4.0)
        whoosh = (rng.random() * 2 - 1) * 0.45
        snap = math.sin(2 * math.pi * (380.0 - 180.0 * t) * t) * math.exp(-t * 28.0) * 0.45
        out.append((whoosh * env + snap) * 0.52)
    save_wav("disengage.wav", out)


def gen_trap_snap():
    # Heavy felled timber crash / barricade impact
    rng = random.Random(55)
    n = int(SR * 0.36)
    out = []
    for i in range(n):
        t = i / SR
        boom = math.sin(2 * math.pi * (92.0 * math.exp(-t * 10.0)) * t) * math.exp(-t * 11.0) * 0.78
        crack = (rng.random() * 2 - 1) * math.exp(-t * 18.0) * 0.60
        out.append((boom + crack) * 0.62)
    save_wav("trap_snap.wav", out)


def gen_free_prisoner():
    # Metallic chain snap + bright triumphant triad
    n = int(SR * 0.42)
    out = []
    for i in range(n):
        t = i / SR
        f = 392.0 if t < 0.12 else (493.88 if t < 0.24 else 587.33)
        lt = t if t < 0.12 else (t - 0.12 if t < 0.24 else t - 0.24)
        env = math.exp(-lt * 13.0)
        out.append((math.sin(2 * math.pi * f * t) * 0.62 + math.sin(2 * math.pi * f * 2 * t) * 0.20) * env * 0.48)
    save_wav("free_prisoner.wav", out)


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
    gen_order_done()
    gen_horn()
    gen_rally()
    gen_clash()
    gen_shield_block()
    gen_crit_cleave()
    gen_kill_drop()
    gen_rout()
    gen_disengage()
    gen_trap_snap()
    gen_free_prisoner()
    gen_sling()
    gen_loot()
    gen_invalid()
    print("V2 combat SFX generated in", OUT)


if __name__ == "__main__":
    main()
