# Claude Code Game Studios — Godot switch (for `integration/godot-battle-1`)

**Status:** prepared, not applied. `main` stays on `engine.name: Web` until the Godot
project is integrated. Apply this in the integration branch, in the same PR that brings
the project in, and read it against the approved ADR and integration plan (neither was
visible when this was written; reconcile any difference in their favour).

## 1. `project.yaml`

Replace the `engine:` and `specialists:` blocks and the `naming:` block; keep `modes`
and `updates` as they are (`rigor: minimal`, `automation: guided`, `updates.check: false`).

```yaml
engine:
  name: Godot
  version: "4.7"            # experiments/godot-tribola/project.godot
  language: GDScript
  rendering: "Forward+"     # forward_plus in project.godot
  code_root: experiments/godot-tribola   # confirm the final path in the integration branch
  # physics: not stated in the experiment; set only after checking the project

platform:                    # key names checked against effects-map.md
  targets: [PC]
  cert_tier: steam

specialists:
  code: godot-gdscript-specialist
  shader: godot-shader-specialist
  ui: godot-specialist
  additional: [character-animation-specialist]

naming:
  classes: PascalCase
  variables: snake_case
  constants: SCREAMING_SNAKE
  signals: past_tense
  files: snake_case
  scenes: snake_case
```

- **Stage (target):** `Pre-Production`, subject to `/gate-check`. The framework has no "prototype" value. The closest to prototype / vertical
  slice is `Pre-Production` (that is where `/vertical-slice` runs). `project.yaml` says
  `Concept`; the framework wants `/gate-check` to move it, so run that rather than
  hand-editing, or correct it by hand once as an acknowledged exception.
- **Commands:** keep `npm test` / `npm run smoke` for the legacy JS code. Add the Godot
  test and smoke commands only when the project has them (`engines.tsv` suggests gdUnit4
  and `godot --headless --quit-after 5`; neither is confirmed for Sentinel).

## 2. Files to bring or regenerate

| File | Action |
|------|--------|
| `docs/engine-reference/godot/` | Take from `experiment/godot-combat` (Godot 4.7 pin). Do not re-pin. |
| `docs/engine-reference/web/VERSION.md` | Already split into main (Godot) and legacy (JS). Move the Godot rows to `godot/VERSION.md` and leave a legacy-only file. |
| `.claude/docs/technical-preferences.md` | Update Engine/Language/Rendering; keep the JS line labelled legacy. |
| `CLAUDE.md` | Change the "Technology Stack" block to Godot main + JS legacy. Keep the Graphify section untouched. |

## 3. Keep as legacy (do not delete)

JavaScript, three.js ^0.160.0, Rapier, `src/campaign*`, `src/tactical/`, the legacy
chapters and `npm test`. `engine.code_root` points at Godot, so skills that default to
`src/` need an explicit path when working on the JS side.

## 4. Checks after applying

```bash
bash .claude/scripts/project-state.sh --stage
bash .claude/scripts/agent-check.sh
```

Then, in a new Claude Code session at the repo root, confirm session start reports
`Godot` and that `/code-review` routes to `godot-gdscript-specialist`. Do not start
any workflow that changes the game as part of this check.

## 5. Rollback

`git revert` the integration commit that touched `project.yaml`, or restore the
`engine:` / `specialists:` / `naming:` blocks from `main`.
