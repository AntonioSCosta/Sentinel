// Efeitos sonoros do protótipo Tribola por síntese determinista (sem amostras de terceiros: CC0 original).
// Uso, na raiz do repositório: node experiments/godot-tribola/tools/gen-sfx.mjs
// Saída: experiments/godot-tribola/assets/audio/sfx/*.wav (mono, 22 050 Hz, 16 bits; os loops levam ponto 'smpl').
import fs from 'node:fs';
import path from 'node:path';

const RATE = 22050;
const OUT = path.join(path.dirname(new URL(import.meta.url).pathname.replace(/^\/([A-Za-z]:)/, '$1')), '..', 'assets', 'audio', 'sfx');

function rng(seed) {
  let a = seed >>> 0;
  return () => { a = (a + 0x6d2b79f5) >>> 0; let t = a; t = Math.imul(t ^ (t >>> 15), t | 1); t ^= t + Math.imul(t ^ (t >>> 7), t | 61); return ((t ^ (t >>> 14)) >>> 0) / 4294967296; };
}
function biquad(type, freq, q) {
  const w = 2 * Math.PI * freq / RATE, cos = Math.cos(w), alpha = Math.sin(w) / (2 * q);
  let b0, b1, b2;
  if (type === 'bp') { b0 = alpha; b1 = 0; b2 = -alpha; } else if (type === 'hp') { b0 = (1 + cos) / 2; b1 = -(1 + cos); b2 = (1 + cos) / 2; } else { b0 = (1 - cos) / 2; b1 = 1 - cos; b2 = (1 - cos) / 2; }
  const a0 = 1 + alpha, a1 = -2 * cos, a2 = 1 - alpha;
  let x1 = 0, x2 = 0, y1 = 0, y2 = 0;
  return x => { const y = (b0 * x + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2) / a0; x2 = x1; x1 = x; y2 = y1; y1 = y; return y; };
}
const buf = secs => new Float32Array(Math.round(secs * RATE));
function normalise(b, peak) { let m = 0; for (const v of b) m = Math.max(m, Math.abs(v)); const k = m ? peak / m : 1; for (let i = 0; i < b.length; i++) b[i] *= k; return b; }
function seamless(b, fade) { const n = b.length - fade, o = new Float32Array(n); for (let i = 0; i < n; i++) o[i] = b[i]; for (let i = 0; i < fade; i++) { const t = i / fade; o[i] = b[n + i] * (1 - t) + b[i] * t; } return o; }
function write(name, data, loop = false) {
  const n = data.length, bytes = n * 2;
  const smpl = loop ? Buffer.alloc(8 + 36 + 24) : Buffer.alloc(0);
  if (loop) { smpl.write('smpl', 0); smpl.writeUInt32LE(60, 4); smpl.writeUInt32LE(Math.round(1e9 / RATE), 16); smpl.writeUInt32LE(60, 20); smpl.writeUInt32LE(1, 36); smpl.writeUInt32LE(n - 1, 56); }
  const h = Buffer.alloc(44);
  h.write('RIFF', 0); h.writeUInt32LE(36 + bytes + smpl.length, 4); h.write('WAVE', 8); h.write('fmt ', 12); h.writeUInt32LE(16, 16); h.writeUInt16LE(1, 20); h.writeUInt16LE(1, 22);
  h.writeUInt32LE(RATE, 24); h.writeUInt32LE(RATE * 2, 28); h.writeUInt16LE(2, 32); h.writeUInt16LE(16, 34); h.write('data', 36); h.writeUInt32LE(bytes, 40);
  const pcm = Buffer.alloc(bytes);
  for (let i = 0; i < n; i++) pcm.writeInt16LE(Math.max(-32767, Math.min(32767, Math.round(data[i] * 32767))), i * 2);
  fs.writeFileSync(path.join(OUT, name), Buffer.concat([h, pcm, smpl]));
  console.log(name, (n / RATE).toFixed(2) + ' s');
}
const env = (t, a, d) => (t < a ? t / a : Math.exp(-(t - a) / d));

