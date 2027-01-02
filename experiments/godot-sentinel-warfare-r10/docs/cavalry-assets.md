# Cavalry artwork: what to draw and how the game will use it

For the art team. Nothing here needs a look at the code. What is in the game today is **temporary**: one Roman horseman, used for both sides.

![The mounted figures today](evidence/cavalry-now.png)

## Why today's riders do not convince

Checked in the running game. Cell coordinates, filtering, layering and the height of the feet are right; the drawing is what lacks:

1. Helmet (`#c69a48`) and skin (`#dfaa68`) are almost one colour, with no eye, brow or dark line between them. The head has 7 colours; that of a man on foot has 15.
2. The Lusitanian is the Roman with a green tint, which also flattens what contrast there is.
3. The fallen frame is in another, flatter style.
4. In frame 10 the spear tip touches the edge of its cell.
5. All riders share one horse and one face.

Small figures lose detail twice: they are drawn at 85 % and the player often zooms out. A face must read from **two or three strong pixels** (dark eye, lit cheek, dark line under the helmet), not from fine shading.

## Files

Put them in `assets/vau/`. When a file is there the game uses it and the tint goes away: no code to change. The game must import it once (opening the project in Godot does that).

| | File | Size | Cells | What |
|---|---|---|---|---|
| **Mandatory** | `ginete.png` | 864×56 | 12×1 | Lusitanian horseman |
| **Mandatory** | `equites.png` (replaces today's) | 864×56 | 12×1 | Roman horseman |
| **Mandatory** | `horse_fallen.png` | 72×112 | 1×2 | Dead horse, no rider. Top: Roman. Bottom: Lusitanian |
| Optional | either rider, wider | 1008×56 | 14×1 | The same with two frames of a javelin throw |
| Optional | either rider, taller | width×(56 × rows) | 12 or 14 × 2 to 4 | One row per look: another coat, another face. Each man keeps his row |
| Not used yet | `horse_loose.png` | 648×56 | 9×1 | Riderless horse: 0–7 running, 8 standing |

The sheet must be exactly a multiple of 72 wide and 56 high: the game reads the number of frames and looks from its size.

## The cell

![One cell](evidence/cavalry-cell.png)

| | |
|---|---|
| Cell | 72×56 px, no gap, no margin between cells |
| Direction | One: **facing right**. The game mirrors it for the left. No other directions |
| Pivot | x 36, y 53 from the top left. It is the point where the man stands |
| Ground | Lowest hoof pixel on row 53. Rows 54 and 55 empty, except in a fallen frame (54 allowed) |
| Free border | 2 px left, top and right, in every frame, spear included |
| Head centre | 37,7 standing; 35,7 spear back; 40,8 thrust |
| Shield centre | 34,23 (22 with the spear back) |
| Seat, where rider meets horse | 33,33. In the gallop it rises up to 2 px |
| Alpha | Fully opaque or fully transparent. No half-transparent edge, no glow |
| Shadow | None |
| Format | PNG, RGBA, 8 bit |
| Filtering | Nearest neighbour, no mipmaps. Draw at 1:1, never scale down a larger picture |
| Outline | 1 px, `#24202a`, as on the men on foot |
| Light and palette | From the top left. Take the colours from `assets/vau/people32.png` |

Horse and rider are **one drawing** in every frame. There are no separate layers and no attachment points in the game; head, shield and seat above are only there so that figures do not jump between frames.

## Size against men on foot

A man on foot is 32 px tall in the same cell (`people32.png`). Horse and rider together are about 51 px tall: horse's back at row 33, its ears at about row 9, top of the helmet at row 2. Horses were small, so the rider's feet hang at about row 44. Rider and man on foot have heads of the same size (8 to 10 px wide).

## Frames

| Frame | What | When the game shows it |
|---|---|---|
| 0–7 | Gallop, one full stride, looping | While moving. It follows the distance covered, not time: a new frame every 9.5 px of ground, 76 px a stride |
| 8 | Standing | When still |
| 9 | Spear drawn back | 0.30 s before a blow, 0.50 s before a charge hits. Up to 20 % longer when the man is tired or shaken |
| 10 | Spear thrust forward | 0.24 s, from the moment the blow lands |
| 11 | Horse and rider fallen | Only to cut today's dead horse out of. Keep the cell; it may be empty once `horse_fallen.png` exists |
| 12 | Javelin drawn back (optional) | 0.24 s before a throw |
| 13 | Javelin leaving the hand (optional) | 0.24 s |

Without 12 and 13 the game shows 9 and 10 for a throw. While a charge is being prepared the horse still moves, but frame 9 stays on screen.

When the horse is killed, `horse_fallen.png` lies on the spot and the rider fights on as a man on foot (existing drawings). When the rider is killed he lies there as a man on foot and the horse is gone.

The game adds by itself: the mirror image, a tint for rain and night, a tint of `#ccc4bd` over a dead horse. Do not draw these.

## The two riders

They must be told apart **by outline alone**, at half size, in one colour.

| | `ginete.png`, Lusitanian | `equites.png`, Roman, about 150 BC |
|---|---|---|
| Head | Bare with dark hair and beard, or a leather or sinew cap | Bronze helmet with a clear dark line under the rim, face visible |
| Body | Linen corselet or plain tunic in undyed wool, green or brown | Mail or bronze over a red tunic |
| Shield | Small, round, hollow (caetra), at most 11 px across | Larger round cavalry shield, about 15 px |
| Weapons | Spear, and two or three javelins in the shield hand | One longer spear |
| Horse | Small and light, rough mane, cloth or nothing on its back | Slightly heavier, kept mane, cloth and breast strap |

For both: **no stirrups**, and no framed saddle on the Lusitanian horse. No medieval gear, no plumes on the Lusitanian.

## How to check a sheet

From `experiments/godot-sentinel-warfare-r10`, with Godot 4.7.2:

1. Copy the file into `assets/vau/` and open the project once in Godot, so that it is imported.
2. Start the lab and choose **Cavalry**.
3. Look at: a rider standing beside men on foot, a gallop both ways, a charge, a dead horse; then the same zoomed far out.
4. Run `tools/test_cavalry.gd`: it also checks the size of the sheets.

A sheet is finished when a person who has not seen it can say at half size which rider is Lusitanian, and can see a face at normal size.
