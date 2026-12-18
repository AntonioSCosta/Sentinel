# V0.8 — Campaign consolidation
     
This checkpoint extends V0.7 on the experimental guerrilla branch. It uses the existing battles and playable Oxthraca rather than creating duplicate assets or replacing the campaign map.
     
## Battle closure
- Ordinary convoy battles no longer award victory simply because the cart was seized and four or fewer steady Romans remained.
- Supply Raid: the required extraction still secures supplies. If combatants remain on both sides, the player retains control and may fight or order the remaining allies to withdraw. The completed objective no longer expires.
- Hold the Neck: after the required uncontested hold time, defeat the remaining Roman assault or withdraw surviving allies. A completely lost defending force is not a victory. Explicit failure conditions before an objective is fulfilled still apply.
- Routed troops need not be hunted down; an orderly withdrawal is a valid conclusion even if Romans remain on the field. Mission HUD describes the next step.
     
## Village actions
- Request food: friendly or committed settlements may give four units from a surplus above their reserve. This costs four trust; three days between requests per village.
- Council: spend two food and two campaign hours for eight morale (capped by the existing morale system). At most once per company day and every three days per village. Hungry, fearful, collaborating, burnt or currently raided settlements refuse. Not offered when morale is already high.
- Trust and fear are visible on the contextual panel, and action tooltips expose the costs and refusal reasons. Existing recruit, trade, aid, rest, medicine and intelligence actions are retained. The campaign save stores cooldowns as optional dictionary fields.
     
## Oxthraca
Two Crossings now includes a ruin at cell (1, 4), northwest of Vau. It is an initial rumour, discovered immediately if already in sight; existing saves gain the map marker through the existing world-upgrade path. The historical location is uncertain, and this position is for the compact prototype map. The larger R2-H map is unchanged.
     
March to the ruin, choose Enter, use WASD/arrows to walk and E to inspect or leave by an exit. The existing location scene and authored scenario are reused. Loot/discoveries use the original location receipt contract; returning, loading and revisiting cannot grant a find twice. A fully explored playable location may still be revisited.
     
## Verification
Run `godot --headless --path . --script tools/test_campaign_consolidation.gd` from the Godot project. The test covers the objective closure rules, new village actions and cooldown persistence, actual campaign navigation to Oxthraca, the playable scene handoff, discovery rewards, return and revisit.
