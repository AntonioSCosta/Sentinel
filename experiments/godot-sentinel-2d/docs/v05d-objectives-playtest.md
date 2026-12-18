# V0.5D — Objective trials

Two optional free-play scenarios in Hybrid Combat. The original O Vau, Mountain Pass, Equites trial and campaign encounters keep their existing victory rules.

## O Vau — Supply Raid

Capture the supply cart using the existing capture interaction, then withdraw Viriato and at least four companions at the marked withdrawal point. A secured cart is required before Viriato can extract. In Mode B, extracting Viriato automatically returns command to Mode A so the remaining squads can withdraw. Losing Viriato, losing the supplies, or missing the 180-second deadline fails the raid. Killing every Roman does not replace the objective. This trial uses the existing capture state; physical cargo carrying and campaign inventory rewards are not implemented.

## Mountain Pass — Hold the Neck

Control the marked circle for 40 cumulative seconds within a 180-second deadline. At least five living, steady Lusitanians must be inside, with no steady Romans present. Contested or undermanned time pauses the timer. The Roman assault actively advances toward the circle. Use defensive orders and regroup in the circle after breaking the assault; do not chase routed enemies away from the objective. Defeating every Roman does not waive the holding requirement.

## Testing

Select each scenario, then choose Mode A or B. Read the changing mission status on the HUD and its corresponding ground marker. Compare a successful objective against a failed attempt. `tools/test_missions.gd` checks scenario selection, mission HUD, objective rules, resets, deadline and legacy isolation. `tools/test_hold_playthrough.gd` exercises the full hold scenario with player orders. The Equites test also covers interrupted charge windup. Remaining balance, visual readability and gameplay feel require a human playtest before campaign integration.