/** Voz por formantes (vogal «a»/«o»): trem de impulsos glotais por três ressoadores. */
function voice(out, start, dur, f0, r, formants = [700, 1150, 2500], amp = 0.5, glide = -0.15) {
  const fs_ = formants.map((f, k) => biquad('bp', f * (0.95 + r() * 0.1), 6 + k * 3));
  let ph = 0;
  const i0 = Math.floor(start * RATE), len = Math.floor(dur * RATE);
  for (let j = 0; j < len && i0 + j < out.length; j++) {
    const t = j / RATE, u = j / len, f = f0 * (1 + glide * u) * (1 + 0.015 * Math.sin(t * 34 + r()));
    ph += f / RATE; if (ph >= 1) ph -= 1;
    const src = (ph < 0.08 ? 1 : 0) - 0.08 + (r() * 2 - 1) * 0.08;
    const v = fs_[0](src) * 1.0 + fs_[1](src) * 0.6 + fs_[2](src) * 0.25;
    out[i0 + j] += v * amp * Math.min(1, u * 12) * Math.min(1, (1 - u) * 5);
  }
}

fs.mkdirSync(OUT, { recursive: true });
// passos de uma coluna em marcha, com tinido de metal
{ const r = rng(5), b = buf(4.5), low = biquad('lp', 260, 0.8), grit = biquad('bp', 1800, 0.9);
  for (let s = 0; s < 4.5 * 9; s++) { const t0 = s / 9 + (r() - 0.5) * 0.05, i0 = Math.floor(t0 * RATE);
    for (let j = 0; j < 2600 && i0 + j < b.length; j++) { if (i0 + j < 0) continue; const t = j / RATE; b[i0 + j] += (low(r() * 2 - 1) * 3 + grit(r() * 2 - 1) * 0.3) * env(t, 0.004, 0.035); }
    if (r() < 0.35) { const f = 2400 + r() * 2200, i1 = i0 + 300; for (let j = 0; j < 3000 && i1 + j < b.length; j++) b[i1 + j] += Math.sin(2 * Math.PI * f * j / RATE) * 0.05 * Math.exp(-j / 700); } }
  write('march.wav', normalise(seamless(b, 2205), 0.7), true); }
// carro: chiar de madeira e rodado
{ const r = rng(7), b = buf(3.5), rum = biquad('lp', 120, 0.7);
  let br = 0; for (let i = 0; i < b.length; i++) { br = (br + (r() * 2 - 1) * 0.03) * 0.997; b[i] = rum(br) * 8; }
  for (let k = 0; k < 5; k++) { const i0 = Math.floor((0.2 + k * 0.62 + r() * 0.1) * RATE), f = 380 + r() * 260, len = 0.25 * RATE;
    for (let j = 0; j < len; j++) { const u = j / len; b[i0 + j] += Math.sin(2 * Math.PI * f * (1 + 0.3 * u) * j / RATE + Math.sin(j * 0.03) * 2) * 0.18 * Math.sin(Math.PI * u); } }
  write('cart.wav', normalise(seamless(b, 2205), 0.6), true); }
// cornetas: romana (bronze, aguda) e lusitana (chifre, grave e nasal)
for (const [name, f0, bright, dur] of [['horn_roman.wav', 233, 3200, 2.4], ['signal.wav', 146, 1500, 2.0]]) {
  const b = buf(dur + 0.4), lp = biquad('lp', bright, 0.9), nas = biquad('bp', 900, 2);
  let ph = 0;
  for (let i = 0; i < b.length; i++) { const t = i / RATE, a = t < 0.15 ? t / 0.15 : t < dur - 0.3 ? 1 : Math.max(0, (dur - t) / 0.3);
    const f = f0 * (t < 0.12 ? 0.94 + t * 0.5 : 1) * (1 + 0.006 * Math.sin(t * 31)); ph += f / RATE; ph -= Math.floor(ph);
    const saw = ph * 2 - 1, x = lp(saw) * (0.6 + 0.4 * a); b[i] = (x + nas(saw) * (name === 'signal.wav' ? 0.6 : 0.2)) * a; }
  write(name, normalise(b, 0.8)); }
// choques de espada e escudo
for (let k = 0; k < 3; k++) { const r = rng(11 + k), b = buf(0.6), parts = [1180, 2730, 4120, 5890, 7400].map(f => f * (0.9 + r() * 0.2));
  const click = biquad('hp', 2500, 0.7);
  for (let i = 0; i < b.length; i++) { const t = i / RATE; let v = 0; parts.forEach((f, j) => { v += Math.sin(2 * Math.PI * f * t) * Math.exp(-t * (8 + j * 6)) / (j + 1); });
    b[i] = v * 0.7 + click(r() * 2 - 1) * Math.exp(-t * 90) * 0.8; }
  write(`clash${k + 1}.wav`, normalise(b, 0.75)); }
