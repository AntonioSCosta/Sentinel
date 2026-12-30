# SENTINEL — R7-B.1 Asset Catalogue, Provenance & Missing-Asset Specification

## 1. Reuse & Provenance Policy

To maintain strict visual coherence with SENTINEL's approved production 2D art direction (147 BC western Iberian Lusitanian Wars) without modifying any production files in `experiments/godot-sentinel-2d/`, R7-B.1 copies a curated set of **50 approved PNG sprites/textures**, **1 Iron-and-Earth UI 9-patch**, and **3 local font files** read-only into `experiments/godot-sentinel-world-r7/assets/reused/`.

- **Zero production modifications:** `experiments/godot-sentinel-2d/` remains 100% unmodified (`git diff origin/develop -- experiments/godot-sentinel-2d/` is empty).
- **Zero third-party unlicensed assets:** Every reused image and font comes directly from the repository's existing production assets (`experiments/godot-sentinel-2d/assets/`), preserving original perspective, lighting, palette, and provenance.
- **No AI concept-art placeholders:** Every screenshot in `docs/r7b1-evidence/after/` is captured live from Godot 4.7 rendering these exact assets.

---

## 2. Reused Visual Asset Inventory (50 PNGs + 3 Fonts)

### 2.1 Landscape, Trees, Rivers, Roads & Character Sheets (`assets/reused/vau/`)
Copied unmodified from `experiments/godot-sentinel-2d/assets/vau/` (O Vau art direction by Astra / SENTINEL production).

| Asset | Dimensions | Size | Usage in R7-B.1 |
| --- | ---: | ---: | --- |
| `meadow.png` | 320×256 | 56.8 KB | Tiled organic ground meadow base beneath shader macro-greenery variation |
| `oak.png` | 155×135 | 28.6 KB | Iberian oak canopy in valley and hill woodlands & scattered open countryside |
| `holm.png` | 165×109 | 26.0 KB | Holm-oak (*azinheira*) dominant in drier southern/central Iberian woods |
| `copper.png` | 108×92 | 15.5 KB | Warm russet/autumn-toned Iberian broadleaf accent tree |
| `pine.png` | 111×126 | 15.3 KB | Maritime/mountain pine in Herminius foothills and uplands |
| `fir.png` | 103×107 | 12.4 KB | High-elevation conifer on northern mountain slopes and passes |
| `poplar.png` | 65×101 | 11.1 KB | Slender riparian poplar placed along Rio Zêzere and Rio Côa banks |
| `scrub.png` | 49×28 | 2.6 KB | Understory brush along woodland clearings and riverbanks |
| `heather.png` | 48×25 | 2.6 KB | Upland Iberian heather (*urze*) on hill slopes and riverbanks |
| `rock.png` | 51×31 | 3.2 KB | Small field stones and moist riverbank rocks |
| `granite.png` | 66×41 | 4.9 KB | Beira granite outcrop boulders on slopes, foothills, and banks |
| `reed.png` | 25×26 | 1.3 KB | Riparian reed tufts hugging shallow water edges outside crossings |
| `shadow.png` | 128×64 | 5.8 KB | Soft directional ground shadow beneath trees, settlements, crops, and entities |
| `logs.png` | 39×22 | 1.8 KB | Timber stacks at woodland villages (Souto, Fonte) and logging POIs |
| `river.png` | 144×256 | 29.0 KB | Textured meandering river ribbon (UV-scrolled along Catmull-Rom spline) |
| `ford.png` | 192×80 | 4.2 KB | Shallow rock-strewn ford deck pinned to authoritative ford crossings |
| `bridge.png` | 144×56 | 2.8 KB | Oriented bridge deck pinned to authoritative Roman Via bridges |
| `road.png` | 256×80 | 17.7 KB | Dressed Roman military highway (*Via Romana*) ribbon |
| `trail.png` | 256×30 | 10.1 KB | Unpaved Iberian dirt track / rural path ribbon |
| `hut.png` | 91×74 | 10.5 KB | Supplemental Lusitanian thatched roundhouse for modular village clusters |
| `fire.png` | 24×17 | 1.0 KB | Campfire beside Viriato's halted company |
| `light.png` | 128×128 | 7.7 KB | Additive night hearth light halo inside settlements during dusk/night |
| `basket.png` | 22×18 | 0.9 KB | Trade goods pack overlaid on merchant pack oxen |
| `people32.png` | 864×2240 | 665.6 KB | Animated 72×56 sprite sheet: Viriato, Lusitanian warriors, Roman legionaries/centurions, pack oxen & supply carts |
| `civil32.png` | 864×2912 | 454.5 KB | Animated 72×56 sprite sheet: civilian merchants, pack bearers, villagers, shepherds, and grazing sheep (`ovelha`) |

