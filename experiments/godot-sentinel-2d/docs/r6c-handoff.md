# R6C handoff: item artwork and merchants

For whoever integrates the artwork. Everything here was read from the code of R6B. Paths are relative to
`experiments/godot-sentinel-2d`. The artwork itself is made elsewhere; this says where it goes and what must not change.

## Item ids

These are all of them. Do not add, rename or merge any.

| Group | Ids | Numbers live in |
| --- | --- | --- |
| weapon | `falcata`, `lanca`, `funda`, `azagaia`, `gladius`, `pilum` | `data/campaign/world_rules.json › items` |
| shield | `caetra`, `scutum` | same |
| armour | `pele`, `cota` | same |
| material | `timber`, `straw` | `world_rules.json › materials` |
| works | `stakes` (palisade), `fire_roll` (straw ball) | `world_rules.json › works` |
| food | `food` | counted in rations, prices in `micro.json › market` |

`gladius`, `pilum`, `scutum` and `cota` are Roman (`"roman": true`). There is no helmet, clothing or accessory slot: a warrior has
`weapon`, `shield` and `armor`. Names and descriptions come from `strings.json` (`item.<id>`), English and pt-PT.

A piece of equipment also has its own number (`i014`, for example). The save, the drag and the `equip` order use that number, never the
kind. Artwork is chosen by kind.

## Where a picture goes

`data/campaign/looks.json › goods`, one row for each id:

```json
"falcata": {"icon": "res://assets/ui/items/falcata.png", "mark": "blade"}
```

- `icon`: path of the texture. All are empty today. The folder `assets/ui/items/` is a **suggestion** and does not exist yet; any
  `res://` path works.
- `mark`: the drawn sign used while there is no picture (`ActionIcons.MASKS`). Keep it.
- Only appearance goes in this file. No power, weight, price or slot.
- Commit the `.import` file next to each picture. Without it the picture is missing in an exported game.

## How it is loaded

`GoodsLook.icon(id)` in `scripts/campaign/view/goods_look.gd` returns a `Texture2D`.

| Case | Result |
| --- | --- |
| `icon` filled and the file imported | that texture, cached by the engine |
| `icon` empty, or the file missing | the drawn sign in `mark` (20×16 px) |
| unknown id | the "path" sign; never null, never an error |

It loads on the main thread the first time. The rows are read once, so changing `looks.json` needs a restart.

## Where it shows, and sizes

The interface is laid out at 1600×900 and scaled to the window.

| Place | Code | Today | Slot |
| --- | --- | --- | --- |
| Trade window | `trade_panel.gd`, `_line` | picture and name | 22×20 px |
| Stores → *For the next battle* | `company_panel.gd`, `_good` | picture and name | 22×22 px |
| Stores → spare arms | `company_panel.gd`, about line 559 | name only | no slot yet, name column 150 px |
| Warrior → weapon, shield, armour | `company_panel.gd`, `_kit` | name only | box about 213 px wide |
| Warrior → shelf of spare pieces | `company_panel.gd`, `_shelf` | name and count | button in a wrapping row |
| Picture under the pointer while dragging | `company_panel.gd`, `_drag_item` | name on a small panel | free |

- **The project draws all textures with the nearest-pixel filter.** A large picture squeezed into 22 px will look broken. Either supply
  small versions drawn for that size, or give that `TextureRect` a linear filter with mipmaps and turn mipmaps on in the import.
- Transparent background, item centred, readable on the dark panel (`#1d1b16`, roughly).
- Pages have no room to spare in height: the company window is 800 px, and a page that grows out of it fails
  `test_management`. The Stores page already did so once in R6B.
- To add a picture to the last four places, call `GoodsLook.icon(kind)`. Do not read `looks.json` from a panel.

## Drag and drop: keep as it is

- The dragged data is `{"item": <piece number>, "slot": <slot>, "from": <warrior or "">}`. `_fits` compares slots;
  dropping sends `equip` or `unequip` to the campaign, which decides.
