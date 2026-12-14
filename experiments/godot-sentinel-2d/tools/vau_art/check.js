const assert = require("node:assert/strict");
const { PNG } = require("pngjs");
const fs = require("node:fs");
const { roles, draw } = require("./figures");
const looks = require("./looks.json");
process.chdir(__dirname);
for (const size of [24, 32]) {
  const sheet = PNG.sync.read(fs.readFileSync("../../assets/vau/people" + size + ".png"));
  const W = size * 2.25,
    H = size * 1.75;
  assert.equal(sheet.width, W * 12);
  assert.equal(sheet.height, H * roles.length * looks.length);
  // Measure neutral outline including feet. Extra equipment can project above it.
  const idle = draw("viriato", size, { beard: 1, veteran: true }, 8);
  const ys = [];
  for (let i = 3; i < idle.data.length; i += 4)
    if (idle.data[i]) ys.push(Math.floor(i / 4 / W));
  assert.equal(ys.at(-1) - ys[0] + 1, size);
  for (let row = 0; row < roles.length * looks.length; row++) {
    const frames = [];
    for (let col = 0; col < 12; col++) {
      let f = new PNG({ width: W, height: H });
      PNG.bitblt(sheet, f, col * W, row * H, W, H, 0, 0);
      assert(f.data.some(Boolean));
      frames.push(f.data);
    }
    if (row < 36)
      assert(!frames[0].equals(frames[1]), "no animation for row " + row);
  }
  for (const [key, value] of Object.entries({
    hair: 1,
    beard: 2,
    tunic: 1,
    shield: 2,
    helmet: 2,
    pack: 1,
    veteran: true,
  })) {
    const base = draw("espadeiro", size, {}, 8);
    const variant = draw("espadeiro", size, { [key]: value }, 8);
    assert(!base.data.equals(variant.data), key);
  }
  console.log(size + " px, all 360 frames and 7 appearance options checked");
}
