// G1.5a.1 — a câmara de diorama do Vau: lógica pura (sem DOM nem Three.js), para se poder testar. Zoom ao cursor (o ponto do
// terreno sob o rato fica sob o rato), arrasto que «agarra» o chão, velocidade de deslocação proporcional à distância, inclinação
// que acompanha o zoom, limites do campo e câmara que nunca fica dentro do relevo. Suavização curta e sem inércia: a câmara
// responde de imediato e assenta em poucas centenas de milissegundos. Não importa nada da simulação: o que o bando vê não depende dela.

/** Afinação da câmara. */
export const CAMERA = {
  minDist: 9, maxDist: 240,          // m do alvo à câmara
  minPitch: 0.3, maxPitch: 1.42,     // rad de inclinação (0 = horizontal)
  fov: 36,                           // graus (vertical)
  margin: 20,                        // m além do campo a que o alvo pode ir
  clearance: 1.3,                    // m mínimos entre o raio da câmara ao alvo e o chão
  look: 0.8,                         // m acima do chão para onde a câmara olha
  zoomStep: 0.0016,                  // por unidade de deltaY da roda
  zoomTau: 0.07,                     // s: suavização do zoom
  panTau: 0.05, rotTau: 0.05,        // s: suavização das teclas
  panSpeed: { base: 6, perDist: 0.42, fast: 2 },   // m/s = base + perDist × distância; ×fast com Shift
  rotSpeed: 1.6,                     // rad/s com Q/E
  pitchFollow: { near: 0.5, far: 1.1, from: 18, to: 190 },   // inclinação «natural» em função da distância (perto: rasante)
};

const clamp = (v, a, b) => Math.max(a, Math.min(b, v));
const lerp = (a, b, t) => a + (b - a) * t;

/**
 * Cria o controlo da câmara. `ground(x, y)` é a altura do chão; `bounds` = { w, h } do campo.
 * Estado público em `rig.state`: { tx, ty, dist, yaw, pitch } (x e y do campo; o ecrã guarda-o e pode alterá-lo diretamente).
 */
