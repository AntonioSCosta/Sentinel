// Village people (V0.10a). Same indexed pixels, anchor and cell as figures.js, so they stand beside the soldiers, but
// dressed for work: arms at rest, no weapon, a tool or a load only where the trade explains it.
// Sheet: 12 columns (0-7 walk, 8 idle, 9-10 work, 11 idle with the weight on the other foot) x (6 roles x 4 looks).
// Run `npm ci && node civil.js` here; writes assets/vau/civil32.png.
const { PNG } = require("pngjs");
const fs = require("fs");
const path = require("path");
const { art } = require("./pixels");
const ROLES = ["homem", "mulher", "anciao", "ferreiro", "lavrador", "chefe"];
const COLUMNS = 12;
const SIZE = 32;
// dark, base, light, edge of each cloth
const CLOTH = {
  wool: ["L", "H", "B", "N"],
  brown: ["d", "b", "w", "o"],
  rust: ["q", "t", "w", "s"],
  slate: ["v", "T", "u", "m"],
  moss: ["K", "x", "g", "e"],
  bone: ["H", "B", "N", "Z"],
};
const HAIR = {
  dark: ["i", "k", "d"], brown: ["k", "d", "b"], fair: ["d", "b", "w"], grey: ["u", "m", "l"], white: ["m", "l", "j"],
};
const LOOKS = {
  homem: [
    { cloth: "wool", belt: "d", hair: "brown", beard: 1 },
    { cloth: "rust", belt: "k", hair: "dark" },
    { cloth: "slate", belt: "d", hair: "fair", beard: 1, cloak: "brown" },
    { cloth: "moss", belt: "b", hair: "dark", beard: 2 },
  ],
  mulher: [
    { cloth: "rust", over: "wool", hair: "dark", scarf: "bone", load: "basket" },
    { cloth: "wool", over: "moss", hair: "brown" },
    { cloth: "slate", over: "bone", hair: "dark", load: "jar" },
    { cloth: "brown", over: "wool", hair: "fair" },
  ],
  anciao: [
    { cloth: "wool", cloak: "brown", hair: "white", beard: 3 },
    { cloth: "slate", cloak: "wool", hair: "grey", beard: 2 },
    { cloth: "brown", cloak: "slate", hair: "white", beard: 3 },
    { cloth: "bone", cloak: "moss", hair: "grey", beard: 3 },
  ],
  ferreiro: [
    { cloth: "brown", hair: "dark", beard: 2 },
    { cloth: "slate", hair: "brown", beard: 1 },
    { cloth: "wool", hair: "dark", beard: 2 },
    { cloth: "rust", hair: "grey", beard: 2 },
  ],
  lavrador: [
    { cloth: "wool", belt: "b", hair: "brown", hat: true },
    { cloth: "brown", belt: "H", hair: "dark", beard: 1, hat: true },
    { cloth: "bone", belt: "d", hair: "fair", beard: 1 },
    { cloth: "moss", belt: "d", hair: "brown", hat: true },
  ],
  chefe: [
    { cloth: "bone", cloak: "slate", hair: "grey", beard: 2 },
    { cloth: "wool", cloak: "rust", hair: "brown", beard: 2 },
    { cloth: "bone", cloak: "moss", hair: "dark", beard: 2 },
    { cloth: "rust", cloak: "wool", hair: "white", beard: 2 },
  ],
};