// pancada surda (escudo, corpo) e queda
{ const r = rng(19), b = buf(0.35), lp = biquad('lp', 400, 0.7);
  for (let i = 0; i < b.length; i++) { const t = i / RATE; b[i] = (Math.sin(2 * Math.PI * 85 * t) * 0.8 + lp(r() * 2 - 1) * 1.5) * Math.exp(-t * 18); }
  write('thud.wav', normalise(b, 0.8)); }
{ const r = rng(23), b = buf(0.9); voice(b, 0.0, 0.32, 150, r, [500, 900, 2300], 0.6, -0.3);
  const lp = biquad('lp', 300, 0.7); for (let i = Math.floor(0.3 * RATE); i < b.length; i++) { const t = i / RATE - 0.3; b[i] += lp(r() * 2 - 1) * 2.2 * Math.exp(-t * 12); }
  write('death.wav', normalise(b, 0.7)); }
// grito de guerra (várias vozes desafinadas)
{ const r = rng(29), b = buf(1.6);
  for (let v = 0; v < 7; v++) voice(b, r() * 0.15, 1.1 + r() * 0.3, 140 + r() * 70, r, [720, 1180, 2550], 0.35, 0.05 - r() * 0.2);
  write('shout.wav', normalise(b, 0.75)); }
// funda: silvo e pedra a bater
{ const r = rng(31), b = buf(0.45);
  for (let i = 0; i < b.length; i++) { const t = i / RATE, f = biquad('bp', 900 + 2600 * (t / 0.45), 1.5); b[i] = f(r() * 2 - 1) * Math.sin(Math.PI * Math.min(1, t / 0.45)) * 1.2; }
  write('sling.wav', normalise(b, 0.6)); }
{ const r = rng(37), b = buf(0.25), bp = biquad('bp', 1400, 1.2);
  for (let i = 0; i < b.length; i++) { const t = i / RATE; b[i] = (bp(r() * 2 - 1) * 2 + Math.sin(2 * Math.PI * 160 * t)) * Math.exp(-t * 30); }
  write('stone_hit.wav', normalise(b, 0.7)); }
// pedra a rolar (loop) e impacto
{ const r = rng(41), b = buf(2.5), lp = biquad('lp', 160, 0.7), cr = biquad('bp', 700, 1.0); let br = 0;
  for (let i = 0; i < b.length; i++) { br = (br + (r() * 2 - 1) * 0.04) * 0.996; b[i] = lp(br) * 9 + (r() < 0.002 ? 1 : 0) * 0; }
  for (let k = 0; k < 60; k++) { const i0 = Math.floor(r() * (b.length - 900)); for (let j = 0; j < 900; j++) b[i0 + j] += cr(r() * 2 - 1) * 0.6 * Math.exp(-j / 160); }
  write('boulder_roll.wav', normalise(seamless(b, 2205), 0.8), true); }
{ const r = rng(43), b = buf(1.2), lp = biquad('lp', 220, 0.6), crk = biquad('bp', 1100, 0.8);
  for (let i = 0; i < b.length; i++) { const t = i / RATE; b[i] = (Math.sin(2 * Math.PI * (55 - 15 * t) * t) * 1.0 + lp(r() * 2 - 1) * 3) * Math.exp(-t * 4.5) + crk(r() * 2 - 1) * Math.exp(-t * 25) * 0.8; }
  write('boulder_impact.wav', normalise(b, 0.9)); }
// alavanca: madeira a ranger sob esforço, e um gemido
{ const r = rng(47), b = buf(1.3);
  for (let k = 0; k < 4; k++) { const i0 = Math.floor((0.05 + k * 0.28) * RATE), f = 210 + r() * 120, len = Math.floor(0.22 * RATE);
    for (let j = 0; j < len; j++) { const u = j / len; b[i0 + j] += Math.sin(2 * Math.PI * f * (1 + 0.5 * u) * j / RATE + 3 * Math.sin(j * 0.05)) * 0.3 * Math.sin(Math.PI * u); } }
  voice(b, 0.5, 0.6, 120, r, [600, 1000, 2400], 0.35, 0.1);
  write('lever.wav', normalise(b, 0.7)); }
