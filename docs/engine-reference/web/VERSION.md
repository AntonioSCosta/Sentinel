# Sentinel — Version Reference

Only what Sentinel actually uses. Read the installed version (`package.json`,
`project.godot`) before trusting a number here. LLM knowledge cutoff May 2025:
Godot 4.5+ APIs post-date it, check `docs/engine-reference/godot/` once that
folder lands on `main` (today it lives on the `experiment/godot-*` branches).

## Main stack — Godot (not yet on `main`)

| Item | Value | Source |
|------|-------|--------|
| Engine | Godot 4.7, Forward Plus, 3D | `experiments/godot-tribola/project.godot` (branch `experiment/godot-tribola`) |
| Language | GDScript | same |
| Target | Windows PC, Steam | AGENTS.md |

`project.yaml` still says Web until the Godot project is integrated; the switch
is described in `docs/ccgs/godot-integration.md`.

## Legacy stack — JavaScript (what `main` runs today)

| Item | Value | Source |
|------|-------|--------|
| Runtime | Native ES modules in the browser, no bundler | `index.html` |
| three.js | ^0.160.0, vendored in `vendor/three/` | `package.json` |
| Rapier | @dimforge/rapier3d-compat ^0.12.0, vendored in `vendor/rapier/` | `package.json` |
| Tests | `node --test` on Node 24 LTS (jsdom ^24.1.3) | `package.json`, AGENTS.md |
| Asset tools | @gltf-transform/* 4.5.1, meshoptimizer 1.3.0, sharp 0.35.5 | `package.json` |

Legacy systems kept working through the migration: first/third-person
chapters, `src/tactical/` simulation, strategic campaign (`src/campaign/`,
`src/campaign-map-3d/`).

Not used, so not pinned: Vite, TypeScript, Vitest, Phaser, PixiJS.
