// Benchmark of the CURRENT Three.js Vau, comparable to the Godot benchmark mode: the same battle (seed 1, the scripted
// band policy of export-vau.mjs), the same five cameras (shots.json) and the 'media' quality, HUD hidden, no view offset.
// Serve the repository root and open /experiments/godot-vau/bench/three-bench.html?frames=600 (see docs/godot/vau-live.md).
// three-bench.html loads the production page into the same window; this runner drives it through its public test hook
// (window.__proto). The game is not modified.
const q = new URLSearchParams(location.search);
const FRAMES = Number(q.get('frames') || 600), WARM = Number(q.get('warm') || 120);
const shots = await (await fetch('experiments/godot-vau/bench/shots.json')).json();
const w = window;
const out = document.createElement('div');
out.style.cssText = 'position:fixed;left:12px;top:12px;z-index:99999;white-space:pre;background:rgba(0,0,0,.75);color:#eee;padding:10px;font:14px monospace;display:none';
document.body.appendChild(out);
while (!w.__proto) await new Promise(r => setTimeout(r, 200));
await new Promise(r => setTimeout(r, 1500));
const status = t => { out.style.display = 'block'; out.textContent = t; };
status('starting the battle…');
w.document.getElementById('start').click();
const p = w.__proto; p.ui.paused = true;
let signalled = false, step = 0;
const advance = target => {   // the band policy of export-vau.mjs, step for step
  const s = p.ui.session, b = s.battle;
  while (b.t < target - 1e-6 && !b.over) {
    p.run(0.1); step++;
    const vis = s.visibleIds();
    if (!signalled && vis.includes('vanguarda')) { s.order({ type: 'sinal' }); signalled = true; }
    if (signalled && step % 20 === 0) for (const g of b.groups) if (g.side === 'lusitanos' && g.left === null && g.state === 'ativo') {
      const foes = b.groups.filter(o => o.side === 'romanos' && o.left === null && o.state === 'ativo' && vis.includes(o.id));
      const t = foes.sort((a, c) => Math.hypot(a.x - g.x, a.y - g.y) - Math.hypot(c.x - g.x, c.y - g.y))[0];
      if (t) s.order({ group: g.id, type: 'atacar', target: t.id });
    }
  }
  p.ui.paused = true;
};
const measure = async (warm, frames) => { const raf = () => new Promise(r => requestAnimationFrame(r)); for (let i = 0; i < warm; i++) await raf(); const a = []; let last = performance.now(); for (let i = 0; i < frames; i++) { await raf(); const n = performance.now(); a.push(n - last); last = n; } return a; };
const stats = a => { const b = [...a].sort((x, y) => x - y), pick = k => b[Math.min(b.length - 1, Math.round(k * (b.length - 1)))]; const mean = b.reduce((x, y) => x + y, 0) / b.length; return { mean, p50: pick(0.5), p95: pick(0.95), p99: pick(0.99), max: b[b.length - 1], n: b.length }; };
for (const e of document.body.querySelectorAll('*')) { const c = document.getElementById('view'); if (e === c || e === out || e.contains(c) || c.contains(e) || e.tagName === 'SCRIPT') continue; e.style.visibility = 'hidden'; }
const results = {};
for (const s of shots) {
  status(`advancing the battle to t=${s.t}…`); await new Promise(r => setTimeout(r, 0));
  advance(s.t);
  status(`warming up ${s.name}…`);
  const v = p.view; v.threeCamera.clearViewOffset(); v.rig.view.shift = 0; Object.assign(v.camera, s.cam); v.rig.goal.dist = s.cam.dist;
  // frames are timed inside the game's own window (its rAF and clock), not from this page
  const a = await measure(WARM, FRAMES);
  const fs = stats(a);
  results[s.name] = { t: s.t, frame_ms: fs, avg_fps: 1000 / fs.mean, ...v.info(), js_heap_mb: w.performance.memory ? Math.round(w.performance.memory.usedJSHeapSize / 1e5) / 10 : null };
  out.style.display = 'block'; out.textContent = `measuring… ${s.name} done`;
}
const meta = { engine: 'three.js', userAgent: navigator.userAgent, resolution: [w.innerWidth, w.innerHeight], devicePixelRatio: w.devicePixelRatio, quality: q.get('q') || 'media', frames: FRAMES, results };
let gl = null; try { const c = w.document.getElementById('view'), ctx = c.getContext('webgl2'), ext = ctx.getExtension('WEBGL_debug_renderer_info'); gl = ext ? ctx.getParameter(ext.UNMASKED_RENDERER_WEBGL) : ctx.getParameter(ctx.RENDERER); } catch {}
meta.gpu = gl;
window.__benchResult = meta;
out.textContent = `Three.js Vau benchmark — ${gl ?? 'unknown GPU'} — ${meta.resolution.join('x')} @ dpr ${meta.devicePixelRatio}\n` +
  Object.entries(results).map(([k, r]) => `${k.padEnd(12)} avg ${r.avg_fps.toFixed(1)} fps  p50 ${r.frame_ms.p50.toFixed(1)}  p95 ${r.frame_ms.p95.toFixed(1)}  p99 ${r.frame_ms.p99.toFixed(1)} ms  calls ${r.calls}  heap ${r.js_heap_mb} MB`).join('\n') + '\n\n(JSON downloaded as three-bench.json)';
const blob = new Blob([JSON.stringify(meta, null, 1)], { type: 'application/json' }), link = document.createElement('a');
link.href = URL.createObjectURL(blob); link.download = 'three-bench.json'; link.click();