### 2.2 Regional Mountains, Settlements, Agriculture & Landmarks (`assets/reused/region/`)
Copied unmodified from `experiments/godot-sentinel-2d/assets/region/` (Regional campaign art direction).

| Asset | Dimensions | Size | Usage in R7-B.1 |
| --- | ---: | ---: | --- |
| `peak.png` | 85×73 | 4.6 KB | High-prominence Herminius granite mountain summits |
| `ridge.png` | 92×68 | 5.6 KB | Mid-elevation mountain ridges and rocky spurs |
| `hill.png` | 62×35 | 2.5 KB | Rolling upland granite-and-heather foothills |
| `farm.png` | 63×50 | 3.2 KB | Rural Lusitanian farming homestead cluster |
| `castro.png` | 84×63 | 4.9 KB | Fortified Lusitanian dry-stone walled hilltop castro |
| `hillfort.png` | 84×69 | 5.3 KB | Major fortified regional oppidum / castro (e.g., Lancia Oppidana, Igaedis) |
| `market.png` | 56×45 | 2.8 KB | Trading stalls and commercial yard (Vau, Barca, Igaedis) |
| `granary.png` | 46×40 | 2.3 KB | Raised grain storage structures in farming & trading communities |
| `wheat.png` | 51×41 | 2.4 KB | Cultivated Iberian grain plots around farming & valley settlements |
| `vine.png` | 45×31 | 2.0 KB | Cultivated hillside vineyard plots |
| `marching_camp.png` | 76×65 | 4.5 KB | Republican Roman temporary palisaded marching camp (earthworks & tents) |
| `fort.png` | 78×63 | 4.7 KB | Permanent timber-and-earth Roman frontier fort (`Castra Alta`, `Castra Ripae`, `Castra Hiberna`) |
| `camp.png` | 78×62 | 4.3 KB | Outlying military/bandit encampment |
| `garrison.png` | 80×71 | 5.3 KB | Roman regional supply depot (`Western Via Gate`) |
| `oxthraca.png` | 80×63 | 4.6 KB | Ruined stone walls for the historical Ruins of Oxthraca landmark |
| `abandoned.png` | 69×52 | 3.5 KB | Abandoned rural hamlet (`Vale Ermo Hamlet`) |
| `shelter.png` | 60×51 | 3.3 KB | Woodland refuge shelter (`Dark Wood Refuge`) |
| `high_refuge.png` | 65×57 | 3.6 KB | Highland rocky refuge (`High Crag Eyrie`) |
| `cave.png` | 55×40 | 2.6 KB | Mountain cave / outlaw den (`Wolf's Cave`) |
| `grotto.png` | 58×47 | 3.0 KB | Hidden rock grotto / natural shelter |
| `dolmen.png` | 52×38 | 2.4 KB | Pre-Roman megalithic *anta*/dolmen (`Granite Lookout`) |
| `sanctuary.png` | 67×62 | 3.9 KB | Iberian hilltop sacred site / ancient trade waystation |
| `sacred_grove.png` | 76×66 | 5.0 KB | Ancient oak grove / hunting landmark (`Boar Thicket`) |
| `travellers.png` | 56×22 | 1.8 KB | Peaceful civilian travellers on regional roads |

### 2.3 Iron-and-Earth UI & Typography (`assets/reused/ui/`, `assets/reused/fonts/`)
Copied unmodified from `experiments/godot-sentinel-2d/assets/ui/` and `assets/fonts/`.

