// Repeatable pixel materials. X wraps for roads, Y for water, both for meadow.
// Painted in small clusters with independent streaks at bank and rut edges.
const { PNG } = require("pngjs");
module.exports = function (save) {
  let s = 1147;
  const rand = () =>
    (s = (Math.imul(s, 1664525) + 1013904223) >>> 0) / 4294967296;
  const r = (n) => Math.floor(rand() * n);
  let img, w, h;
  function start(a, b) {
    img = new PNG({ width: (w = a), height: (h = b) });
  }
  let colors = {};
  function set(x, y, color, alpha = 255) {
    let c = (colors[color] ??= Buffer.from(color, "hex")),
      k = 4 * (((y + h) % h) * w + ((x + w) % w));
    img.data[k] = c[0];
    img.data[k + 1] = c[1];
    img.data[k + 2] = c[2];
    img.data[k + 3] = alpha;
  }
  function rect(x, y, a, b, c, alpha) {
    for (let j = y; j < y + b; j++)
      for (let i = x; i < x + a; i++) set(i, j, c, alpha);
  }
  function noise(a, b) {
    let t = Array.from({ length: a * b }, () => rand() - 0.5);
    return (i, j) => {
      let x = (i * a) / w,
        y = (j * b) / h,
        X = Math.floor(x),
        Y = Math.floor(y),
        u = x - X,
        v = y - Y;
      let f = (dx, dy) => t[((Y + dy) % b) * a + ((X + dx) % a)];
      return (
        (1 - v) * ((1 - u) * f(0, 0) + u * f(1, 0)) +
        v * ((1 - u) * f(0, 1) + u * f(1, 1))
      );
    };
  }
  const shade = (pal, t) =>
    pal[Math.max(0, Math.min(pal.length - 1, Math.floor(t)))];
  start(320, 256);
  let a = noise(5, 6),
    b = noise(15, 21),
    c = noise(65, 91);
  const turf = [
    "616b38",
    "737737",
    "818638",
    "91913b",
    "9e983f",
    "ada344",
    "b9ab50",
    "c8af5c",
  ];
  for (let y = 0; y < h; y++)
    for (let x = 0; x < w; x++) {
      const t =
        3.9 + a(x, y) * 5 + b(x, y) * 2 + c(x, y) * 1.25 + rand() * 0.32;
      set(x, y, shade(turf, t));
    }
  for (let i = 0; i < 750; i++) {
    const x = r(w),
      y = r(h),
      n = r(4);
    for (let j = 0; j < n; j++) {
      let X = x + r(11),
        Y = y + r(6),
        t = r(2);
      rect(X, Y, r(3) + 2, 1, t ? "858333" : "878437");
      set(X, Y - 1, t ? "d2b957" : "b6ab4e");
      set(X + 1, Y - 1, t ? "bfa748" : "a9a045");
      if (r(3) === 0) set(X + 2, Y - 2, "ebce72");
    }
  }
  save("meadow", img);
  for (const road of [true, false]) {
    start(256, road ? 80 : 30);
    const pal = [
      "866043",
      "a26b41",
      "b87946",
      "cb8d50",
      "df9f5d",
      "e8ae67",
      "efb971",
      "f9c988",
      "fed18b",
    ];
    a = noise(6, 7);
    b = noise(36, 51);
    c = noise(7, 3);
    for (let x = 0; x < w; x++)
      for (let y = 0; y < h; y++) {
        let d = Math.abs(y - h / 2 + c(x, y) * 4),
          edge = h * 0.39 - d + a(x, y) * 7 + b(x, y) * 4 + rand() * 2;
        if (edge < 0) continue;
        let rut = road ? Math.abs(d - 13 + a(x, y) * 3) : 9;
        let t =
          5.5 +
          a(x, y) * 2 +
          b(x, y) * 1.8 +
          rand() * 0.55 -
          (edge < 5 ? (5 - edge) * 0.87 : 0) -
          (rut < 2 ? 1.95 : rut < 4 ? 1 : 0);
        set(x, y, shade(pal, t), edge < 1 ? 125 : 255);
      }
    for (let i = 0; i < (road ? 274 : 77); i++) {
      const x = r(w),
        y = r(Math.floor(h * 0.72)) + Math.floor(h * 0.14),
        l = r(3);
      rect(x, y, 2 + l, 1, l === 2 ? "bf8551" : "d69856");
      rect(x, y - 1, l + 1, 1, r(3) ? "ffd28a" : "f6c278");
      if (l === 2 && r(3) === 0) {
        rect(x, y, 3, 1, "936042");
        rect(x, y - 1, 3, 1, "c69463");
        rect(x + 1, y - 2, 2, 1, "f7d58f");
      }
    }
    save(road ? "road" : "trail", img);
  }
  start(144, 256);
  a = noise(4, 8);
  b = noise(9, 86);
  c = noise(16, 190);
  for (let y = 0; y < h; y++)
    for (let x = 0; x < w; x++) {
      const d = Math.abs(x - w / 2),
        edge = 51 - d + a(x, y) * 10 + b(x, y) * 4 + rand() * 2;
      if (edge < -10) continue;
      let t =
        3.8 +
        a(x, y) * 3 +
        b(x, y) * 2.6 +
        c(x, y) * 1.5 +
        (edge < 10 ? 1.45 : 0);
      let col = shade(
        [
          "103844",
          "103e44",
          "084e51",
          "005857",
          "076560",
          "0b7167",
          "168577",
          "3e9b86",
          "66b59e",
        ],
        t,
      );
      if (edge < 0)
        col = shade(
          [
            "67662d",
            "857034",
            "a67a46",
            "cd9356",
            "ddad6d",
            "94704e",
            "614d43",
          ],
          7 + edge * 0.7 + rand() * 0.9,
        );
      if (edge > 0 && edge < 1.6) col = "a3d8b6";
      set(x, y, col, edge < -8 ? 148 : 255);
    }
  for (let i = 0; i < 405; i++) {
    let x = 26 + r(85),
      y = r(h);
    rect(x, y, r(9) + 2, 1, r(6) ? "278773" : "6eb7a2");
  }
  save("river", img);
  start(192, 80);
  for (let j = 0; j < 10; j++)
    for (let i = 0; i < 22; i++) {
      let x = i * 9 + r(4) - 2,
        y = j * 7 + 6 + r(3),
        m = r(5);
      if (x < 22 + r(22) || x > 155 - r(16)) continue;
      if (Math.abs(y - 40) > 33 - r(6)) continue;
      rect(x, y + 1, 9, 5, "495a52", 180);
      rect(
        x + 1,
        y + 1,
        8,
        5,
        ["9c916f", "827c64", "747360", "ae9164", "918369"][m],
      );
      rect(x + 2, y, 5, 1, "dcc697");
      rect(x + 2, y + 5, 7, 1, "6b6656");
      if (!r(3)) rect(x, y + 5, 8, 1, "98b49c");
    }
  save("ford", img);
  start(144, 56);
  rect(1, 17, 142, 36, "19222b", 125);
  rect(2, 15, 140, 31, "4b3029");
  for (let x = 3; x < 140; x += 6) {
    let y = 12 + r(3);
    rect(x, y, 5, 30, ["996039", "ae7145", "b97c42", "c68b4b"][r(4)]);
    rect(x, y, 1, 29, "dbab63");
    rect(x, y, 5, 1, "fac173");
    rect(x + 2, y + r(7) + 3, 1, r(12) + 6, "9e6335");
    set(x + 2, y + 27, "5b342b");
  }
  for (let y of [6, 35]) {
    rect(0, y, 144, 5, "432826");
    rect(0, y, 144, 2, "a76836");
    rect(0, y, 144, 1, "f4bb68");
    for (let x = 2; x < 144; x += 27) {
      rect(x, y - 5, 6, 18, "422526");
      rect(x + 1, y - 4, 4, 15, "965333");
      rect(x + 1, y - 4, 1, 14, "da9143");
      rect(x, y - 5, 6, 2, "fbc775");
      rect(x, y + 1, 6, 2, "c48347");
      rect(x, y + 4, 6, 1, "dfac5e");
    }
  }
  save("bridge", img);
  for (const light of [false, true]) {
    start(128, light ? 128 : 64);
    for (let y = 0; y < h; y++)
      for (let x = 0; x < w; x++) {
        let d = Math.min(1, Math.hypot((x - 64) / 64, ((y - h / 2) * 2) / h));
        set(
          x,
          y,
          light ? "ff972a" : "151b29",
          Math.round(255 * Math.pow(1 - d, light ? 2 : 0.65)),
        );
      }
    save(light ? "light" : "shadow", img);
  }
};
