# PR consolidation audit

Audit of the seven open PRs against the consolidated `main` (`7598658`).
No merges, closures, deletions or implementations are performed here.

## 1. Current state

### Main
- SHA: `759865848fa4f35dd463c4376047fd8f4fc93d95`
- Contains: benchmark lab (PR #52), movement fix (PR #54), convoy scenario (PR #57),
  G4 stage 1 (PR #59) and stage 2 (PR #61), preparation components.

### Open PRs

| PR | Branch | Head SHA | Base | Draft | State |
|---|---|---|---|---|---|
| #43 | docs/b3-m2-continuous-campaign-plan | b91aad1 | main (old) | yes | OPEN |
| #53 | tools/tactical-benchmark-g1.5a | b5c3926 | feature/guerrilla-g1 (stale) | yes | OPEN |
| #55 | tools/ambush-preparation-benchmark-design | 2b36371 | main (old) | yes | OPEN |
| #58 | design/g4-ambush-planner | f691373 | main (old) | yes | OPEN |
| #59 | feature/g4-ambush-planner-stage1 | cf8d851 | main (old) | yes | OPEN |
| #60 | tools/convoy-benchmark | 84dde12 | main | yes | OPEN |
| #61 | feature/g4-ambush-planner-stage2-slice | cba9d7b | feature/g4-ambush-planner-stage1 | yes | OPEN |

## 2. PR #60 positive control review (commit d11af3b)

The positive control (`tests/convoy-positive-control.test.mjs`) demonstrates:
- Immobilise ÔåÆ pickup ÔåÆ withdraw command sequence completes.
- 0 cargo secured: the carrier withdraws before reaching an exit with cargo.
- Root cause: agent timing (premature withdrawal), not simulator defect.
- Codex G4 Stage 2 confirmed capture is possible with precise timing (seed 2, 115 s signal).

Verdict: the positive control validates command acceptance and battle completion,
but does not demonstrate cargo extraction. This is a diagnostic finding, not a blocker
for merging the benchmark tooling.

## 3. PR #60 readiness

PR #60 is ready for independent review. All requested corrections are addressed:
- concentrated-attack fixed (attacks escorts, no cargo destruction).
- Report stale text removed.
- Stuck groups audited (329 occurrences, categorized).
- Convoy command audit (issued/accepted/refused/reasons).
- Simulator vs agent separation documented.
- Positive control created and passing.
- 14 benchmark tests pass; smoke 429; full suite 839 pass.

## 4. PR #53 vs PR #60 ÔÇö exclusive work

PR #53 (O Vau benchmark integration) is based on a stale branch. Its exclusive work
not preserved in main or #60:

| Exclusive file | Status | Recommendation |
|---|---|---|
| `tools/tactical-benchmark/diagnose.mjs` | Not on main | Cherry-pick into #60 or archive |
| `docs/tactical/vau-movement-diagnostics.md` | Not on main | Archive as diagnostic reference |
| `tests/vau-movement.test.mjs` | On main (via #54) | Already preserved |
| `docs/tactical/tactical-benchmark-o-vau.md` | On main? No | Archive as baseline report |

Recommendation: cherry-pick `diagnose.mjs` and `vau-movement-diagnostics.md` into #60
before merge, or archive them in a `docs/tactical/archive/` directory.

## 5. Reusable components from PRs #59 and #61

### From PR #59 (stage 1)
- `src/tactical/preparation/geometry.js` ÔÇö spatial helpers (reusable).
- `src/tactical/preparation/plan.js` ÔÇö plan data model (reusable).
- `src/tactical/preparation/vau.js` ÔÇö Vau-specific preparation (reusable).
- `tests/tactical-preparation.test.mjs` ÔÇö 230 tests (reusable).

### From PR #61 (stage 2)
- `src/tactical/preparation/live.js` ÔÇö live session integration (reusable).
- `src/tactical/preparation/session.js` ÔÇö session wrapper (reusable).
- `proto/g4-planner-ui.js` ÔÇö planner UI (reusable with redesign).
- `src/i18n/catalogs/*/tactical.js` ÔÇö i18n strings (reusable).
- `tools/e2e-tactical-g4-planner.mjs` ÔÇö E2E tool (reusable).

These components are decoupled from the G4 game design and can be reused in a
future prototype regardless of the final gameplay direction.

## 6. Archiving strategy for docs PRs (#43, #55, #58)

### PR #43 ÔÇö B3/M2 continuous campaign plan
- Content: docs only (campaign plan, M2 refinements).
- Archive as: `docs/archive/b3-m2-continuous-campaign-plan.md`.
- No code dependencies. Safe to freeze.

### PR #55 ÔÇö Ambush preparation benchmark design
- Content: docs only (design document).
- Archive as: `docs/archive/ambush-preparation-benchmark-design.md`.
- References PR #52 benchmark lab; superseded by the G1.5b convoy benchmark.
- Safe to freeze.

### PR #58 ÔÇö G4 ambush planner game design
- Content: docs only (game design proposal, acceptance criteria).
- Archive as: `docs/archive/g4-ambush-planner-design.md`.
- The G4 design was rejected (2/10 user rating). Archive preserves the work
  for future reference without implying endorsement.
- Safe to freeze.

Archiving method: copy the doc to `docs/archive/` on a new branch, then close the PR
as "not planned" with a comment pointing to the archive location.

## 7. Final recommendation table

| PR | Recommendation | Rationale |
|---|---|---|
| #43 | **Freeze** (docs) | Campaign plan docs; no code. Archive to docs/archive/. |
| #53 | **Freeze** (cherry-pick diagnose.mjs first) | O Vau benchmark superseded by #60. Preserve diagnose.mjs + diagnostics doc. |
| #55 | **Freeze** (docs) | Preparation design; superseded. Archive. |
| #58 | **Freeze** (docs) | G4 game design rejected (2/10). Archive for reference. |
| #59 | **Correct** (then merge later) | Preparation components are reusable. Fix base to main, rebase, re-review. |
| #60 | **Correct** (merge after review) | Convoy benchmark complete. Address any remaining review findings. |
| #61 | **Freeze** (extract reusable components) | G4 playable slice rejected. Extract preparation/, i18n, e2e tools to a reusable library. |

## 8. Proposed next steps

1. Cherry-pick `diagnose.mjs` and `vau-movement-diagnostics.md` from #53 into #60.
2. Archive docs from #43, #55, #58 to `docs/archive/`.
3. Extract reusable components from #59/#61 into `src/tactical/preparation/` on main.
4. Leave #53, #58, #61 open but marked as "superseded" with archive pointers.
5. Keep main stable (no merges without approval).
6. Begin new gameplay experimentation phase focused on fun/engagement.
