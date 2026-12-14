// Standalone companion to O Vau. Each row has four independent variations.
// Ground details only. Shapes are authored in logical pixels at the gameplay scale.
const { PNG } = require("pngjs");
const fs = require("node:fs");
const path = require("node:path");
let seed = 147;
const rand = () =>
  (seed = (Math.imul(seed, 1664525) + 1013904223) >>> 0) / 4294967296;
const r = (n) => Math.floor(rand() * n);
const image = new PNG({ width: 512, height: 512 });
const colors = {};
let x0, y0;
function dot(x, y, c, a = 255) {
  x = Math.round(x);
  y = Math.round(y);
  if (x < -64 || x >= 64 || y < -32 || y >= 32) return;
  const i = 4 * ((y0 + y) * image.width + x0 + x);
  image.data.set((colors[c] ??= Buffer.from(c, "hex")), i);
  image.data[i + 3] = a;
}
function line(x, y, l, c, a) {
  for (let i = 0; i < l; i++) dot(x + i, y, c, a);
}
const stone = ["363a39", "525453", "777162", "968569", "bcaa86", "e6cd95"];
const wet = ["163638", "264e4c", "4a6259", "797d68", "a89b77", "d6c491"];
function slab(x, y, w, h, p) {
  for (let j = h; j >= 0; j--) {
    let off =
      Math.ceil(Math.pow(Math.abs(j / h - 0.49) * 2, 2) * w * 0.15) + r(2);
    let l = w - off - r(2) - Math.floor(off * 0.7);
    line(x + off, y + j, l, p[j == h ? 0 : j > h * 0.64 ? 1 : j == 0 ? 4 : 3]);
    if (j == 1) line(x + off, y + j, Math.ceil(l * 0.65), p[5]);
    if (j > 1 && j <= h * 0.64) {
      line(x + off, y + j, Math.ceil(l * 0.4), p[4]);
      line(x + off + l - 2, y + j, 2, p[2]);
    }
  }
}
for (let col = 0; col < 4; col++) {
  x0 = col * 128 + 64;
  for (let row = 0; row < 8; row++) {
    y0 = row * 64 + 32;
    if (row == 0 || row == 1) {
      const pal = (
        row == 0
          ? ["716632", "875d30", "77702a", "917732"]
          : ["273f2e", "424a2b", "423b2a", "304939"]
      )[col];
      for (let y = -32; y < 32; y++)
        for (let x = -64; x < 64; x++) {
          let d =
            Math.hypot(x / 61, y / 28) +
            0.09 * Math.sin(x * 0.17 + y * 0.25) +
            0.06 * Math.sin(y * 0.74 - x * 0.13) +
            rand() * 0.1;
          if (d < 1) dot(x, y, pal, Math.ceil((1 - d) * 7) * 19);
        }
    } else if (row == 2) {
      for (let i = 0; i < 36; i++) {
        let x = r(37) - 18,
          y = r(12) - 3 - Math.round(Math.cos(x / 12) * 5),
          h = 2 + r(5);
        line(x - 1, y, 4, "5e5827", 180);
        for (let j = 1; j <= h; j++)
          dot(x + Math.floor(j / 3), y - j, j < h * 0.63 ? "5d6729" : "9d9c37");
        dot(x + Math.floor(h / 3), y - h, "d0bb52");
        if (!r(4)) {
          let c = ["f2cc43", "db917f", "e4c095", "c47b9a"][col];
          line(x, y - h - 1, 2, c);
          dot(x + 1, y - h - 2, col % 2 ? "f6b2ac" : "fff0ac");
        }
      }
    } else if (row == 3 || row == 4) {
      slab(-5 - col, -3, 10 + col * 2, 5 + (col % 2), row == 3 ? stone : wet);
    } else if (row == 5) {
      // A whole flight in a cut track, with irregular dry granite and earth landings.
      for (let y = -30; y < 30; y++) {
        let w = 12 + r(4) + Math.sin(y * 0.18) * 2;
        let x = Math.round(Math.sin(0.13 * y + col) * 2 - w);
        line(x - 2, y, 2 * w + 4, "745530", 192);
        line(x, y, 2 * w, "af7842");
        line(x + 3, y, 2 * w - 7, "d19a58");
        for (let i = 0; i < 4; i++) line(x + r(21), y, 1 + r(3), "eab669");
      }
      const step = ["483828", "6e5136", "967043", "b58d57", "caa36b", "efcf8b"];
      for (let y = -21; y <= 20; y += 6 + r(3)) {
        let x = Math.round(Math.sin(y * 0.13 + col) * 2) - 12 + r(3);
        let w = 20 + r(6);
        if (col == 2 && y > 2 && y < 11) continue;
        if (!r(3)) slab(x, y, w - 2, 4, step);
        else {
          let a = 8 + r(6);
          slab(x, y, a, 4, step);
          slab(x + a, y - 1, w - a, 5, step);
        }
        slab(x - 4, y + r(4), 4 + r(3), 4, stone);
        slab(x + w, y - r(3), 5, 4, stone);
        for (let i = 0; i < 6; i++)
          line(x + r(w), y + r(5), 1 + r(3), r(2) ? "7f5a37" : "daac68", 220);
      }
    } else if (row == 6) {
      for (let i = 0; i < 20; i++) {
        let x = r(35) - 17,
          y = r(14) - 6;
        line(x, y, 2 + r(3), "6e552f", 163);
        line(x, y - 1, 1 + r(3), i % 3 ? "e3b976" : "b99a61");
      }
    } else {
      for (let i = 0; i < 8; i++) {
        let x = r(16) - 8,
          y = r(5) - 2;
        line(x, y, 2 + r(7), i % 3 ? "82c7aa" : "e2f6ce", 188 + r(68));
      }
    }
  }
}
fs.writeFileSync(
  path.resolve(__dirname, "../../assets/vau/landscape.png"),
  PNG.sync.write(image),
);
