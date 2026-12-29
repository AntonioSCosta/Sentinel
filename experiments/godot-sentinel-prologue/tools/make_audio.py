"""Makes the original sounds of the prologue: wind, rain, fire, stream (loops) and the alarm horn. Fixed seed, numpy only."""
import wave, numpy as np
R = 22050; rng = np.random.default_rng(150)

def band(n, lo, hi, tilt=0.0):
    """Noise between two frequencies, made whole in the spectrum, so that its end meets its beginning."""
    f = np.fft.rfftfreq(n, 1 / R); a = np.zeros(len(f)); m = (f > lo) & (f < hi); a[m] = f[m] ** tilt
    x = np.fft.irfft(a * np.exp(2j * np.pi * rng.random(len(f))), n)
    return x / np.abs(x).max()

def save(name, x, peak):
    x = (x / np.abs(x).max() * peak * 32767).astype("<i2")
    with wave.open(f"assets/{name}.wav", "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(R); w.writeframes(x.tobytes())

n = R * 8; t = np.arange(n) / n * 2 * np.pi
swell = lambda *k: 0.6 + sum(0.4 / len(k) * np.sin(i * t + i * i) for i in k)
save("wind", band(n, 60, 700, -0.9) * swell(1, 2, 5), 0.6)
save("rain", band(n, 500, 9000, -0.35) * (0.9 + 0.1 * swell(1, 3)) + 0.25 * band(n, 90, 400, -0.5), 0.5)
save("stream", band(n, 250, 2600, -0.6) * swell(7, 11, 17) + 0.5 * band(n, 900, 1800) * swell(23, 31), 0.45)
fire = 0.5 * band(n, 50, 500, -0.8) * swell(3, 7, 13)
for at in rng.integers(0, n, 90):
    k = int(rng.integers(60, 420)); click = rng.normal(size=k) * np.exp(-np.arange(k) / (k / 6)) * rng.uniform(0.1, 0.8)
    fire[(at + np.arange(k)) % n] += click
save("fire", fire, 0.6)
m = int(R * 3.2); s = np.arange(m) / R; f = 98 + 5 * np.clip(s / 0.5, 0, 1); ph = 2 * np.pi * np.cumsum(f) / R
horn = sum(np.sin(k * ph) / k ** 1.3 for k in range(1, 9)) * np.clip(s / 0.25, 0, 1) * np.clip((3.2 - s) / 1.4, 0, 1)
save("alarm", horn + 0.04 * rng.normal(size=m) * np.clip((3.2 - s) / 3.2, 0, 1), 0.6)

# ---- R8-A.2: people, night, storm and fear
def tone_noise(n, centre, width):
    f = np.fft.rfftfreq(n, 1 / R); a = np.exp(-0.5 * ((f - centre) / width) ** 2)
    x = np.fft.irfft(a * np.exp(2j * np.pi * rng.random(len(f))), n); return x / np.abs(x).max()

# voices a little way off: many short vowels, each two formants over a breath of noise, wrapped round the loop's end
crowd = 0.10 * band(n, 180, 1400, -0.6)
for at in rng.integers(0, n, 210):
    k = int(rng.integers(R // 9, R // 3)); s = np.arange(k) / R; f0 = rng.choice([105, 120, 135, 190, 215, 240]) * rng.uniform(0.92, 1.1)
    ph = 2 * np.pi * np.cumsum(f0 * (1 + rng.uniform(-0.12, 0.12) * s / s[-1])) / R
    f1, f2 = [(700, 1150), (450, 1900), (320, 2200), (480, 850), (350, 700)][rng.integers(5)]
    v = sum(np.sin(h * ph) / h * (np.exp(-((h * f0 - f1) / 140) ** 2) + 0.5 * np.exp(-((h * f0 - f2) / 220) ** 2) + 0.03) for h in range(1, 14))
    crowd[(at + np.arange(k)) % n] += v * np.hanning(k) * rng.uniform(0.05, 0.4)
save("crowd", crowd, 0.5)

crick = 0.02 * band(n, 2000, 6000)
for base, every, f in [(0.0, 0.82, 4300), (0.31, 1.0, 3900), (0.5, 1.33333, 4700)]:
    for j in range(int(round(8 / every))):
        for q in range(4):
            k = int(R * 0.028); at = int((base + j * every + q * 0.045) * R); s = np.arange(k) / R
            crick[(at + np.arange(k)) % n] += np.sin(2 * np.pi * f * s) * np.hanning(k) * (0.5 if f != 4300 else 0.8)
save("crickets", crick, 0.35)

# dread: a low open fifth that beats against itself, and a slow skin drum, twelve to the loop
s = np.arange(n) / R
dread = sum(a * np.sin(2 * np.pi * round(f * 8) / 8 * s) for f, a in [(55, 1), (55.5, 0.8), (82.5, 0.5), (110.25, 0.25)]) * (0.8 + 0.2 * np.sin(t))
for j in range(12):
    k = int(R * 0.45); u = np.arange(k) / R; at = int(j * n / 12)
    hit = np.sin(2 * np.pi * (62 * u + 9 * (1 - np.exp(-u * 30)) / 3)) * np.exp(-u * 11) + 0.25 * rng.normal(size=k) * np.exp(-u * 90)
    dread[(at + np.arange(k)) % n] += hit * (2.6 if j % 2 == 0 else 1.5)
save("dread", dread, 0.6)

def once(name, secs, x, peak): save(name, x[: int(R * secs)], peak)
k = int(R * 0.11); u = np.arange(k) / R
once("step", 0.11, band(k, 250, 3000, -0.7) * np.exp(-u * 45) * np.clip(u / 0.004, 0, 1), 0.5)
k = int(R * 0.3); u = np.arange(k) / R
once("thud", 0.3, np.sin(2 * np.pi * (75 * u + 2.2 * (1 - np.exp(-u * 40)))) * np.exp(-u * 16) + 0.35 * band(k, 100, 1200, -0.6) * np.exp(-u * 40), 0.7)
k = int(R * 4.5); u = np.arange(k) / R
roll = band(k, 25, 420, -0.9) * np.clip(u / 0.05, 0, 1) * (np.exp(-u * 0.9) * (0.55 + 0.45 * np.abs(np.interp(u, np.linspace(0, 4.5, 24), rng.uniform(-1, 1, 24))))) * np.clip((4.5 - u) / 1.0, 0, 1)
once("thunder", 4.5, roll, 0.75)
