// Run from tools/. Only the small baked modules are needed by Godot.
const { PNG } = require("pngjs"),
  fs = require("fs"),
  sharp = require("sharp");
const { roles, draw } = require("./figures");
process.chdir(__dirname);
const save = (name, img) =>
  fs.writeFileSync("../../assets/vau/" + name + ".png", PNG.sync.write(img));
// Sheet columns: 0-7 walk, 8 idle, 9 strike wind-up, 10 strike extended, 11 fallen.
const COLUMNS = 12;
// Whole-figure shift: the lunge of a strike.
function shifted(png, dx) {
  const out = new PNG({ width: png.width, height: png.height });
  for (let y = 0; y < png.height; y++)
    for (let x = 0; x < png.width; x++) {
      const nx = x + dx;
      if (nx >= 0 && nx < png.width)
        out.data.set(png.data.subarray((y * png.width + x) * 4, (y * png.width + x) * 4 + 4), (y * png.width + nx) * 4);
    }
  return out;
}
// Fallen: the idle figure rotated a quarter turn about its feet, head to the rear, lying on the ground.
function fallen(png, size) {
  const out = new PNG({ width: png.width, height: png.height });
  const ax = png.width / 2, ay = png.height - 3, lift = Math.round(size * 0.22);
  for (let y = 0; y < png.height; y++)
    for (let x = 0; x < png.width; x++) {
      const i = (y * png.width + x) * 4;
      if (!png.data[i + 3]) continue;
      const dx = x - ax, dy = y - ay;
      const nx = Math.round(ax + dy + Math.round(size * 0.2)), ny = Math.round(ay - dx - lift);
      if (nx < 0 || ny < 0 || nx >= png.width || ny >= png.height) continue;
      out.data.set(png.data.subarray(i, i + 4), (ny * png.width + nx) * 4);
    }
  return out;
}
const looks = require("./looks.json");
for (const size of [24, 32]) {
  const W = size * 2.25,
    H = size * 1.75,
    sheet = new PNG({ width: W * COLUMNS, height: H * 4 * roles.length });
  for (let i = 0; i < roles.length; i++)
    for (let v = 0; v < 4; v++)
      for (let j = 0; j < COLUMNS; j++) {
        const style = { ...looks[v] };
        if (i === 0)
          Object.assign(style, {
            hair: 0,
            tunic: 0,
            helmet: 0,
            veteran: true,
            shield: 0,
            beard: 1,
          });
        if (i === 3 || i === 5) style.helmet = 0;
        // The cart rows carry their load: look 0..3 = 3..0 sacks.
        if (roles[i] === "carroca") style.sacks = 3 - v;
        const person = i < 7;
        let img;
        if (j < 11) img = draw(roles[i], size, style, person || j < 9 ? j : 8);
        else img = person ? fallen(draw(roles[i], size, style, 8), size) : draw(roles[i], size, style, 8);
        if (person && j === 9) img = shifted(img, -Math.round(size / 32));
        if (person && j === 10) img = shifted(img, Math.round((size * 3) / 32));
        PNG.bitblt(img, sheet, 0, 0, W, H, W * j, H * (i * 4 + v));
      }
  save("people" + size, sheet);
}
async function bake(source, rects) {
  const raw = PNG.sync.read(fs.readFileSync("raw/" + source + ".png"));
  for (const [name, width, x0, y0, x1, y1] of rects) {
    let a = x1,
      b = y1,
      c = x0,
      d = y0;
    for (let y = y0; y < y1; y++)
      for (let x = x0; x < x1; x++)
        if (raw.data[(y * raw.width + x) * 4 + 3] > 99) {
          a = Math.min(x, a);
          b = Math.min(y, b);
          c = Math.max(x, c);
          d = Math.max(y, d);
        }
    const pixels = await sharp("raw/" + source + ".png")
      .extract({ left: a, top: b, width: c - a + 1, height: d - b + 1 })
      .resize({ width })
      .ensureAlpha()
      .raw()
      .toBuffer({ resolveWithObject: true });
    const img = new PNG({ width, height: pixels.info.height });
    img.data = pixels.data;
    for (let i = 0; i < img.data.length; i += 4) {
      img.data[i + 3] = img.data[i + 3] < 92 ? 0 : 255;
      for (let j = i; j < i + 3; j++)
        img.data[j] = Math.max(
          0,
          Math.min(255, Math.round((img.data[j] * 1.09 - 9) / 6) * 6),
        );
    }
    save(name, img);
  }
}
async function main() {
  await bake("atlas", [
    ["oak", 155, 0, 0, 374, 364],
    ["pine", 111, 374, 0, 724, 364],
    ["heather", 48, 724, 0, 1086, 364],
    ["granite", 66, 1086, 0, 1448, 364],
    ["hut", 91, 0, 365, 374, 724],
    ["bluff", 85, 374, 365, 724, 724],
    ["fence", 35, 724, 365, 1086, 724],
  ]);
  await bake("props", [
    ["holm", 165, 0, 0, 440, 366],
    ["fir", 103, 440, 0, 790, 366],
    ["poplar", 65, 800, 0, 1100, 370],
    ["copper", 108, 1100, 0, 1448, 370],
    ["cliff", 132, 0, 400, 506, 710],
    ["rock", 51, 506, 400, 820, 710],
    ["reed", 25, 820, 400, 1073, 710],
    ["scrub", 49, 1073, 400, 1448, 710],
    ["logs", 39, 0, 736, 377, 1086],
    ["jar", 21, 377, 736, 730, 1086],
    ["basket", 22, 730, 736, 1080, 1086],
    ["fire", 24, 1080, 736, 1448, 1086],
  ]);
  require("./ground")(save);
}
main().catch((e) => {
  console.error(e);
  process.exitCode = 1;
});