function drawCivil(role, look, frame) {
  const { p, row, pat, l, poly, oval, out } = art("C");
  const o = LOOKS[role][look];
  const walking = frame < 8, work = frame === 9 || frame === 10;
  const step = walking ? [0, -2, -4, -3, 0, 2, 4, 3][frame] : 0;
  const bob = walking && (frame === 2 || frame === 6) ? 1 : 0;
  const shift = frame === 11 ? 1 : 0;
  const swing = Math.round(step * 0.7);
  const [dk, md, lt, hi] = CLOTH[o.cloth];
  const T = 8 + bob; // shoulder line

  function leg(i, long) {
    const x = walking ? i * step * 0.8 + i : i * 3 - (i === 1 ? 0 : shift);
    const lift = walking ? [0, 1, 0, 0, 0, 2, 3, 2][(frame + (i === 1 ? 4 : 0)) % 8] : 0;
    const y = 29 - lift;
    if (!long) {
      poly("t", i * 2 - 1, 20, i * 2 + 1, 20, x + 1, y - 2, x - 1, y - 2);
      l("s", i * 2, 21, x, y - 4);
      l("b", x - 1, y - 3, x + 1, y - 3); // leather wrapped at the ankle
      l("b", x - 1, y - 2, x + 1, y - 2);
    }
    row("d", y - 1, x - 1, x + 1);
    row("k", y, x - 1, x + 2);
  }
  // an arm from the shoulder to a hand: sleeve to the elbow, then skin
  function arm(sx, sy, ex, ey, hx, hy, bare = false) {
    l(bare ? "s" : md, sx, sy, ex, ey);
    l(bare ? "n" : lt, sx + 1, sy, ex + 1, ey);
    l("t", ex, ey, hx, hy);
    l("s", ex + 1, ey, hx + 1, hy);
    p("n", hx, hy);
    p("n", hx + 1, hy);
    p("s", hx, hy + 1);
  }
  const armsDown = (bare = false) => {
    arm(-4, T + 2, -6 - bare, T + 6, -5 - bare - swing / 2, T + 11, bare);
    arm(4, T + 2, 6 + bare, T + 6, 5 + bare + swing / 2, T + 11, bare);
  };
  function tunic(hem) {
    poly(md, -4, T, 4, T, 5, T + 4, 4, T + 8, 6, hem, -5, hem, -4, T + 8, -5, T + 4);
    poly(lt, 0, T + 1, 4, T + 1, 4, T + 7, 1, T + 7);
    poly(lt, 1, T + 10, 4, T + 10, 5, hem - 1, 2, hem - 1);
    l(hi, 3, T + 1, 4, T + 4, 3, T + 7);
    l(dk, -4, T + 1, -5, T + 4, -4, T + 8, -5, hem);
    l(dk, -2, T + 11, -3, hem);
    l(dk, 1, T + 12, 1, hem);
    row(dk, hem, -5, 6);
    row(o.belt || "d", T + 9, -4, 4);
    p("O", 1, T + 9);
    l("n", 0, T, 2, T + 1); // open neck
    p("s", 1, T + 1);
  }
  // turned three quarters to the right, like the soldiers
  function head(x = 1, y = bob) {
    const [h0, h1, h2] = HAIR[o.hair];
    pat(x - 3, y, "..kkkk. .kkkkkk kkksnff kkksini kktsnfn .ktsnn. ..tssd. ..tsk..");
    pat(x - 3, y, `..${h1}${h1}${h1}${h1}. .${h1}${h2}${h2}${h1}${h1}${h1} ${h0}${h1}${h1}`);
    p(h0, x - 3, y + 3);
    p(h1, x - 2, y + 3);
    p(h0, x - 2, y + 4);
    p(h0, x - 3, y + 4);
    p("n", x, y + 2);
    p("f", x + 1, y + 2);
    p("f", x + 2, y + 2);
    p("n", x + 3, y + 2);
    if (o.beard) {
      l(h1, x - 1, y + 5, x + 3, y + 5);
      l(h1, x, y + 6, x + 3, y + 6);
      p("t", x + 2, y + 5);
      p(h2, x + 3, y + 5);
      if (o.beard > 1) {
        l(h1, x, y + 7, x + 3, y + 7);
        p(h2, x + 2, y + 7);
      }
      if (o.beard > 2) {
        l(h1, x + 1, y + 8, x + 3, y + 8);
        p(h2, x + 2, y + 9);
      }
    }
    if (o.scarf) {
      const [a, b, c] = CLOTH[o.scarf];
      pat(x - 4, y - 1, `..${b}${c}${c}${c}.. .${b}${b}${c}${c}${c}${c}. ${a}${b}${b}${b}${c}... ${a}${b}${b}..... ${a}${b}${b}..... ${a}${a}${b}..... ${a}${b}${b}${b}.... .${a}${b}${b}${c}...`);
    } else if (role === "mulher") {
      l(h1, x - 3, y + 3, x - 4, y + 7, x - 4, y + 11); // a long tied braid
      l(h2, x - 4, y + 5, x - 3, y + 10);
      l(h0, x - 5, y + 7, x - 5, y + 11);
      p("O", x - 4, y + 12);
    }
    if (o.hat) {
      // a low straw hat: flat crown, soft uneven brim
      row("H", y - 1, x - 2, x + 2);
      row("B", y - 1, x, x + 2);
      row("H", y, x - 3, x + 3);
      row("B", y, x, x + 3);
      row("L", y + 1, x - 5, x + 5);
      row("B", y + 1, x + 1, x + 5);
      row("L", y + 2, x - 6, x - 3);
      row("H", y + 2, x + 4, x + 6);
    }
  }
  function cloak(name, len, both) {
    const [c0, c1, c2, c3] = CLOTH[name];
    const w = Math.round(step * 0.2);
    poly(c0, -4, T, -7, T + 5, -8 - w, len, -2, len, -2, T + 6);
    poly(c1, -4, T, -6, T + 5, -6 - w, len - 1, -3, len - 1, -2, T + 5);
    l(c2, -4, T + 2, -5, T + 8, -5, len - 2);
    poly(c1, -5, T - 1, 5, T - 1, 5, T + 3, -1, T + 5, -5, T + 3);
    l(c2, -3, T - 1, 3, T - 1, 5, T + 1);
    l(c0, -5, T + 3, -1, T + 5, 5, T + 3);
    if (both) {
      poly(c1, 4, T + 1, 7, T + 5, 7, len - 3, 4, len - 3);
      l(c2, 6, T + 4, 6, len - 4);
      l(c0, 4, T + 5, 4, len - 3);
    }
    pat(2, T, "Y O"); // brooch
    p(c3, 4, T);
  }

  if (role === "mulher") {
    leg(-1, true);
    leg(1, true);
    const hem = 27, k = Math.round(step * 0.4);
    poly(md, -3, T, 3, T, 4, T + 4, 3, T + 8, 7 + k, hem, -6 + k, hem, -3, T + 8, -4, T + 4);
    poly(lt, 1, T + 9, 3, T + 9, 5 + k, hem - 1, 2 + k, hem - 1);
    l(dk, -3, T + 8, -6 + k, hem);
    l(dk, -1, T + 11, -2 + k, hem);
    l(dk, 2, T + 12, 2 + k, hem);
    row(hi, hem, -5 + k, 6 + k);
    const [a0, a1, a2] = CLOTH[o.over]; // the wrapped over-garment, pinned at one shoulder
    poly(a1, -4, T, 3, T, 4, T + 5, 4, T + 14, -4, T + 16, -4, T + 7);
    l(a2, -2, T + 1, 3, T + 5);
    l(a2, 3, T + 6, 3, T + 13);
    l(a0, -4, T + 1, -4, T + 15);
    l(a0, -3, T + 16, 4, T + 14);
    l(a0, -4, T + 8, 3, T + 9);
    l("n", 0, T, 2, T);
    p("Y", 3, T + 1);
    if (o.load === "jar" && !work) {
      arm(-4, T + 2, -6, T + 6, -5 - swing / 2, T + 11);
      head();
      // a water jar carried on the head, one hand steadying it
      pat(-2, bob - 9, "..wwo.. ...so.. .twooh. ttwwooh twwwooh .twwwo. ..ttw..");
      row("N", bob - 2, -1, 3);
      l(md, 4, T + 1, 7, T - 2);
      l("s", 7, T - 3, 5, T - 11);
      l("n", 8, T - 3, 6, T - 11);
    } else if (o.load === "basket" || work) {
      const y = T + 8 - (frame === 10 ? 1 : 0);
      head();
      oval("d", 5, y + 1, 6, 3);
      oval("w", 5, y, 6, 3);
      oval("L", 5, y - 1, 5, 2);
      row("N", y - 2, 2, 7);
      row("B", y - 1, 1, 8);
      l("o", 0, y + 2, 9, y + 2);
      arm(-4, T + 2, -4, T + 7, 0, y + 1);
      arm(4, T + 2, 8, T + 6, 9, y);
    } else {
      armsDown();
      head();
    }
    return out(SIZE - 1);
  }

  leg(-1);
  leg(1);
  if (role === "anciao") {
    tunic(25);
    cloak(o.cloak, 24, false);
    const sx = 9 + Math.round(step * 0.4);
    l("d", sx, T - 1, sx - 1, 30);
    l("w", sx + 1, T - 1, sx, 30);
    p("o", sx, T - 2);
    arm(-4, T + 3, -6, T + 7, -4 - swing / 2, T + 12);
    arm(4, T + 3, 6, T + 7, sx - 1, T + 4);
    head(2, 2 + bob + (frame === 10 ? 1 : 0)); // stooped over the staff
  } else if (role === "chefe") {
    tunic(23);
    cloak(o.cloak, 26, true);
    l("Y", -1, T, 1, T + 1, 3, T); // torc
    l("d", 10, T - 5, 10, 30);
    l("w", 11, T - 5, 11, 30);
    pat(9, T - 7, ".oo. wooh .dd.");
    arm(6, T + 3, 8, T + 6, 10, T + 3);
    p("n", -6, T + 13);
    p("s", -6, T + 14);
    head();
  } else if (role === "ferreiro") {
    tunic(22);
    poly("d", -2, T + 3, 4, T + 3, 5, 23, -3, 23); // leather apron
    poly("b", 0, T + 4, 4, T + 4, 4, 22, 0, 22);
    l("w", 3, T + 5, 4, 20);
    l("k", -2, T + 3, -3, T);
    l("k", 4, T + 3, 3, T);
    row("k", T + 9, -4, 4);
    if (frame === 9) {
      arm(-4, T + 2, -2, T + 8, 3, T + 10, true);
      arm(4, T + 2, 9, T + 1, 9, T - 5, true);
      l("b", 9, T - 6, 6, T - 10);
      pat(3, T - 13, ".mml mulj uuml .uu.");
    } else if (frame === 10) {
      arm(-4, T + 2, -2, T + 8, 3, T + 10, true);
      arm(4, T + 2, 8, T + 7, 11, T + 8, true);
      l("b", 11, T + 8, 15, T + 9);
      pat(14, T + 8, "mml ulj uml uuu");
    } else {
      armsDown(true);
      const hx = 6 + Math.trunc(swing / 2);
      l("b", hx + 1, T + 11, hx + 1, T + 16);
      pat(hx - 1, T + 16, "umml uulj");
    }
    head();
  } else if (role === "lavrador") {
    tunic(21);
    if (frame === 9) {
      l("d", -3, T + 9, 14, T - 6);
      l("w", -3, T + 8, 14, T - 7);
      pat(13, T - 8, "mu. lmu .lm ..l");
      arm(-4, T + 2, -3, T + 6, 1, T + 5);
      arm(4, T + 2, 8, T + 3, 8, T - 1);
    } else if (frame === 10) {
      l("d", 0, T + 6, 15, 27);
      l("w", 1, T + 6, 16, 27);
      pat(12, 26, ".umm umml ml..");
      arm(-4, T + 2, -3, T + 6, 2, T + 7);
      arm(4, T + 2, 8, T + 5, 8, T + 13);
    } else {
      l("d", 5, T + 12, -9, T - 6); // hoe on the shoulder
      l("w", 6, T + 12, -8, T - 6);
      pat(-12, T - 8, ".mmu mlu. ml.. l...");
      arm(-4, T + 2, -6, T + 6, -5 - swing / 2, T + 11);
      arm(4, T + 2, 6, T + 6, 4, T + 8);
    }
    head();
  } else {
    tunic(22);
    if (o.cloak) cloak(o.cloak, 22, false);
    if (work) {
      arm(-4, T + 2, -6, T + 6, -4, T + 10); // talking: an open hand, not a raised arm
      arm(4, T + 2, 7, T + 6, frame === 9 ? 10 : 9, frame === 9 ? T + 6 : T + 8);
    } else armsDown();
    head();
  }
  return out(SIZE);
}

const W = 72, H = 56;
const sheet = new PNG({ width: W * COLUMNS, height: H * 4 * ROLES.length });
ROLES.forEach((r, i) => {
  for (let v = 0; v < 4; v++)
    for (let c = 0; c < COLUMNS; c++) {
      const img = drawCivil(r, v, c); // out() sizes its cell to the figure: line the feet up with the sheet's
      PNG.bitblt(img, sheet, 0, 0, img.width, img.height, W * c + (W - img.width) / 2, H * (i * 4 + v) + H - img.height);
    }
});
fs.writeFileSync(path.join(__dirname, "../../assets/vau/civil32.png"), PNG.sync.write(sheet));