export function createRig({ ground, bounds, cfg = CAMERA, state = {} }) {
  const s = { tx: bounds.w / 2, ty: bounds.h / 2, dist: 110, yaw: 0.4, pitch: 0.85, ...state };
  const goal = { dist: s.dist, anchor: null };
  const input = { x: 0, y: 0, rot: 0, fast: false }, vel = { x: 0, y: 0, rot: 0 };
  let grab = null, lastDist = s.dist;

  const view = { shift: 0 };   // px que o alvo sobe no ecrã: a barra de baixo tapa parte do campo
  const autoPitch = d => lerp(cfg.pitchFollow.near, cfg.pitchFollow.far, clamp((d - cfg.pitchFollow.from) / (cfg.pitchFollow.to - cfg.pitchFollow.from), 0, 1));
  const clampState = () => {
    s.tx = clamp(s.tx, -cfg.margin, bounds.w + cfg.margin); s.ty = clamp(s.ty, -cfg.margin, bounds.h + cfg.margin);
    s.dist = clamp(s.dist, cfg.minDist, cfg.maxDist); s.pitch = clamp(s.pitch, cfg.minPitch, cfg.maxPitch);
  };
  const target = () => ({ x: s.tx, y: ground(s.tx, s.ty) + cfg.look, z: s.ty });
  /** Posição da câmara (x, y para cima, z do campo): a do orbitar, levantada o necessário para não atravessar o relevo. */
  function position() {
    const t = target(), cp = Math.cos(s.pitch);
    const c = { x: t.x + Math.sin(s.yaw) * cp * s.dist, y: t.y + Math.sin(s.pitch) * s.dist, z: t.z + Math.cos(s.yaw) * cp * s.dist };
    let need = ground(c.x, c.z) + 2.5;
    for (let k = 1; k <= 16; k++) {   // nenhum ponto do raio alvo → câmara pode ficar dentro do chão
      const u = k / 16, x = t.x + (c.x - t.x) * u, z = t.z + (c.z - t.z) * u;
      need = Math.max(need, t.y + (ground(x, z) + cfg.clearance - t.y) / u);
    }
    c.y = Math.max(c.y, need);
    return c;
  }
  /** Raio (origem e direção) para um ponto do ecrã de `W × H` px. */
  function ray(px, py, W, H) {
    const c = position(), t = target(), tan = Math.tan(cfg.fov * Math.PI / 360);
    let fx = t.x - c.x, fy = t.y - c.y, fz = t.z - c.z; const fl = Math.hypot(fx, fy, fz); fx /= fl; fy /= fl; fz /= fl;
    let rx = -fz, rz = fx; const rl = Math.hypot(rx, rz); rx /= rl; rz /= rl;                // direita = frente × cima(0,1,0)
    const ux = -rz * fy, uy = rz * fx - rx * fz, uz = rx * fy;                               // cima = direita × frente
    const nx = 2 * px / W - 1, ny = 1 - 2 * (py + view.shift) / H, ax = nx * tan * (W / H), ay = ny * tan;
    const dx = fx + rx * ax + ux * ay, dy = fy + uy * ay, dz = fz + rz * ax + uz * ay, dl = Math.hypot(dx, dy, dz);
    return { o: c, d: { x: dx / dl, y: dy / dl, z: dz / dl } };
  }
  /** O ponto do chão sob um ponto do ecrã ({x, y} do campo e altura h), seguindo o raio pelo relevo; null se aponta ao céu. */
  function pick(px, py, W, H) {
    const { o, d } = ray(px, py, W, H);
    let prev = 0;
    for (let t = 0; t < 1100; t += 1.5) {
      const x = o.x + d.x * t, z = o.z + d.z * t;
      if (o.y + d.y * t <= ground(x, z)) {
        let a = prev, b = t;
        for (let k = 0; k < 16; k++) { const m = (a + b) / 2; if (o.y + d.y * m <= ground(o.x + d.x * m, o.z + d.z * m)) b = m; else a = m; }
        return { x: o.x + d.x * b, y: o.z + d.z * b, h: o.y + d.y * b };
      }
      prev = t;
    }
    return null;
  }
  /** Aplica uma distância nova mantendo o ponto-âncora do terreno sob o cursor. */
  function applyDist(nd) {
    const old = s.dist, a = goal.anchor;
    nd = clamp(nd, cfg.minDist, cfg.maxDist);
    s.pitch += autoPitch(nd) - autoPitch(old);   // aproximar baixa a inclinação, afastar levanta-a (a tecla de inclinação soma-se)
    if (a) { const k = nd / old; s.tx = a.x + (s.tx - a.x) * k; s.ty = a.y + (s.ty - a.y) * k; }
    s.dist = nd; clampState();
    if (a) for (let i = 0; i < 3; i++) { const p = pick(a.px, a.py, a.W, a.H); if (!p) break; s.tx += a.x - p.x; s.ty += a.y - p.y; clampState(); }
    lastDist = s.dist;
  }

  return {
    state: s, goal, input, view,
    target, position, ray, pick, autoPitch,
    /** Roda do rato: `deltaY` (com `mode` 0 px, 1 linhas, 2 páginas) em (px, py) de um ecrã W × H: o zoom vai para o cursor. */
    zoom(deltaY, px, py, W, H, mode = 0) {
      const f = Math.exp(clamp(deltaY * (mode === 1 ? 16 : mode === 2 ? 100 : 1), -400, 400) * cfg.zoomStep);
      goal.dist = clamp((Math.abs(goal.dist - s.dist) < 1e-6 ? s.dist : goal.dist) * f, cfg.minDist, cfg.maxDist);
      const p = pick(px, py, W, H);
      goal.anchor = p ? { x: p.x, y: p.y, px, py, W, H } : null;
    },
    /** Arrastar o chão: o ponto sob o cursor no início do gesto fica sob o cursor. */
    grabStart(px, py, W, H) { const p = pick(px, py, W, H); grab = p ? { x: p.x, y: p.y } : null; goal.anchor = null; goal.dist = s.dist; },
    grabMove(px, py, W, H) {
      if (!grab) return;
      for (let i = 0; i < 4; i++) {   // o relevo muda com a câmara: itera até o ponto assentar sob o cursor
        const p = pick(px, py, W, H); if (!p) return;
        s.tx += grab.x - p.x; s.ty += grab.y - p.y; clampState();
      }
    },
    grabEnd() { grab = null; },
    rotate(da) { s.yaw += da; },
    tilt(dp) { s.pitch = clamp(s.pitch + dp, cfg.minPitch, cfg.maxPitch); },
    /** Teclas: x (+ direita), y (+ frente), rot (+ anti-horário), fast (Shift). */
    setInput(i) { Object.assign(input, { x: 0, y: 0, rot: 0, fast: false }, i); },
    /** Centra (de imediato) num ponto do campo, e opcionalmente muda a distância. */
    focus(x, y, dist) { s.tx = x; s.ty = y; if (dist) { s.dist = clamp(dist, cfg.minDist, cfg.maxDist); goal.dist = s.dist; } goal.anchor = null; clampState(); lastDist = s.dist; },
    speed: dist => cfg.panSpeed.base + cfg.panSpeed.perDist * dist,
    /** Avança `dt` segundos reais (a câmara não depende do tempo da simulação nem da pausa). */
    update(dt) {
      if (s.dist !== lastDist) { goal.dist = s.dist; goal.anchor = null; lastDist = s.dist; }   // alguém mexeu na distância diretamente
      if (Math.abs(Math.log(goal.dist / s.dist)) > 5e-4) applyDist(s.dist * Math.pow(goal.dist / s.dist, 1 - Math.exp(-dt / cfg.zoomTau)));
      else { if (goal.dist !== s.dist) applyDist(goal.dist); goal.anchor = null; }
      const ka = 1 - Math.exp(-dt / cfg.panTau), kr = 1 - Math.exp(-dt / cfg.rotTau);
      vel.x += (input.x - vel.x) * ka; vel.y += (input.y - vel.y) * ka; vel.rot += (input.rot - vel.rot) * kr;
      if (Math.abs(vel.x) < 1e-3 && !input.x) vel.x = 0;
      if (Math.abs(vel.y) < 1e-3 && !input.y) vel.y = 0;
      if (Math.abs(vel.rot) < 1e-3 && !input.rot) vel.rot = 0;
      if (vel.x || vel.y) {
        const v = (cfg.panSpeed.base + cfg.panSpeed.perDist * s.dist) * (input.fast ? cfg.panSpeed.fast : 1) * dt, c = Math.cos(s.yaw), n = Math.sin(s.yaw);
        s.tx += (vel.x * c - vel.y * n) * v; s.ty += (-vel.x * n - vel.y * c) * v; clampState();
      }
      if (vel.rot) s.yaw += vel.rot * cfg.rotSpeed * dt;
    },
  };
}
