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
