// Câmara do Vau (G1.5a.1): zoom ao cursor, arrasto que agarra o chão, velocidade proporcional à distância, limites do campo,
// nunca dentro do relevo, indiferente à pausa (só usa o tempo real) e determinista.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createRig, CAMERA } from '../src/tactical/proto/camera-rig.js';

const W = 1440, H = 900, bounds = { w: 240, h: 180 };
const flat = () => 0;
const hill = (x, y) => 14 * Math.exp(-((x - 120) ** 2 + (y - 90) ** 2) / 900) + 0.02 * x;   // só nos testes: relevo suave
const mk = (ground = flat, state = {}) => createRig({ ground, bounds, state: { tx: 120, ty: 90, dist: 110, yaw: 0.4, pitch: 0.85, ...state } });
const settle = (r, s = 1) => { for (let i = 0; i < s * 60; i++) r.update(1 / 60); };

test('o zoom com a roda mantém sob o cursor o mesmo ponto do terreno', () => {
  for (const g of [flat, hill]) {
    const r = mk(g), px = 1100, py = 300, before = r.pick(px, py, W, H);
    for (let i = 0; i < 6; i++) { r.zoom(-120, px, py, W, H); settle(r, 0.2); }
    settle(r, 0.6);
    const after = r.pick(px, py, W, H);
    assert.ok(r.state.dist < 70, 'aproximou');
    assert.ok(Math.hypot(after.x - before.x, after.y - before.y) < 0.6, `${g.name}: ${JSON.stringify(before)} → ${JSON.stringify(after)}`);
  }
});

test('afastar com a roda também ancora ao cursor e respeita a distância máxima', () => {
  const r = mk(hill), px = 300, py = 500, before = r.pick(px, py, W, H);
  r.zoom(120, px, py, W, H); settle(r, 0.1); const a = r.pick(px, py, W, H);
  assert.ok(Math.hypot(a.x - before.x, a.y - before.y) < 0.6);
  for (let i = 0; i < 40; i++) { r.zoom(400, px, py, W, H); settle(r, 0.1); }
  assert.ok(r.state.dist <= CAMERA.maxDist + 1e-9);
});

test('a distância fica entre o mínimo e o máximo, e o alvo dentro do campo com a margem', () => {
  const r = mk();
  for (let i = 0; i < 80; i++) { r.zoom(-400, W / 2, H / 2, W, H); settle(r, 0.05); }
  assert.ok(r.state.dist >= CAMERA.minDist - 1e-9);
  r.focus(-500, 9000); assert.equal(r.state.tx, -CAMERA.margin); assert.equal(r.state.ty, bounds.h + CAMERA.margin);
});

test('a deslocação com as teclas é proporcional à distância e Shift acelera', () => {
  const dist = {};
  for (const d of [20, 80, 200]) {
    const r = mk(flat, { dist: d, yaw: 0, tx: 120, ty: 90 }); r.setInput({ y: 1 }); settle(r, 1);
    dist[d] = 90 - r.state.ty;
  }
  assert.ok(dist[20] > 0 && dist[80] > dist[20] * 2 && dist[200] > dist[80] * 1.8, JSON.stringify(dist));
  const a = mk(flat, { dist: 80, yaw: 0 }), b = mk(flat, { dist: 80, yaw: 0 });
  a.setInput({ y: 1 }); b.setInput({ y: 1, fast: true }); settle(a, 0.5); settle(b, 0.5);
  assert.ok(90 - b.state.ty > (90 - a.state.ty) * 1.7);
});

test('a frente é a direção para onde a câmara olha, e as teclas param sem deriva (sem inércia longa)', () => {
  const r = mk(flat, { yaw: 1.1, dist: 60 }), x0 = r.state.tx, y0 = r.state.ty, c = r.position();
  r.setInput({ y: 1 }); settle(r, 0.5);
  const dx = r.state.tx - x0, dy = r.state.ty - y0, fx = x0 - c.x, fy = y0 - c.z;
  assert.ok((dx * fx + dy * fy) / (Math.hypot(dx, dy) * Math.hypot(fx, fy)) > 0.999);
  r.setInput({}); settle(r, 0.4); const p = [r.state.tx, r.state.ty]; settle(r, 1);
  assert.deepEqual([r.state.tx, r.state.ty], p, 'parou');
});

test('arrastar o chão faz o ponto agarrado seguir o cursor', () => {
  const r = mk(hill), g = r.pick(700, 450, W, H);
  r.grabStart(700, 450, W, H); r.grabMove(560, 380, W, H); r.grabEnd();
  const p = r.pick(560, 380, W, H);
  assert.ok(Math.hypot(p.x - g.x, p.y - g.y) < 0.5, `${JSON.stringify(g)} ${JSON.stringify(p)}`);
});

test('a câmara nunca fica dentro do relevo, nem de perto e rasante', () => {
  const wall = (x, y) => (x > 100 ? 30 : 0);   // um degrau alto
  for (const g of [hill, wall]) for (const yaw of [0, 1.5, 3, 4.7]) for (const pitch of [0.3, 0.6, 1.4]) for (const dist of [9, 30, 120]) {
    const r = mk(g, { yaw, pitch, dist, tx: 98, ty: 90 }), c = r.position(), t = r.target();
    assert.ok(c.y >= g(c.x, c.z) + 1.3 - 1e-9, `${g.name} ${yaw} ${pitch} ${dist}`);
    for (let k = 1; k <= 8; k++) { const u = k / 8; assert.ok(t.y + (c.y - t.y) * u >= g(t.x + (c.x - t.x) * u, t.z + (c.z - t.z) * u) - 1e-6); }
  }
});

test('aproximar baixa a inclinação e afastar levanta-a', () => {
  const r = mk(flat, { dist: 100, pitch: 0.9 }); const p0 = r.state.pitch;
  for (let i = 0; i < 5; i++) { r.zoom(-200, W / 2, H / 2, W, H); settle(r, 0.15); }
  assert.ok(r.state.pitch < p0);
  for (let i = 0; i < 12; i++) { r.zoom(200, W / 2, H / 2, W, H); settle(r, 0.15); }
  assert.ok(r.state.pitch > p0);
});

test('a câmara é determinista e só usa o tempo real que lhe dão (a pausa da simulação não a afeta)', () => {
  const run = () => { const r = mk(hill); r.zoom(-240, 900, 400, W, H); r.setInput({ x: 1, rot: 1 }); for (let i = 0; i < 90; i++) r.update(1 / 60); return JSON.stringify(r.state); };
  assert.equal(run(), run());
  const r = mk(); r.update(0); assert.deepEqual(r.state, mk().state);
});

test('mudar a distância à mão (testes, capturas) é respeitado e não é desfeito', () => {
  const r = mk(); r.state.dist = 40; r.update(1 / 60); settle(r, 0.5);
  assert.equal(r.state.dist, 40);
});
