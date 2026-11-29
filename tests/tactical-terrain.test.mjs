// Terreno dos campos táticos (G1.5): a grelha pré-calculada de «O Vau» é determinista, usa só aritmética exata, e o
// relevo, o granito e a vegetação têm as consequências táticas que o mapa promete (linha de vista, velocidade, passagem).
import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import { createHash } from 'node:crypto';
import { makeVau, vauDef, VAU_SCALES } from '../src/tactical/maps/vau.js';
import { bakeMap, KINDS } from '../src/tactical/terrain.js';

const hashGrid = m => createHash('sha256').update(Buffer.from(m.grid.height.buffer)).update(Buffer.from(m.grid.kind.buffer)).digest('hex').slice(0, 16);
const vau = makeVau('240');

test('a mesma definição dá sempre a mesma grelha (alturas e tipos), nas duas escalas', () => {
  for (const scale of Object.keys(VAU_SCALES)) assert.equal(hashGrid(makeVau(scale)), hashGrid(bakeMap(vauDef(VAU_SCALES[scale]))), scale);
});

test('a pré-calculação não usa funções cujos últimos bits variam entre motores de JavaScript', () => {
  for (const f of ['src/tactical/terrain.js', 'src/tactical/maps/vau.js']) {
    const src = fs.readFileSync(new URL(`../${f}`, import.meta.url), 'utf8').split('\n').filter(l => !/^\s*(\/\/|\*|\/\*\*)/.test(l)).join('\n');
    assert.doesNotMatch(src, /Math\.(hypot|exp|pow|log|sin|cos|tan)\b/, f);
  }
});

test('a grelha cobre o campo de 240 × 180 m e a margem do diorama, com os tipos de terreno do desenho', () => {
  assert.equal(vau.w, 240); assert.equal(vau.h, 180);
  assert.ok(vau.margin > 0 && vau.x0 === -vau.margin);
  const present = new Set(vau.grid.kind);
  for (const k of ['prado', 'urze', 'souto', 'sobreiral', 'granito', 'agua', 'vau', 'estrada', 'trilho', 'socalco', 'clareira']) assert.ok(present.has(KINDS[k].id), k);
  const { ford } = vau.def;
  assert.equal(vau.kindNameAt(ford.x, ford.y), 'vau');
  const p = vau.def.roadAt(60);
  assert.equal(vau.kindNameAt(p.x, p.y), 'estrada');
});

test('relevo: a estrada desce da garganta ao vau; o vau é o ponto baixo do caminho', () => {
  const d = vau.def, at = a => { const p = d.roadAt(a); return vau.heightAt(p.x, p.y); };
  assert.ok(at(10) > at(d.fordAlong) + 15, 'a garganta fica bem acima do vau');
  assert.ok(at(d.roadLength - 10) > at(d.fordAlong) + 8, 'a saída a leste sobe outra vez');
});

test('linha de vista: a crista e os taludes da garganta tapam; a encosta de urze vê o vau', () => {
  const d = vau.def, f = d.ford;
  assert.equal(vau.los(d.roadAt(10), f), false, 'da garganta não se vê o vau');
  assert.equal(vau.los({ x: d.ridge[2].x, y: 2 }, f), false, 'atrás da crista não se vê o vau');
  assert.equal(vau.los({ x: d.ridge[2].x, y: d.ridge[2].y + 22 }, f), true, 'da encosta de urze vê-se o vau');
  assert.equal(vau.los({ x: f.x - 6, y: f.y + 4 }, { x: f.x + 8, y: f.y - 3 }), true, 'na clareira do vau vê-se');
});

test('o terreno muda o movimento e a proteção: vau e souto atrasam, granito não se atravessa, souto protege e esconde', () => {
  assert.ok(KINDS.vau.speed < KINDS.prado.speed && KINDS.souto.speed < KINDS.prado.speed && KINDS.trilho.speed > KINDS.prado.speed);
  assert.equal(KINDS.granito.passable, false);
  assert.ok(KINDS.souto.cover === 1 && KINDS.souto.conceal === 1 && KINDS.urze.cover === 0 && KINDS.urze.conceal > 0);
  const { ford } = vau.def;
  assert.equal(vau.speedAt(ford.x, ford.y), KINDS.vau.speed);
});