- Tests find the controls by name and by their `slot` and `man` metadata: `Slot_weapon`, `Slot_shield`, `Slot_armor`, `Change_<slot>`,
  `Shelf`, `Piece_<kind>`, `Row_<good>`, `<good>_p1`, `<good>_m1`, `N_<good>`. Keep the names.
- A `TextureRect` placed inside a box catches the mouse. Set `mouse_filter = MOUSE_FILTER_PASS` or `IGNORE`, or
  dragging stops working on top of the picture.

## Merchants

### What was wrong

Merchants looked like soldiers because they **were** soldiers: the map drew the Roman standard and a swordsman with falcata and shield. That
was a mistake in R6B, not missing artwork. It now uses civilians that already existed in the game (left: before; right: now).

![Before and after](r6b-validation/merchant-before-after.png)

### How they are drawn

`map_view.gd › _draw_parties`, branch `merchant`: an ox with two baskets (`people32.png` row `boi`, `basket.png`), the merchant
(`civil32.png`, row `anciao`: cloak and staff) and a porter (`carregador`: a sack). They walk, turn and stand with the same code as
everybody else. There is no portrait and no picture of the merchant in the trade window. Both merchants look the same.

Merchants are defined in `data/campaign/micro.json › market.merchants` (`boutius`, `reburrus`): men, days, silver and goods. That file
is for the rules; **do not put appearance there**.

### What to make

| | |
| --- | --- |
| Sheet | same layout as `civil32.png`: cell 72×56 px, figure 32 px tall, feet 3 px above the bottom of the cell, facing right, transparent |
| Columns | 0–7 walk, 8 and 11 stand, 9–10 work (for a merchant: showing goods) |
| Rows | 4 looks for each role |
| Drawn at | about 0.6 of that size on the map, so the **outline** must say "merchant" at about 20 px |
| Figures | a merchant, a porter, and a pack animal with its load drawn on it (mule or donkey; the ox is a stand-in) |

- **Dress:** wool tunic to the knee, belt, hooded cloak (*sagum*), leather shoes or bare feet, felt or straw hat if wanted. Undyed, brown, rust,
  dull green. A brooch or a better cloth for the merchant than for the porter.
- **Carry:** sacks, baskets, wineskins, rolled hides, a staff, a small balance or purse.
- **Avoid:** shield, helmet, sword, spear, mail, red military cloak, standards, and metal highlights that read as weapons at small
  size. Also turbans, coins on strings or medieval packs.
- **Tell them apart:** Boutius sells straw, hides and slings (rural, poorer). Reburrus sells arms and the one mail shirt (better dressed, goods
  wrapped, nothing drawn).
- Not to be confused with *travellers* (`assets/region/travellers.png`), who are farmers on foot with no animal, nor with Roman convoys, which
  have a cart.

These clothes are a cautious reading for western Iberia in the 2nd century BC, not checked against a named source here. Verify before calling it
historical.

### Where to connect it

1. Draw into a new row of the `civil.js` generator (`tools/vau_art/`, run `node civil.js`), or add a separate sheet with the same cells.
2. Add the row to `VauArt.CIVIL_ROW`.
3. Change the row names in the `merchant` branch of `_draw_parties`. Nothing in the simulation or in the save changes.

## Tests that must stay green

Run each with `--headless --path . -s res://tools/<file>`:

- `test_trade.gd`: every good has a row and a picture or sign; every name in both languages
- `test_integrity.gd`: nothing is created, lost or duplicated
- `test_drag_kit.gd`, `test_company.gd`, `test_management.gd`: dragging, boxes, pages that fit
- `tests/campaign/run_tests.gd` with `--script`

Then, in a window, look at the pictures of `capture_trade.gd -- --only=merchant --out=<folder>` and
`capture_campaign.gd -- --only=navigation --out=<folder>` (every window at four resolutions).
