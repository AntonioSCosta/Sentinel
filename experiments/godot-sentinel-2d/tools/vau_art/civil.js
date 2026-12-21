// Village people (V0.10a). Same indexed pixels, anchor and cell as figures.js, so they stand beside the soldiers, but
// dressed for work: arms at rest, no weapon, a tool or a load only where the trade explains it.
// Sheet: 12 columns (0-7 walk, 8 idle, 9-10 work, 11 idle with the weight on the other foot) x (13 roles x 4 looks).
// portadora and carregador are mulher and homem of the same look with a load; their 9-10 set it down.
// Run `npm ci && node civil.js` here; writes assets/vau/civil32.png.
const { PNG } = require("pngjs");
const fs = require("fs");
const path = require("path");
const { art } = require("./pixels");
const ROLES = ["homem", "mulher", "anciao", "ferreiro", "lavrador", "chefe", "portadora", "carregador", "moleira", "lenhador",
  "sentado", "pastor", "ovelha"];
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
    { cloth: "rust", over: "wool", hair: "dark", scarf: "bone" },
    { cloth: "wool", over: "moss", hair: "brown" },
    { cloth: "slate", over: "bone", hair: "dark" },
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
  sentado: [
    { cloth: "wool", cloak: "brown", hair: "white", beard: 3 },
    { cloth: "rust", over: "wool", hair: "dark", scarf: "bone" },
    { cloth: "slate", hair: "brown", beard: 1 },
    { cloth: "brown", cloak: "moss", hair: "dark", beard: 2 },
  ],
  pastor: [
    { cloth: "bone", cloak: "brown", hair: "brown", beard: 1 },
    { cloth: "rust", cloak: "wool", hair: "dark", beard: 2 },
    { cloth: "brown", cloak: "moss", hair: "fair" },
    { cloth: "wool", cloak: "slate", hair: "grey", beard: 2 },
  ],
  ovelha: [["H", "B", "N", "k"], ["L", "H", "B", "d"], ["H", "B", "N", "d"], ["k", "d", "b", "i"]], // fleece and face
};
LOOKS.portadora = LOOKS.mulher.map((o, i) => ({ ...o, load: ["basket", "jar", "jar", "basket"][i] }));
LOOKS.carregador = LOOKS.homem.map((o, i) => ({ ...o, load: ["sack", "wood", "sack", "wood"][i] }));
LOOKS.moleira = LOOKS.mulher;
LOOKS.lenhador = LOOKS.homem;

