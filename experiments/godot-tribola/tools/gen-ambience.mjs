// Gera os loops de som ambiente do protótipo Tribola por síntese (sem amostras de terceiros: CC0 original).
// Uso, a partir da raiz do repositório: node experiments/godot-tribola/tools/gen-ambience.mjs
// Saída: experiments/godot-tribola/assets/audio/*.wav (mono, 22 050 Hz, 16 bits, com ponto de loop 'smpl').
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const RATE = 22050;
const OUT = path.join(path.dirname(fileURLToPath(import.meta.url)), '..', 'assets', 'audio');

/** Gerador pseudo-aleatório determinista (mulberry32): o mesmo ficheiro em cada execução. */
function rng(seed) {
  let a = seed >>> 0;
  return () => {
    a = (a + 0x6d2b79f5) >>> 0;
    let t = a;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

/** Filtro biquadrático (RBJ) passa-banda ou passa-baixo. */
function biquad(type, freq, q) {
  const w = 2 * Math.PI * freq / RATE, cos = Math.cos(w), alpha = Math.sin(w) / (2 * q);
  let b0, b1, b2;
  if (type === 'bp') { b0 = alpha; b1 = 0; b2 = -alpha; }
  else { b0 = (1 - cos) / 2; b1 = 1 - cos; b2 = (1 - cos) / 2; }
  const a0 = 1 + alpha, a1 = -2 * cos, a2 = 1 - alpha;
  let x1 = 0, x2 = 0, y1 = 0, y2 = 0;
  return x => {
    const y = (b0 * x + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2) / a0;
    x2 = x1; x1 = x; y2 = y1; y1 = y;
    return y;
  };
}

/** Faz o fim do sinal desaguar no início (cross-fade), para o loop não estalar. */
function seamless(buf, fade) {
  const n = buf.length - fade, out = new Float32Array(n);
  for (let i = 0; i < n; i++) out[i] = buf[i];
  for (let i = 0; i < fade; i++) {
    const t = i / fade;
    out[i] = buf[n + i] * (1 - t) + buf[i] * t;
  }
  return out;
}

function normalise(buf, peak) {
  let m = 0;
  for (const v of buf) m = Math.max(m, Math.abs(v));
  const k = m ? peak / m : 1;
  for (let i = 0; i < buf.length; i++) buf[i] *= k;
  return buf;
}

function writeWav(name, data) {
  const n = data.length, bytes = n * 2;
  const smpl = Buffer.alloc(8 + 36 + 24);
  smpl.write('smpl', 0); smpl.writeUInt32LE(36 + 24, 4);
  smpl.writeUInt32LE(Math.round(1e9 / RATE), 8 + 8);   // sample period (ns)
  smpl.writeUInt32LE(60, 8 + 12);                       // MIDI unity note
  smpl.writeUInt32LE(1, 8 + 28);                        // one loop
  smpl.writeUInt32LE(0, 8 + 36 + 4);                    // loop type: forward
  smpl.writeUInt32LE(0, 8 + 36 + 8);                    // start
  smpl.writeUInt32LE(n - 1, 8 + 36 + 12);               // end
  const head = Buffer.alloc(44);
  head.write('RIFF', 0); head.writeUInt32LE(36 + bytes + smpl.length, 4); head.write('WAVE', 8);
  head.write('fmt ', 12); head.writeUInt32LE(16, 16); head.writeUInt16LE(1, 20); head.writeUInt16LE(1, 22);
  head.writeUInt32LE(RATE, 24); head.writeUInt32LE(RATE * 2, 28); head.writeUInt16LE(2, 32); head.writeUInt16LE(16, 34);
  head.write('data', 36); head.writeUInt32LE(bytes, 40);
  const pcm = Buffer.alloc(bytes);
  for (let i = 0; i < n; i++) pcm.writeInt16LE(Math.max(-32767, Math.min(32767, Math.round(data[i] * 32767))), i * 2);
  fs.writeFileSync(path.join(OUT, name), Buffer.concat([head, pcm, smpl]));
  console.log(name, (n / RATE).toFixed(1) + ' s');
}

/** Vento nas copas: ruído castanho grave com rajadas lentas, mais um sopro agudo de folhas que segue as rajadas. */
function wind() {
  const r = rng(11), secs = 26, fade = RATE * 2, n = secs * RATE + fade, out = new Float32Array(n);
  const low = biquad('lp', 420, 0.7), leaves = biquad('bp', 2600, 0.6);
  let brown = 0;
  for (let i = 0; i < n; i++) {
    const t = i / RATE;
    const gust = 0.55 + 0.25 * Math.sin(t * 0.37 + 1.1) + 0.15 * Math.sin(t * 0.93) + 0.08 * Math.sin(t * 2.3 + 0.4);
    brown = (brown + (r() * 2 - 1) * 0.02) * 0.998;
    out[i] = low(brown) * 6 * gust + leaves(r() * 2 - 1) * 0.10 * gust * gust;
  }
  return normalise(seamless(out, fade), 0.6);
}

/** Ribeiro: um leito de ruído em duas bandas e centenas de borbulhas curtas (senos com glissando e decaimento). */
function stream() {
  const r = rng(23), secs = 14, fade = RATE, n = secs * RATE + fade, out = new Float32Array(n);
  const bedA = biquad('bp', 700, 0.5), bedB = biquad('bp', 1900, 0.7);
  for (let i = 0; i < n; i++) {
    const t = i / RATE, wob = 0.8 + 0.2 * Math.sin(t * 3.1) * Math.sin(t * 0.7);
    out[i] = (bedA(r() * 2 - 1) * 0.5 + bedB(r() * 2 - 1) * 0.35) * wob;
  }
  for (let k = 0; k < secs * 55; k++) {
    const start = Math.floor(r() * (n - RATE * 0.1)), f0 = 500 + r() * 1300, rise = 1 + r() * 0.8;
    const dur = Math.floor(RATE * (0.012 + r() * 0.035)), amp = 0.05 + r() * 0.12;
    let ph = 0;
    for (let j = 0; j < dur; j++) {
      const u = j / dur, f = f0 * (1 + (rise - 1) * u);
      ph += 2 * Math.PI * f / RATE;
      out[start + j] += Math.sin(ph) * amp * Math.sin(Math.PI * u) * (1 - u);
    }
  }
  return normalise(seamless(out, fade), 0.55);
}

/** Pássaros: frases curtas e espaçadas de notas em FM com glissando, de duas «espécies», com silêncio entre elas. */
function birds() {
  const r = rng(37), secs = 22, n = secs * RATE, out = new Float32Array(n);
  let t = 0.8;
  while (t < secs - 2) {
    const species = r() < 0.6 ? 0 : 1, notes = species ? 3 + Math.floor(r() * 3) : 5 + Math.floor(r() * 6);
    let s = t;
    for (let k = 0; k < notes; k++) {
      const dur = species ? 0.14 + r() * 0.08 : 0.05 + r() * 0.05, base = species ? 2200 + r() * 600 : 3600 + r() * 1400;
      const glide = species ? -0.3 : (r() < 0.5 ? 0.25 : -0.2), amp = 0.25 + r() * 0.2;
      const i0 = Math.floor(s * RATE), len = Math.floor(dur * RATE);
      let ph = 0, mph = 0;
      for (let j = 0; j < len && i0 + j < n; j++) {
        const u = j / len, f = base * (1 + glide * u);
        mph += 2 * Math.PI * f * 0.5 / RATE;
        ph += 2 * Math.PI * (f + Math.sin(mph) * f * 0.08) / RATE;
        out[i0 + j] += Math.sin(ph) * amp * Math.sin(Math.PI * u) ** 2;
      }
      s += dur + (species ? 0.09 : 0.03) + r() * 0.05;
    }
    t = s + 1.2 + r() * 3.5;
  }
  return normalise(out, 0.5);
}

fs.mkdirSync(OUT, { recursive: true });
writeWav('wind.wav', wind());
writeWav('stream.wav', stream());
writeWav('birds.wav', birds());