| Asset | Dimensions / Type | Size | Usage in R7-B.1 |
| --- | ---: | ---: | --- |
| `iron_bronze_9patch.png` | 36×36 PNG | 1.5 KB | 9-patch Iron-and-Earth border framing top bar, bottom strip, and contextual site card |
| `cinzel-latin-700-normal.woff2` | WOFF2 font | 14.8 KB | Serif display typography for titles, castros, Roman forts, and subregion cartography |
| `eb-garamond-latin-400-normal.woff2` | WOFF2 font | 23.3 KB | Serif body typography for cards, route previews, and site metadata |
| `eb-garamond-latin-600-normal.woff2` | WOFF2 font | 24.8 KB | Bold serif typography for settlement badges, buttons, and clock/chronicle highlights |

---

## 3. Honest Assessment & Missing Original Artwork Specification

R7-B.1 achieves a coherent, playable visual overhaul by reusing and modularly composing SENTINEL's approved assets, **not** by claiming bespoke production art for every regional feature. To reach full commercial Steam release polish across an expanded multi-subregion world, the following **8 original assets** are still recommended for future art production (consistent with the existing oblique ~35° top-down 2D pixel-painterly perspective, northwest directional sunlight, and restrained Iron-and-Earth natural Iberian palette, transparent PNG, no baked UI labels):

| # | Missing Asset | Target Dimensions | Perspective & Style | Animation | Intended Gameplay & Visual Use |
| --- | --- | --- | --- | --- | --- |
| 1 | **Lusitanian Trading Town / Oppidum Market Square** (`oppidum_market.png`) | 128×96 px | Oblique top-down matching `castro.png` / `market.png`; stone-and-timber stalls, amphorae, livestock pen | Static (+ optional 2-frame awning flutter) | Distinguish major regional trading centres (`Igaedis`, `Barca`) from standard rural villages without relying on overlapping `farm`+`market` stamps |
| 2 | **Roman Stone Arch Bridge** (`roman_stone_bridge.png`) | 160×72 px | Oblique top-down, dressed granite piers & parapets matching `road.png` | Static | Replace the wooden `bridge.png` on the Via Romana crossings (`Castra Alta`, `Castra Ripae`) to contrast Roman engineering with local Lusitanian fords |
| 3 | **River Ferry / Rope Barge Crossing** (`river_ferry.png`) | 128×64 px | Oblique top-down, wooden pole barge & timber landing posts | 2–4 gentle bobbing frames | Give `Barca` ("the ferry") a unique visual crossing identity distinct from gravel fords |
| 4 | **Iberian Livestock Corral & Grazing Herd** (`pasture_corral.png`) | 96×64 px | Oblique top-down, low dry-stone wall enclosure, hay bales, water trough | Static (pairs with animated `civil32` sheep) | Visually differentiate pastoral/livestock communities (`Covão`, `Azinhal`) from grain-farming communities (`Ribeira`, `Lameiro`) |
| 5 | **Bandit Skirmisher Warband Row** (extension to `people32.png` or `bandits32.png`) | 864×224 px (12×4 cells of 72×56 px) | Matching `people32.png` pixel scale; cloaked/hooded raiders with spears & dark round shields | 8 walk frames + 4 idle frames (matching `VauArt` spec) | Replace currently tinted Lusitanian warrior frames used for `Corkwood Ambush Den` / road bandits so players distinguish bandits from friendly Lusitanians at a glance |
| 6 | **Laden Mule Train / Civilian Merchant Pack Row** (`merchant_caravan32.png`) | 864×224 px (12×4 cells of 72×56 px) | Matching `civil32.png`; hooded Iberian trader leading laden mule with wine jars & cloth rolls | 8 walk frames + 4 idle frames | Replace current composite of `civil32` elder + bearer + `people32` ox + `basket.png` overlay with a unified animated caravan |
| 7 | **Mountain Pass Cairn & Watchtower** (`pass_watchtower.png`) | 72×64 px | Oblique top-down dry-stone signal beacon & rocky defile markers | Static (+ optional night brazier glow) | Visually mark discoverable strategic high passes (`Goatherds' Pass`) and observation peaks (`Granite Lookout`) without reusing megalithic `dolmen.png` |
| 8 | **Wild Iberian Boar / Red Deer Ambient Sprites** (`wildlife32.png`) | 288×112 px (4×2 cells of 72×56 px) | Matching `civil32.png` `ovelha` scale | 4 walk / graze frames per species | Populate discoverable hunting grounds (`Boar Thicket`, `Heath of Hares`) with subtle living wildlife when zoomed into local view |