function drawCivil(role, look, frame) {
  const { p, row, pat, l, poly, oval, out, pose } = art("C");
  const o = LOOKS[role][look];
  if (role === "ovelha") return drawSheep({ p, row, pat, l, oval, out }, o, frame);
  const woman = !!o.over;
  // the back bends from the hips: `by` of its height forward and down
  const bend = (by, paint) => pose((x, y) => (y < 20 ? [x + (20 - y) * by, y + (20 - y) * by * 0.6] : [x, y]), paint);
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
    } else if (woman) {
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

  function gown(hem, k) {
    poly(md, -3, T, 3, T, 4, T + 4, 3, T + 8, 7 + k, hem, -6 + k, hem, -3, T + 8, -4, T + 4);
    poly(lt, 1, T + 9, 3, T + 9, 5 + k, hem - 1, 2 + k, hem - 1);
    l(dk, -3, T + 8, -6 + k, hem);
    l(dk, -1, T + 11, -2 + k, hem);
    l(dk, 2, T + 12, 2 + k, hem);
    row(hi, hem, -5 + k, 6 + k);
    wrap(T + 14);
  }
  function wrap(to) { // the over-garment, pinned at one shoulder
    const [a0, a1, a2] = CLOTH[o.over];
    poly(a1, -4, T, 3, T, 4, T + 5, 4, to, -4, to + 2, -4, T + 7);
    l(a2, -2, T + 1, 3, T + 5);
    l(a2, 3, T + 6, 3, to - 1);
    l(a0, -4, T + 1, -4, to + 1);
    l(a0, -3, to + 2, 4, to);
    l(a0, -4, T + 8, 3, T + 9);
    l("n", 0, T, 2, T);
    p("Y", 3, T + 1);
  }
  function basket(x, y) {
    oval("d", x, y + 1, 6, 3);
    oval("w", x, y, 6, 3);
    oval("L", x, y - 1, 5, 2);
    row("N", y - 2, x - 3, x + 2);
    row("B", y - 1, x - 4, x + 3);
    l("o", x - 5, y + 2, x + 4, y + 2);
  }
  const jar = (x, y) => pat(x, y, "..wwo.. ...so.. .twooh. ttwwooh twwwooh .twwwo. ..ttw..");
  function load(kind, x, y) { // a full sack or a tied bundle of firewood, y = its lower edge
    if (kind === "sack") {
      poly("H", x - 6, y - 7, x + 5, y - 8, x + 7, y - 3, x + 5, y, x - 6, y);
      poly("B", x - 4, y - 7, x + 4, y - 7, x + 5, y - 4, x - 3, y - 4);
      l("N", x - 2, y - 7, x + 3, y - 7);
      l("L", x - 6, y, x + 5, y);
      pat(x + 5, y - 10, ".BN HB.");
    } else {
      for (const [dy, c, d] of [[-7, "w", 0], [-5, "b", 1], [-3, "w", -1], [-1, "b", 0]]) {
        l(c, x - 8 + d, y + dy, x + 8 + d, y + dy);
        l("d", x - 8 + d, y + dy + 1, x + 8 + d, y + dy + 1);
        p("h", x + 9 + d, y + dy);
        p("B", x + 9 + d, y + dy + 1);
      }
      l("H", x - 4, y - 7, x - 4, y);
      l("H", x + 4, y - 7, x + 4, y);
    }
  }

  if (role === "sentado") {
    // on a log, knees to the fire: hands on the knees, held out to the warmth, a word with a raised hand, head bowed
    const y = 5, S = T + y;
    const [c0, c1, c2] = woman ? CLOTH[o.over] : [dk, md, lt];
    for (const [dx, c] of [[-1, "s"], [2, "t"]]) {
      l(c, 6 + dx, 23, 7 + dx, 27);
      l("s", 7 + dx, 23, 8 + dx, 27);
      row("d", 28, 6 + dx, 9 + dx);
      row("k", 29, 6 + dx, 10 + dx);
    }
    poly(md, -5, S + 7, 3, S + 7, 9, S + 8, woman ? 11 : 9, woman ? 26 : 23, woman ? 3 : 4, woman ? 26 : 23, -5, 24);
    poly(lt, 1, S + 8, 8, S + 8, 8, S + 9, 2, S + 10);
    l(dk, -5, 24, 5, 24);
    poly(c1, -4, S, 4, S, 5, S + 4, 4, S + 9, -5, S + 9, -5, S + 4);
    poly(c2, 1, S + 1, 4, S + 1, 4, S + 7, 2, S + 7);
    l(c0, -5, S + 3, -5, S + 9);
    l("n", 0, S, 2, S + 1);
    if (o.cloak) {
      const [k0, k1, k2] = CLOTH[o.cloak];
      poly(k1, -5, S - 1, 4, S - 1, 4, S + 2, -1, S + 5, -3, 25, -8, 25, -7, S + 5);
      l(k2, -4, S + 1, -6, S + 8);
      l(k0, -2, S + 6, -3, 25);
      p("Y", 2, S + 1);
    }
    if (frame === 10) arm(4, S + 2, 8, S + 4, 10, S - 1);
    else if (frame === 9) arm(4, S + 2, 8, S + 5, 13, S + 4);
    else arm(4, S + 2, 6, S + 6, 9, S + 7);
    head(frame === 11 ? 2 : 1, y + (frame === 11 ? 1 : 0));
    return out(SIZE);
  }

  if (role === "moleira") {
    // kneeling at the quern: the back swings over the stone and away
    const drop = 7;
    poly(md, -4, 21, 4, 21, 8, 28, 5, 29, -9, 29, -8, 26);
    poly(lt, 0, 23, 4, 23, 7, 28, 2, 28);
    l(dk, -8, 27, -3, 24);
    l(dk, 0, 29, 1, 24);
    row(hi, 29, -8, 6);
    row("s", 29, -11, -9);
    const by = work ? (frame === 10 ? 0.5 : 0.16) : 0;
    bend(by, () => pose((x, y) => { y += drop; return [x + Math.max(0, 22 - y) * by, y + Math.max(0, 22 - y) * by * 0.5]; }, () => {
      poly(md, -3, T, 3, T, 4, T + 4, 3, T + 14, -4, T + 14, -4, T + 4);
      wrap(T + 10);
      head();
    }));
    if (work) {
      const sx = frame === 10 ? 9 : 5, sy = frame === 10 ? 19 : 17, hx = frame === 10 ? 15 : 11;
      arm(sx - 4, sy, sx, sy + 4, hx - 2, 24);
      arm(sx, sy, sx + 3, sy + 3, hx, 23);
    } else {
      arm(-3, T + drop + 2, -4, T + drop + 6, 0, 22);
      arm(4, T + drop + 2, 6, T + drop + 6, 5, 22);
    }
    return out(SIZE);
  }

  if (woman) {
    leg(-1, true);
    leg(1, true);
    if (o.load && work) { // setting it down
      if (o.load === "jar") jar(10, 23);
      else basket(13, 27);
      const by = frame === 10 ? 0.55 : 0.35;
      bend(by, () => { gown(27, 0); head(); });
      arm(5, frame === 10 ? 17 : 15, 8, frame === 10 ? 21 : 19, 11, 24);
      return out(SIZE - 1);
    }
    gown(27, Math.round(step * 0.4));
    if (o.load === "jar") {
      arm(-4, T + 2, -6, T + 6, -5 - swing / 2, T + 11);
      head();
      jar(-2, bob - 9); // carried on the head, one hand steadying it
      row("N", bob - 2, -1, 3);
      l(md, 4, T + 1, 7, T - 2);
      l("s", 7, T - 3, 5, T - 11);
      l("n", 8, T - 3, 6, T - 11);
    } else if (o.load) {
      head();
      basket(5, T + 8);
      arm(-4, T + 2, -4, T + 7, 0, T + 9);
      arm(4, T + 2, 8, T + 6, 9, T + 8);
    } else if (work) { // hands up to the drying line
      const y = frame === 10 ? 1 : 0;
      head();
      arm(-3, T + 2, 2, T + 1, 7, T - 4 + y);
      arm(4, T + 2, 8, T, 10, T - 6 + y);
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
  } else if (role === "pastor") {
    // a hooded cape, a satchel and a crook taller than the man
    tunic(22);
    cloak(o.cloak, 23, true);
    l("d", -3, T + 1, 5, T + 11); // satchel strap
    poly("b", 3, T + 11, 8, T + 11, 8, T + 15, 3, T + 15);
    row("w", T + 12, 4, 7);
    const lean = frame === 9 || frame === 11, sx = lean ? 9 : 10 + Math.round(step * 0.3);
    l("d", sx, T - 8, sx, 30);
    l("w", sx + 1, T - 8, sx + 1, 30);
    pat(sx - 3, T - 12, ".ooo. oo.oo o..ww ...wd ...w.");
    if (frame === 10) {
      arm(4, T + 2, 9, T + 2, 15, T - 1); // sending the dog, or the sheep, that way
      p("n", sx, T + 5);
    } else arm(4, T + 2, 7, T + 5, sx, T + 2);
    if (lean) arm(2, T + 3, 6, T + 6, sx, T + 4);
    head(lean ? 2 : 1, bob + (lean ? 1 : 0));
    const [h0, h1, h2] = CLOTH[o.cloak], hx = lean ? 2 : 1, hy = bob + (lean ? 1 : 0);
    pat(hx - 4, hy - 2, `...${h1}${h2}... ..${h1}${h2}${h2}${h2}.. .${h1}${h1}${h2}${h2}${h2}${h2}. ${h0}${h1}${h1}${h1}.... ${h0}${h1}${h1}..... ${h0}${h1}${h1}..... ${h0}${h1}${h1}..... ${h0}${h0}${h1}${h1}....`);
  } else if (role === "lenhador") {
    if (frame === 9) {
      tunic(22);
      l("b", 2, T - 2, -6, T - 12);
      l("w", 3, T - 2, -5, T - 12);
      pat(-10, T - 15, ".mml mmul ulj. .l..");
      arm(-4, T + 2, -5, T - 2, 1, T - 4);
      arm(4, T + 2, 7, T - 1, 3, T - 4);
      head();
    } else if (frame === 10) {
      bend(0.42, () => { tunic(22); head(); });
      l("b", 8, 19, 17, 22);
      l("w", 8, 18, 17, 21);
      pat(16, 20, "um mm lm jl .j");
      arm(1, 16, 5, 20, 9, 18);
      arm(7, 15, 10, 18, 12, 19);
    } else {
      tunic(22);
      l("b", 7, T + 9, -5, T - 3); // axe on the shoulder
      l("w", 8, T + 9, -4, T - 3);
      pat(-9, T - 6, ".mml mulj uul.");
      arm(-4, T + 2, -6, T + 6, -5 - swing / 2, T + 11);
      arm(4, T + 2, 8, T + 5, 6, T + 8);
      head();
    }
  } else if (o.load) {
    if (work) { // setting it down
      load(o.load, 14, 29);
      bend(frame === 10 ? 0.55 : 0.35, () => { tunic(22); head(); });
      arm(5, frame === 10 ? 17 : 15, 8, frame === 10 ? 21 : 19, 11, 24);
    } else { // on the shoulder, a hand up to hold it
      tunic(22);
      head(2, bob + 1);
      load(o.load, -4, T + 1);
      arm(-4, T + 2, -6, T + 6, -5 - swing / 2, T + 11);
      arm(4, T + 2, 8, T + 1, 5, T - 4);
    }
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

// A small horned-less upland sheep: 0-7 walk, 8 and 11 head up, 9 and 10 cropping the grass.
function drawSheep({ p, row, pat, l, oval, out }, [dk, md, lt, face], frame) {
  const walking = frame < 8, crop = frame === 9 || frame === 10;
  for (const [x, i] of [[-6, 0], [-4, 4], [4, 4], [6, 0]]) {
    const s = walking ? [0, 1, 1, 0, 0, -1, -1, 0][(frame + i) % 8] : 0;
    l(face, x, 24, x + s, 29);
  }
  oval(dk, 0, 20, 9, 5);
  oval(md, 0, 19, 9, 5);
  for (const [x, y] of [[-6, 17], [-2, 15], [3, 16], [6, 18], [-4, 20], [1, 19], [5, 21]]) {
    row(lt, y, x - 1, x + 1);
    p(lt, x, y - 1);
    p(dk, x + 1, y + 2);
  }
  pat(-11, 18, `${md}${lt} ${dk}${md} .${dk}`);
  if (crop) {
    const d = frame - 9;
    l(md, 8, 19, 10, 23);
    pat(9, 23 + d, `${face}${face}${face}. ${face}${face}${face}${face} .${face}${face}${face}`);
    p(face, 8, 22 + d);
  } else {
    const d = frame === 11 ? 1 : 0;
    l(md, 8, 18, 10, 15 + d);
    pat(9, 12 + d, `${face}${md}${md}. ${face}${face}${face}${face} .${face}${face}${face} ..${face}.`);
    p("N", 11, 13 + d);
  }
  return out(24);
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
