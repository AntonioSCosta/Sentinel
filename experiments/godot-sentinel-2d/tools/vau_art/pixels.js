// Original indexed pixel drawings. Logical anchor at the feet. Pixels are square and discrete.
const { PNG } = require("pngjs");
const rgb = (v) => [
  parseInt(v.slice(0, 2), 16),
  parseInt(v.slice(2, 4), 16),
  parseInt(v.slice(4, 6), 16),
  255,
];
const sw = {
  i: "171525",
  k: "2c2026",
  d: "4e2f2c",
  b: "7e4831",
  w: "a96034",
  o: "c48345",
  h: "e9ae69",
  y: "ffdd99",
  q: "493133",
  t: "8d4a39",
  s: "ce7b4b",
  n: "eda46a",
  f: "ffcd8b",
  a: "ffe4ad",
  v: "283644",
  u: "435868",
  m: "798e96",
  l: "bbc9c1",
  j: "e6f4e4",
  W: "fff6d2",
  x: "244039",
  g: "276254",
  e: "408472",
  p: "7ab994",
  z: "b2db95",
  K: "10252a",
  P: "472634",
  R: "7c2330",
  r: "b42e2e",
  c: "e55032",
  C: "ff8852",
  D: "7e4c26",
  O: "c68730",
  Y: "f2bb49",
  F: "ffe384",
  L: "82644d",
  H: "b29568",
  B: "d9c090",
  N: "f9e3b2",
  Z: "fff3cc",
  T: "3d495b",
  V: "694052",
};
const palettes = {
  A: {
    i: "231524",
    b: "8b472c",
    w: "bc6530",
    o: "d98c3f",
    h: "f3b568",
    x: "173f3b",
    g: "11664f",
    e: "0e9571",
    p: "62ce91",
    z: "bde58c",
    u: "495478",
    m: "87a2ac",
    l: "d5e0d1",
    R: "831227",
    r: "cd2b28",
    c: "f85a30",
    Y: "ffc542",
    C: "ff9961",
    s: "db7542",
    n: "ffab65",
    B: "ead09d",
    N: "ffedbd",
  },
  B: {
    i: "121520",
    k: "252029",
    b: "674338",
    t: "7f4939",
    s: "ba7451",
    n: "e3a671",
    f: "ffd398",
    x: "1b3737",
    g: "345b57",
    e: "507e73",
    p: "9ab499",
    z: "d2d6a5",
    u: "445366",
    m: "758290",
    l: "b5bbb8",
    R: "702031",
    r: "a12b32",
    c: "d64a37",
    C: "eb9063",
    y: "e7cb9a",
    o: "ae713a",
    h: "d9a565",
    H: "a48769",
    B: "ccb28c",
    N: "ecdbb7",
    Y: "e5ab4f",
    F: "ffdf89",
    j: "dce6e1",
  },
  C: {},
};
const colors = (style) =>
  Object.fromEntries(
    Object.entries({ ...sw, ...palettes[style] }).map(([k, v]) => [k, rgb(v)]),
  );
const WIDTH = 72,
  HEIGHT = 56,
  ox = 36,
  oy = 21;
function art(style = "C") {
  let buf = new Map(),
    pal = colors(style);
  const at = (x, y) => (y + oy) * WIDTH + x + ox;
  let remap = null;
  function pose(fn, paint) {
    remap = fn;
    try { paint(); } finally { remap = null; }
  }
  function p(c, x, y) {
    if (remap) [x, y] = remap(x, y);
    x = Math.round(x);
    y = Math.round(y);
    if (c === ".") return;
    if (!pal[c]) throw Error("code " + c);
    if (x + ox >= 0 && x + ox < WIDTH && y + oy >= 0 && y + oy < HEIGHT)
      buf.set(at(x, y), c);
  }
  function row(c, y, x, X) {
    for (let t = x; t <= X; t++) p(c, t, y);
  }
  function pat(x, y, s) {
    s.trim()
      .split(/\s+/)
      .forEach((a, i) => [...a].forEach((c, j) => p(c, x + j, y + i)));
  }
  function l(c, ...args) {
    for (let i = 0; i < args.length - 2; i += 2) {
      let [x, y, X, Y] = args.slice(i, i + 4),
        k = Math.max(Math.abs(X - x), Math.abs(Y - y));
      if (!k) p(c, x, y);
      for (let n = 0; n <= k; n++)
        p(c, x + ((X - x) * n) / k, y + ((Y - y) * n) / k);
    }
  }
  function poly(c, ...a) {
    const xs = a.filter((_, i) => !(i % 2)),
      ys = a.filter((_, i) => i % 2);
    for (let y = Math.min(...ys); y <= Math.max(...ys); y++) {
      let h = [];
      for (let i = 0; i < xs.length; ++i) {
        let j = (i + 1) % xs.length;
        if ((ys[i] <= y && ys[j] > y) || (ys[i] > y && ys[j] <= y))
          h.push(xs[i] + ((y - ys[i]) * (xs[j] - xs[i])) / (ys[j] - ys[i]));
      }
      h.sort((a, b) => a - b);
      for (let j = 0; j < h.length; j += 2)
        row(c, y, Math.ceil(h[j]), Math.floor(h[j + 1]));
    }
    l(c, ...a, a[0], a[1]);
  }
  function oval(c, cx, cy, rx, ry) {
    for (let y = -ry; y <= ry; y++) {
      let x = Math.round(rx * Math.sqrt(1 - (y / (ry + 0.28)) ** 2));
      row(c, y + cy, cx - x, cx + x);
    }
  }
  function out(scale = 32, mirror = false, extras, squeeze = 1) {
    const u = scale / 32,
      width = Math.ceil((WIDTH * u) / 2) * 2,
      height = Math.ceil((HEIGHT * u) / 2) * 2,
      bottom = height - 3;
    const pix = new Map();
    // Rasterise the landmarks first, rebuild the one-pixel silhouette at each resolution.
    const key = (x, y) =>
      (bottom + Math.round((y - 30) * u)) * width +
      width / 2 +
      Math.round(x * u * squeeze);
    for (const [j, c] of buf)
      pix.set(key((j % WIDTH) - ox, Math.floor(j / WIDTH) - oy), c);
    if (extras) extras((c, x, y) => pix.set(key(x, y), c));
    let png = new PNG({ width, height });
    function put(idx, c) {
      let j = mirror
        ? (Math.floor(idx / width) + 1) * width - 1 - (idx % width)
        : idx;
      if (j < 0 || j >= width * height) throw Error([style, scale, j]);
      if (!pal[c]) throw Error(c);
      png.data.set(pal[c], j * 4);
    }
    for (const [j, c] of pix)
      for (let k of [-width, -1, 1, width]) put(j + k, "i");
    for (const [j, c] of pix) put(j, c);
    return png;
  }
  return { p, row, pat, l, poly, oval, out, pose };
}
module.exports = { art, colors, palettes, sw };
