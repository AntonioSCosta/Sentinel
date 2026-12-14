const { art } = require("./pixels");
const roles = [
  "viriato",
  "espadeiro",
  "lanceiro",
  "fundibulario",
  "legionario",
  "velite",
  "centuriao",
  "boi",
  "carroca",
  "estandarte",
];
function draw(who, size = 32, opts = {}, frame = 0) {
  const ink = art("C");
  const { p, row, pat, l, poly, oval, out } = ink;
  const num = roles.indexOf(who),
    vi = num === 0,
    sw = num === 1,
    sp = num === 2,
    sl = num === 3,
    le = num === 4,
    ve = num === 5,
    ce = num === 6,
    rom = num >= 4 && num <= 6;
  const {
    hair = 0,
    beard = 0,
    tunic = 0,
    shield = 0,
    helmet = 0,
    pack = 0,
    veteran = false,
  } = opts;
  let v = shield % 2;
  const [base, mid, hi, bright] = rom
    ? ["R", "r", "c", "C"]
    : [
        ["x", "g", "e", "p"],
        ["d", "b", "o", "h"],
        ["v", "u", "m", "l"],
        ["D", "O", "Y", "F"],
      ][tunic];
  const fr = frame >= 9 ? 8 : frame, // 9 and 10 are the strike poses: idle legs and body
    attack = frame >= 9,
    sacks = opts.sacks ?? 3;
  const step = [0, -2, -4, -3, 0, 2, 4, 3, 0][fr],
    sway = Math.round(step * 0.35);
  function legs() {
    for (let i of [1, -1]) {
      const stride = fr === 8 ? i * 4 : i * step;
      const x = stride + (fr === 8 ? i : 0),
        lift =
          fr === 8
            ? 0
            : [0, 1, 0, 0, 0, 2, 3, 2][(fr + (i === 1 ? 4 : 0)) % 8],
        y = 29 - lift;
      let knee = Math.round((x + i * 3) / 2) + lift;
      poly(
        "d",
        i * 2 - 2,
        18,
        i * 2 + 2,
        18,
        knee + 1,
        23 - lift,
        x + 1,
        y,
        x - 1,
        y,
        knee - 2,
        24 - lift,
      );
      l("s", i * 2, 20, knee, 23 - lift, x, 26 - lift);
      l("n", knee, 22 - lift, knee + 1, 23 - lift);
      pat(x - 1, y - 4, "hwb dbk wdk dbbd kkdd");
    }
  }
  function cloak() {
    const X = (vi ? -22 : -14) + sway;
    const [sh, md, lt, gl] = vi ? ["D", "O", "Y", "F"] : ["P", "R", "r", "c"];
    poly(
      sh,
      -3,
      7,
      -8,
      10,
      X + 4,
      15,
      X,
      17,
      X + 2,
      19,
      X - 1,
      21,
      -4,
      23,
      -2,
      16,
    );
    poly(md, -4, 7, -8, 10, X + 3, 16, X, 17, X + 3, 18, X, 20, -7, 19);
    poly(lt, -4, 8, -9, 11, X + 4, 16, -9, 15, -5, 13);
    l(gl, -5, 8, -9, 11, X + 4, 16);
    l(sh, X + 3, 17, -8, 16, -6, 14);
    l("Y", X + 2, 20, -6, 21);
    if (vi) {
      l("Y", X + 2, 17, X + 8, 15, -9, 12);
      l("F", X + 1, 19, X + 6, 19, X + 8, 18);
      l("o", X + 4, 17, -8, 14);
    }
  }
  function body() {
    const L = sl || ve,
      mail = ce || le;
    poly(
      "k",
      -3,
      8,
      4,
      8,
      7,
      11,
      4,
      16,
      6,
      21,
      1,
      23,
      -4,
      22,
      -7,
      21,
      -5,
      15,
      -6,
      11,
    );
    poly(L ? "H" : mail ? "R" : base, -4, 15, 4, 15, 6, 20, 2, 22, -6, 21);
    poly(L ? "N" : mail ? "r" : mid, 0, 16, 4, 16, 5, 20, 2, 21, -2, 20);
    l(L ? "B" : mail ? "c" : hi, -5, 20, -2, 17);
    l(L ? "L" : mail ? "R" : base, 1, 17, 0, 21);
    l(L ? "H" : mail ? "C" : bright, 3, 17, 4, 20);
    if (vi || ce || sw || sp) {
      l("Y", -6, 20, 0, 21, 5, 20);
      l("D", -3, 20, 0, 20);
    }
    poly(L ? "L" : mail ? "v" : "d", -4, 9, 4, 8, 6, 11, 4, 17, -4, 17, -6, 12);
    poly(
      L ? "B" : mail ? "u" : sw ? "b" : "w",
      -3,
      10,
      5,
      9,
      4,
      15,
      1,
      17,
      -3,
      15,
    );
    poly(
      L ? "N" : mail ? "m" : vi ? "h" : sp ? "o" : "w",
      2,
      10,
      5,
      10,
      4,
      15,
      2,
      15,
    );
    if (mail) {
      for (let y = 10; y <= 16; y += 2)
        for (let x = -3; x <= 4; x += 2) {
          p(x > 0 ? "l" : "m", x + ((y / 2) % 2), y);
          p("v", x, y + 1);
        }
      row("l", 11, 0, 3);
    } else if (!L) {
      l("H", 3, 11, 3, 13);
      l("d", -2, 12, -2, 15);
      p("Y", 1, 12);
    }
    l("k", -4, 9, 3, 16);
    l("b", -5, 9, 2, 16);
    l("o", -4, 9, -2, 11);
    row("k", 16, -5, 4);
    row("b", 17, -5, 4);
    p("O", -3, 17);
    row("Y", 16, 1, 3);
    p("D", 2, 17);
    if (!L) {
      poly(base, -6, 10, -4, 8, 2, 8, 6, 9, 3, 12, -1, 11);
      l(hi, -5, 9, -1, 10, 2, 10, 5, 9);
      pat(-4, 10, "FY OD");
    }
  }
  function head(profile = false) {
    const x = sw || sl || vi ? 1 : 0;
    const H = ["d", "b", "k", "u"][hair],
      L = ["b", "w", "d", "m"][hair];
    pat(
      x - 3,
      0,
      "..dddk. .dbbbdk kdksnff kbdikni ktsnfnn .dtbns. ..btsd. ..tdk..",
    );
    l(H, x - 3, 4, x - 3, 1, x - 1, 0, x + 2, 0, x + 3, 1);
    l(L, x - 2, 1, x + 1, 1);
    if (hair === 1 || vi) {
      l(H, x - 2, 2, x - 4, 5, x - 6, 6);
      l(L, x - 4, 3, x - 5, 5);
    }
    if (hair === 2) {
      pat(x - 4, -1, "dkd bdkk kdk");
    }
    if (beard) {
      l(H, x - 1, 4, x, 6, x + 2, 6, x + 3, 5);
      if (beard === 2) {
        l(H, x, 7, x + 2, 7);
        p(L, x + 1, 6);
      }
    }
    if (sl || vi || veteran) {
      l(sl ? "N" : vi ? "Y" : "p", x - 3, 2, x + 2, 2);
      l(sl ? "H" : "g", x - 3, 2, x - 6, 3);
    }
    if (ve) {
      pat(
        -5,
        -1,
        "v.....vv. ummuummuv mHHllLBHuk HmvdkbBLHu uLusdttkk. uHds..n... uLv.......",
      );
      l("H", -4, 3, -7, 9, -7, 13);
    }
    if (le || ce || helmet) {
      pat(
        x - 4,
        -1,
        helmet === 2
          ? "..vumu.. .umlmmuv umjmlmmuv ulmlllmml .umk..... .uv...... .mu......"
          : "..OODD.. .OYFYYD. OYFYOObD DFYYYOOYY .bYk..... .DO...... ..D......",
      );
      if (ce) {
        pat(
          -4,
          -9,
          "Vk..V..V. .PV.V.Vi. ..VkVkV.. ...iii... ....k.... ....O.... ...FYD... ...OYO...",
        );
      }
    }
    p("i", x, 3);
    p("n", x + 1, 3);
    p("i", x + 3, 3);
    p("f", x + 2, 4);
    if (veteran) p("H", x - 1, 5);
    if (profile) return;
    if (pack) {
      pat(-7, 12, "Hbbd odwk bdkk");
      l("H", -4, 10, 3, 16);
    }
    if (veteran) {
      pat(-4, 9, "FY OD");
      l("O", -3, 10, 1, 12, 3, 11);
    }
  }
  function grip(x, y) {
    pat(x - 1, y - 1, "nff snt dbd");
  }
  function caetra(x, y, light = false) {
    oval("i", x, y, 6, 6);
    oval("O", x, y, 5, 5);
    oval(light ? "P" : "K", x, y, 4, 4);
    oval(light ? "r" : "g", x, y, 3, 4);
    l("F", x - 4, y - 3, x - 2, y - 5, x + 1, y - 5);
    l("h", x - 5, y - 2, x - 5, y + 1);
    p("D", x + 5, y + 1);
    if (shield === 2 && !light) {
      oval("D", x, y, 4, 4);
      l("N", x - 3, y, x + 3, y);
      l("N", x, y + 3, x, y - 3);
    } else if (light || (shield === 1 && !rom)) {
      l("N", x - 3, y - 2, x + 3, y + 2);
      l("N", x - 3, y + 2, x + 3, y - 2);
    } else {
      l("p", x - 3, y - 2, x - 2, y - 3, x, y - 3);
      l("x", x + 1, y + 3, x + 3, y + 1);
      p("Y", x - 3, y + 2);
      p("Y", x + 3, y - 2);
    }
    pat(x - 1, y - 1, "YFi OYb DDk");
  }
  function scutum(x, y) {
    oval("k", x, y, 7, 10);
    oval("O", x, y, 6, 9);
    oval("R", x, y, 5, 8);
    oval("r", x - 1, y - 1, 4, 7);
    l("Y", x - 6, y - 2, x - 5, y - 6, x - 3, y - 8, x, y - 9);
    l("C", x - 4, y - 4, x - 4, y - 2);
    if (shield === 2) {
      l("F", x - 3, y - 4, x + 3, y + 4);
      l("F", x - 3, y + 4, x + 3, y - 4);
    }
    if (v === 1) {
      l("P", x + 2, y - 6, x + 2, y + 5);
      l("r", x + 1, y - 7, x + 1, y + 5);
      l("O", x - 4, y + 1, x + 4, y - 1);
    }
    l("D", x, y - 8, x, y + 8);
    l("Y", x - 1, y - 7, x - 1, y + 7);
    for (let m of [-1, 1]) {
      l("Y", x + m, y - 1, x + 4 * m, y - 4);
      l("F", x + 2 * m, y - 1, x + 4 * m, y - 2);
      l("O", x + 1 * m, y + 2, x + 3 * m, y + 4);
      p("Y", x + 3 * m, y + 5);
    }
    pat(x - 2, y - 2, ".kkk. kFYYk kYODk kODbk .dkk.");
  }


  // Strike poses (frame 9 = wind-up, 10 = extended). Same legs, body and shield as the idle figure; only the weapon arm
  // changes. The lunge itself is a whole-figure shift applied by build.js.
  function reach(sx, sy, hx, hy, sleeve) {
    l(sleeve, sx, sy, hx, hy);
    l(sleeve, sx, sy + 1, hx, hy + 1);
    l("n", hx, hy, hx + 1, hy);
    p("f", hx, hy - 1);
  }
  function strike() {
    const out = frame === 10;
    if (vi) {
      poly("t", -5, 10, -8, 13, -8, 17, -4, 18, -2, 15, -3, 11);
      caetra(-5, 17);
      l("Y", -6, 20, -4, 20);
      if (out) {
        reach(5, 10, 16, 12, "b");
        l("l", 17, 12, 28, 9);
        l("j", 17, 11, 28, 8);
        l("Y", 16, 14, 16, 10);
      } else {
        reach(5, 10, 9, 3, "b");
        l("l", 9, 2, 13, -8);
        l("j", 10, 2, 14, -8);
        l("Y", 7, 3, 11, 3);
      }
    } else if (sw) {
      poly("t", 5, 11, 9, 13, 9, 17, 5, 17);
      caetra(out ? 10 : 8, 16);
      if (out) {
        reach(-4, 12, 7, 13, "b");
        l("l", 8, 13, 25, 9);
        l("j", 8, 12, 25, 8);
        l("Y", 7, 15, 7, 11);
      } else {
        reach(-5, 11, -9, 4, "b");
        l("l", -9, 3, -15, -9);
        l("j", -8, 3, -14, -9);
        l("Y", -11, 5, -7, 5);
      }
    } else if (sp) {
      l("b", -6, 13, -9, 17, -6, 19);
      caetra(-6, 18);
      if (out) {
        reach(4, 10, 15, 14, "t");
        l("d", -8, 17, 26, 12);
        l("h", -8, 16, 26, 11);
        poly("m", 26, 12, 32, 11, 26, 9);
        l("j", 26, 11, 32, 11);
      } else {
        reach(4, 10, 6, 15, "t");
        l("d", -14, 18, 14, 11);
        l("h", -14, 17, 14, 10);
        poly("m", 14, 11, 20, 10, 14, 8);
        l("j", 14, 10, 20, 10);
      }
    } else if (sl) {
      l("b", -5, 16, -8, 19, -8, 21);
      pat(-10, 18, "dhwb. wboob bdwwd .bdbk");
      if (out) {
        reach(4, 10, 16, 8, "t");
        l("d", 17, 8, 31, 12);
        p("k", 31, 12);
      } else {
        reach(4, 10, 7, 0, "t");
        l("d", 7, 0, 1, -9, -6, -5, -3, 2, 6, 0);
        p("k", -6, -5);
      }
    } else if (le) {
      scutum(out ? 11 : 6, 18);
      if (out) {
        reach(-4, 12, -1, 13, "t");
        l("b", -9, 14, 25, 11);
        l("o", -9, 13, 25, 10);
        poly("m", 25, 11, 31, 10, 25, 8);
        l("j", 25, 10, 31, 10);
      } else {
        reach(-5, 11, -7, 12, "t");
        l("b", -14, 14, 11, 9);
        l("o", -14, 13, 11, 8);
        poly("m", 11, 9, 17, 8, 11, 6);
        l("j", 11, 8, 17, 8);
      }
    } else if (ve) {
      caetra(7, 17, true);
      if (out) {
        reach(4, 10, 16, 8, "t");
        l("H", 17, 8, 19, 7);
      } else {
        reach(4, 10, -1, 2, "t");
        l("b", -10, 9, 12, 0);
        l("o", -10, 8, 12, -1);
        l("l", 12, 0, 19, -3);
        p("W", 20, -3);
      }
    } else if (ce) {
      scutum(out ? 11 : 6, 18);
      if (out) {
        reach(-4, 12, 4, 12, "R");
        l("l", 5, 12, 24, 9);
        l("j", 5, 11, 24, 8);
        l("Y", 4, 14, 4, 10);
      } else {
        reach(-5, 11, -8, 5, "R");
        l("l", -8, 4, -13, -7);
        l("j", -7, 4, -12, -7);
        l("Y", -10, 6, -6, 6);
      }
    }
  }

  function arms() {
    if (attack) return strike();
    if (vi) {
      poly("b", 3, 9, 6, 9, 9, 13, 13, 11, 14, 13, 9, 16, 5, 14);
      l("n", 6, 10, 9, 14, 13, 12);
      grip(13, 12);
      l("f", 13, 11, 16, 10);
      l("l", 15, 9, 17, 3, 21, 0);
      l("j", 16, 9, 18, 3, 22, 0);
      l("Y", 13, 10, 17, 10);
      poly("t", -5, 10, -8, 13, -8, 17, -4, 18, -2, 15, -3, 11);
      caetra(-5, 17);
      l("Y", -6, 20, -4, 20);
      pat(-5, 8, "FYO YOD Ddk");
    } else if (sw) {
      poly("b", -5, 12, -9, 12, -12, 16, -9, 18, -4, 16);
      l("n", -5, 12, -9, 13, -11, 15);
      l("s", -11, 16, -9, 17, -8, 17);
      l("D", -11, 13, -9, 14);
      l("b", -9, 19, -13, 15);
      l("Y", -14, 17, -10, 13);
      poly("l", -12, 14, -17, 9, -20, 3, -20, 8, -14, 16);
      l("u", -19, 7, -16, 11, -12, 15);
      l("j", -20, 3, -19, 7, -13, 13);
      grip(-11, 16);
      poly("t", 5, 11, 9, 13, 9, 17, 5, 17);
      caetra(8, 16);
    } else if (sp) {
      poly("t", 4, 10, 7, 11, 9, 16, 11, 14, 12, 17, 8, 18, 5, 15);
      l("n", 6, 11, 9, 15, 11, 13);
      l("b", -6, 13, -9, 17, -6, 19);
      caetra(-6, 18);
      let dx = sway + 1;
      l("d", 6, 30, 16 + dx, -6);
      l("h", 7, 30, 17 + dx, -6);
      poly("m", 15 + dx, -6, 19 + dx, -13, 18 + dx, -5, 16 + dx, -3);
      l("j", 16 + dx, -6, 19 + dx, -13);
      l("D", 15 + dx, -2, 17 + dx, -2);
      grip(11 + Math.round(dx / 2), 14);
    } else if (sl) {
      poly("t", -3, 10, -7, 11, -10, 7, -9, 4, -7, 7, -4, 8);
      l("f", -4, 9, -7, 9, -10, 5);
      l("s", -7, 10, -10, 7);
      l("d", -9, 5, -11, -1, -17, -5, -23, -5);
      l("H", -9, 4, -14, 1, -17, -2, -23, -4);
      pat(-25, -6, "kdo wbh ddk");
      grip(-10, 5);
      poly("t", 5, 10, 9, 11, 15, 10, 17, 12, 10, 14, 6, 14);
      l("f", 6, 10, 9, 12, 17, 10);
      l("n", 8, 13, 13, 12);
      pat(15, 9, "..ffn. nffsss sttd..");
      l("b", -5, 16, -8, 19, -8, 21);
      pat(-10, 18, "dhwb. wboob bdwwd .bdbk");
      l("o", 3, 9, -5, 16);
    } else if (le) {
      l("t", -5, 11, -8, 14, -10, 16);
      l("n", -5, 12, -7, 15, -10, 15);
      l("b", -13, 26, -9, 1, -9, -5);
      l("m", -9, 4, -8, -6);
      p("j", -8, -7);
      grip(-10, 15);
      scutum(6 + sway, 18);
    } else if (ve) {
      poly("t", 5, 11, 10, 14, 12, 13, 13, 16, 8, 17, 4, 14);
      l("n", 5, 11, 9, 14, 12, 14);
      l("b", -18, 24, 15, 6);
      l("o", -17, 21, 14, 3);
      l("l", 12, 7, 20, 3);
      l("l", 12, 4, 19, 0);
      p("W", 20, 0);
      grip(-6, 16);
      caetra(7, 17, true);
      l("H", -3, 9, -5, 13, -7, 14);
    } else if (ce) {
      poly("R", -4, 10, -8, 13, -10, 18, -8, 19, -4, 15);
      poly("r", -5, 10, -9, 13, -10, 16, -6, 13);
      l("c", -4, 10, -8, 12, -9, 14);
      poly("t", -9, 14, -13, 15, -11, 18, -7, 17);
      l("n", -11, 15, -8, 16);
      l("O", -10, 18, -13, 14);
      l("F", -15, 16, -11, 12);
      poly("m", -14, 14, -19, 3, -16, 5, -12, 13);
      l("j", -13, 13, -19, 3);
      grip(-11, 16);
      l("c", -5, 10, 6, 13);
      l("Y", -5, 11, 5, 14);
      pat(-5, 9, "FFO YOD ODk");
      poly("b", 4, 11, 8, 13, 10, 17, 6, 18, 4, 15);
      l("n", 6, 11, 10, 15, 8, 16);
      pat(5, 15, "YYFOD YrrRD YrcRO YrrRD YrrRD YYYOD");
      l("b", 7, 21, 7, 27);
      p("F", 7, 21);
    }
  }
  if (opts.paintPose) {
    opts.paintPose(ink, { body, head, caetra, scutum, vi, le, sp, mid, hi });
  } else if (num < 7) {
    if (vi || ce) cloak();
    legs();
    body();
    arms();
    head();
  }
  if (who === "boi") {
    // Cattle, near and far with two coats and distinct markings
    let hide = v % 2 ? "L" : "b",
      sun = v % 2 ? "B" : "o",
      pale = v % 2 ? "N" : "h",
      shade = v % 2 ? "d" : "d";
    function hoof(x, y, off) {
      poly(
        "d",
        x - 2,
        y - 9,
        x + 2,
        y - 10,
        x + 1,
        y - 6,
        x + off + 1,
        y - 1,
        x + off - 1,
        y - 1,
        x - 2,
        y - 5,
      );
      l(sun, x - 1, y - 8, x - 1, y - 6, x + off, y - 2);
      row("i", y, x + off - 2, x + off + 1);
    }
    hoof(-10, 27, -step);
    hoof(6, 27, step);
    hoof(-13, 30, step);
    hoof(4, 30, -step);
    poly(
      shade,
      -17,
      12,
      -14,
      7,
      -6,
      8,
      4,
      8,
      11,
      10,
      13,
      16,
      7,
      21,
      3,
      23,
      -7,
      22,
      -12,
      24,
      -15,
      22,
    );
    poly(
      hide,
      -17,
      11,
      -14,
      7,
      -6,
      7,
      1,
      7,
      6,
      6,
      11,
      10,
      9,
      17,
      4,
      20,
      -7,
      19,
      -12,
      22,
      -15,
      20,
    );
    poly(
      sun,
      -16,
      10,
      -13,
      7,
      -7,
      7,
      -3,
      8,
      4,
      7,
      8,
      7,
      9,
      10,
      7,
      14,
      -2,
      13,
      -9,
      11,
      -14,
      14,
    );
    l(pale, -15, 9, -12, 7, -5, 8, 0, 8, 5, 7, 8, 8);
    poly(pale, -7, 9, -2, 9, -1, 12, -3, 15, -2, 18, -6, 17, -5, 12);
    l(hide, -11, 15, -14, 18, -13, 22);
    l("b", -16, 9, -19, 13, -19, 18, -21, 23);
    l("k", -19, 18, -20, 22, -22, 24);
    poly(shade, 4, 10, 10, 10, 15, 13, 13, 21, 9, 24, 3, 21);
    poly(hide, 5, 8, 10, 9, 15, 12, 15, 15, 10, 21, 5, 19);
    l(sun, 4, 9, 9, 10, 11, 12);
    l("i", 1, 7, 4, 9, 6, 16, 6, 22);
    l("w", 0, 8, 3, 10, 5, 17, 5, 21);
    l("k", 1, 7, 7, 3, 9, 4);
    l("h", 1, 6, 8, 3);
    l("D", 1, 7, 8, 4);
    pat(
      10,
      11,
      `
    ...ddbddk.....
    .dbwoohook....
    bbbhowhhoodkk.
    .dotbHBttbdhhk
    .dbkiHNkddkk..
    ..dbbBNowd....
    ...wDBNoob....
    ....dbBHHbk...
    ....bLBBBHd...
    ....HkkBkLd...
    .....dbdbk....`,
    );
    l("L", 12, 14, 8, 12, 6, 8, 6, 5);
    l("N", 12, 13, 9, 12, 7, 9, 6, 5);
    l("L", 18, 12, 22, 10, 24, 6, 24, 4);
    l("Z", 19, 12, 23, 9, 24, 4);
    l("d", 13, 17, 16, 18, 19, 17);
    p("Y", 13, 17);
  }
  if (who === "carroca") {
    function wheel(x, y) {
      oval("i", x, y, 7, 8);
      oval("w", x, y, 6, 7);
      oval("k", x, y, 5, 6);
      for (let [a, b] of frame % 2
        ? [
            [2, 6],
            [5, 2],
            [5, -2],
            [2, -6],
          ]
        : [
            [4, 4],
            [0, 6],
            [5, 0],
            [4, -4],
          ]) {
        l("b", x - a, y - b, x + a, y + b);
        l("o", x - a, y - b - 1, x + a, y + b - 1);
      }
      l("h", x - 6, y - 2, x - 4, y - 5, x - 1, y - 7, x + 2, y - 7);
      pat(x - 2, y - 2, ".bbb. bYohb hoYwd dwwbd .dkd.");
      p("D", x + 5, y + 4);
    }
    wheel(11, 19);
    poly("k", -22, 7, -10, 1, 18, 7, 19, 18, 7, 23, -21, 18);
    poly("b", -22, 7, -10, 1, 18, 7, 17, 15, 6, 21, -21, 16);
    poly("d", -19, 7, -10, 2, 16, 7, 6, 13);
    l("h", -22, 7, -10, 1, 18, 7);
    l("H", -22, 10, -11, 4, 16, 10);
    function sack(x, y) {
      oval("d", x, y, 6, 6);
      oval("H", x, y, 5, 5);
      oval("B", x - 1, y - 1, 4, 4);
      l("N", x - 5, y - 1, x - 3, y - 4, x, y - 4);
      pat(x - 3, y - 7, ".BHB. ..Db. ..HB. .BLLH");
      l("L", x + 2, y + 2, x + 4, y - 2);
    }
    if (sacks > 0) sack(-7, 4);
    if (sacks > 1) sack(1, 6);
    if (sacks > 2) sack(10, 7);
    poly("r", -17, 4, -9, 1, -1, 4, -1, 10, -11, 12, -15, 18, -18, 15);
    l("c", -16, 4, -10, 2, -4, 3);
    l("R", -14, 12, -9, 4, -5, 4);
    l("Y", -15, 6, -6, 7, -3, 6);
    poly("b", -22, 9, 6, 14, 18, 8, 18, 16, 6, 22, -21, 17);
    for (let i = 0; i < 3; i++) {
      l("k", -22, 9 + i * 3, 6, 14 + i * 3, 18, 8 + i * 3);
      l("o", -22, 8 + i * 3, 6, 13 + i * 3, 18, 7 + i * 3);
    }
    for (let x of [-21, -13, -3, 6, 17]) {
      let y = x === 17 ? 6 : Math.round(7 + (x + 21) / 5);
      l("k", x, y, x, y + 11);
      l("h", x - 1, y, x - 1, y + 10);
      p("N", x - 1, y);
    }
    poly("c", -10, 4, -5, 3, -2, 5, -2, 14, -5, 16, -9, 14);
    poly("R", -8, 7, -4, 6, -4, 15, -7, 14);
    l("Y", -9, 12, -5, 14, -3, 13);
    l("d", 14, 17, 32, 22);
    l("o", 14, 16, 32, 21);
    l("b", 7, 20, 30, 26);
    l("h", 7, 19, 30, 25);
    wheel(-7, 22);
    p("Y", 5, 16);
  }
  if (who === "estandarte") {
    l("d", 0, -11, 0, 30);
    l("O", 1, -11, 1, 30);
    poly("R", -6, -6, 6, -6, 6, 9, 0, 11, -6, 9);
    poly("r", -6, -6, 3, -6, 2, 9, -5, 8);
    l("c", -5, -5, -5, 6);
    l("O", -6, 8, 0, 10, 6, 8);
    l("F", -5, 8, 0, 9, 4, 8);
    l("D", -8, -7, 8, -7);
    l("Y", -8, -8, 8, -8);
    p("F", -8, -8);
    p("F", 8, -8);
    pat(
      -6,
      -17,
      `
   YY.........FY
   .OFY..Y..YFO.
   ..OYFYFFYYO..
   ...OOYYFDD...
   .....ODO.....
   .....DYD.....
   .....FFF.....
   ......Y......`,
    );
    pat(
      -4,
      -3,
      `
  .Y.....Y.
  Y.Y...Y.Y
  .Y.....Y.
  Y.O...O.Y
  .Y.Y.Y.Y.
  ..Y...Y..
  ...YOY...
  ...Y.Y...`,
    );
    row("Y", 13, -1, 2);
    row("O", 26, -1, 2);
  }
  return out(
    size,
    false,
    (dot) => {
      if (size === 24 && num < 7) {
        let x = vi || sw || sl ? 1 : 0;
        dot("i", x, 3);
        dot("n", x + 2, 3);
        dot("k", x + 3, 3);
        dot("f", x + 2, 4);
      }
    },
    num < 7 ? 0.89 : 1,
  );
}
module.exports = { draw, roles };
