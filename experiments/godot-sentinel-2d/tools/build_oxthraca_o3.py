#!/usr/bin/env python3
"""Build a playable O3 scenario from Astra's published Broken Saddle layout.
Only the ground is baked. Structures, gates, trees, discoveries and collision remain real map data.
The ground-painting equations below are adapted from docs/visual-v07/tools/o3_render.py.
Requires numpy and Pillow; run from any directory. The old scenario remains the source of stable discovery IDs/notes.
"""
from pathlib import Path
import copy
import json
import math
import sys
from collections import deque
import numpy as np
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'docs/visual-v07/tools'))
from r2h_lib import noise, ss

L = json.loads((ROOT / 'docs/visual-v07/data/o3_layout.json').read_text())
OLD = json.loads((ROOT / 'data/scenarios/oxthraca-ruins.json').read_text())
TW, TH = L['tiles']
T = L['tile_px']
W, H = TW * T, TH * T
rng = np.random.default_rng(147)
# Connect the causeway to the south approach without changing the authored city rings.
L['streets']['saddle_approach'] = [[62,90],[72,88],[82,86],[93,84]]
L['main_streets'].append('saddle_approach')
# Special landmarks: the existing named compounds get bespoke architecture,
# plus a separate open-air sanctuary on the eastern upland, north of the cairn.
ALTAR = (145.,35.)
BATH = (100.3,73.)
GROUND_PAD = 176
# (centre tile x/y, half lengths in tiles, rotation), grouped into two abandoned
# smallholdings. Positioned on slopes away from streets and the two city rings.
FIELDS = [(39.,97.,6.,3.2,-.17),(53.,96.,6.,3.2,-.17),(47.,104.,8.,3.6,-.17),
          (150.,88.,7.,3.1,.14),(163.,90.,5.6,3.5,.14),(152.,96.,7.2,3.5,.14)]

# Every building gets a stable, individually authored model. The distribution
# is independent of the terrain RNG, preserving collisions, discoveries and exits.
import random
from collections import defaultdict
kind_map={'house':'ruin_hut','footing':'ruin_footing','rafters':'ruin_rafters','store':'ruin_store','forge':'ruin_forge','tower':'ruin_tower','bath':'ruin_bath','council':'ruin_hearth'}
manifest=json.loads((ROOT/'data/scenarios/oxthraca-unique-models.json').read_text())
pools=defaultdict(list)
for m in manifest['models']:
    pools[m['family']].append((m['id'],m['burned']))
for kind,ids in {'house':['hut_a','hut_b'],'footing':['footing','footing_b','cistern'],
                 'rafters':['rafters','roofless'],'store':['grain_store','granary'],
                 'forge':['workshop'],'tower':['tower'],'bath':['steam_bath'],'council':['council_house']}.items():
    pools[kind_map[kind]].extend((id,False) for id in ids)
art_rng=random.Random(147)
def fire_score(s):
    # Localised old fires, not a random checkerboard of uniformly burnt houses.
    return min(((s['x']-x)/rx)**2+((s['y']-y)/ry)**2
               for x,y,rx,ry in [(51,50,12,10),(145,56,10,9),(41,69,11,8)])
for kind,family in kind_map.items():
    plots=[s for s in L['structures'] if s['kind']==kind]
    scorched=[m for m in pools[family] if m[1]]
    intact=[m for m in pools[family] if not m[1]]
    assert len(plots)==len(scorched)+len(intact),(kind,len(plots),len(scorched),len(intact))
    art_rng.shuffle(scorched); art_rng.shuffle(intact)
    for s,(model,burned) in zip(sorted(plots,key=fire_score),scorched+intact):
        s.update(model=model,burned=burned)
assert len({s['model'] for s in L['structures']})==len(L['structures'])

# ---------- terrain (in px)
yy, xx = np.mgrid[0:H, 0:W] / T
g = lambda cx, cy, rx, ry: np.exp(-(((xx - cx) / rx) ** 2 + ((yy - cy) / ry) ** 2))
h = 64 * g(62, 52, 44, 36) + 54 * g(150, 57, 32, 27) + 26 * g(106, 86, 34, 10) + 16 * (1 - yy / TH) + 8 * g(30, 10, 40, 20)
rc = 106 + 5 * np.sin(yy / 13)
depth = np.interp(yy, [0, 40, 70, 84, 100, 120], [46, 40, 30, 12, 18, 14])
hw = np.interp(yy, [0, 30, 70, 84, 120], [3.5, 5.5, 7, 9, 7])
h = h - depth * np.exp(-((xx - rc) / hw) ** 2)
h = h + 3 * (noise(h.shape, 160, 3, 4) - 0.5) + 0.35 * (noise(h.shape, 24, 4, 2) - 0.5)
gy, gx = np.gradient(h, 1 / T * 2.8)   # metres per metre (tile = 2.8 m)
slope = np.degrees(np.arctan(np.hypot(gx, gy)))
lx, ly, lz = -0.55, -0.65, 0.52
nz = 1 / np.sqrt((gx * 1.4) ** 2 + (gy * 1.4) ** 2 + 1)
shade = np.clip(-(-gx * 1.4 * nz * lx + -gy * 1.4 * nz * ly) + nz * lz, 0, 1.2)
shade = 0.45 + 0.62 * shade
rav = np.exp(-((xx - rc) / (hw * 1.6)) ** 2)
# masks: inside the walled areas
def inside(cx, cy, rx, ry): return ((xx - cx) / rx) ** 2 + ((yy - cy) / ry) ** 2 < 1
acro = inside(62, 52, 25, 19); lower = inside(62, 55, 35, 28) & ~acro & (xx < 94); east = inside(148, 56, 18, 14)
town = acro | lower | east
n1 = noise(h.shape, 260, 5, 4); n2 = noise(h.shape, 40, 6, 3); n3 = noise(h.shape, 6, 7, 2)
grass = np.array([112, 128, 72]) / 255; dryg = np.array([158, 150, 92]) / 255; trampled = np.array([128, 122, 88]) / 255
heathc = np.array([118, 100, 96]) / 255; fern = np.array([66, 92, 52]) / 255; rockc = np.array([150, 146, 134]) / 255
south_face = ss(gy, -0.05, 0.25)
col = grass * (1 - south_face * 0.5)[..., None] + dryg * (south_face * 0.5)[..., None]
col = col * (1 - (town * 0.55)[..., None]) + trampled * (town * 0.55)[..., None]
hz = ss(n1 * 0.8 + ss(h, 55, 80) * 0.5 - town * 0.8, 0.5, 0.75)
col = col * (1 - hz[..., None] * 0.7) + heathc * (hz[..., None] * 0.7)
col = col * (1 - rav[..., None] * 0.65) + fern * (rav[..., None] * 0.65)
rk = ss(slope, 30, 48) * (0.6 + 0.4 * n2)
col = col * (1 - rk[..., None]) + rockc * rk[..., None]
col *= (0.9 + 0.18 * n2 + 0.10 * (n3 - 0.5))[..., None]
img = np.clip(col * shade[..., None], 0, 1)
# ---------- Organic ruin terrain: earth, weathered stone paving and scattered vegetation.
# All of this is strictly visual; the navigable grid uses the original relief/contour masks below.
from PIL import ImageFilter
grain = rng.normal(0, .027, size=(H,W)).astype(np.float32)
micro = noise(h.shape, 3.2, 39, 2).astype(np.float32)
img *= (0.96 + .20*(micro-.5) + grain)[...,None]
img = np.clip(img,0,1)
cont = np.abs(((h / 5.5) % 1) - 0.5) < 0.035
terr = cont & (slope > 4) & (slope < 30) & (inside(61, 57, 46, 37) | inside(148, 58, 25, 20)) & ~acro & ~east & (rav < 0.3) & (n2 > 0.3)
# Broken earthen terraces, no continuous bright outline.
terr_soft = terr * ss(micro,.33,.72)*.32
img = img*(1-terr_soft[...,None]) + np.array([.38,.36,.28])*terr_soft[...,None]
base = Image.fromarray((img*255).astype(np.uint8)).convert('RGBA')
d = ImageDraw.Draw(base)
# Stream in the ravine, muted olive-blue banks.
pts = [(float(106 + 5 * math.sin(y / 13)) * T, y * T) for y in np.linspace(0, TH, 120)]
d.line(pts, fill=(49,72,65,255), width=11); d.line(pts, fill=(74,104,96,255), width=5)

# Three soft masks keep the streets visibly navigable without hard painted stripes.
def path_mask(items, blur):
    mask=Image.new('L',(W,H))
    md=ImageDraw.Draw(mask)
    for poly,w in items:
        md.line([(x*T,y*T) for x,y in poly], fill=255, width=w, joint='curve')
    return np.asarray(mask.filter(ImageFilter.GaussianBlur(blur))).astype(np.float32)/255
paving=path_mask([(poly, int(T*(1.55 if k in L['main_streets'] else 1.25))) for k,poly in L['streets'].items() if k!='ravine_floor'],3.8)
dirt=path_mask([(L['road'],30),*[(v,20) for v in L['tracks'].values()],(L['streets']['ravine_floor'],10)],4.2)
wear=np.clip(.54+.56*n2+.34*(micro-.5),0,1)
paving=np.clip(paving*wear,0,.92)
dirt=np.clip(dirt*(.78+.22*n2+.2*(micro-.5)),0,.94)

# Trampled yards, moss and weathering at the actual house footprints.
yards=Image.new('L',(W,H)); yd=ImageDraw.Draw(yards)
for i,s in enumerate(L['structures']):
    px0,py0=(BATH[0]*T,BATH[1]*T) if s["kind"]=="bath" else (s['x']*T,s['y']*T)
    r=26+((i*13)%14)
    yd.ellipse((px0-r,py0-r*.7,px0+r,py0+r*.77),fill=120+((i*17)%90))
yd.ellipse((ALTAR[0]*T-48,ALTAR[1]*T-30,ALTAR[0]*T+48,ALTAR[1]*T+40),fill=160)
yard=np.asarray(yards.filter(ImageFilter.GaussianBlur(9))).astype(np.float32)/255
yard*=np.clip(.65+.55*micro,0,1)
arr=np.asarray(base).astype(np.float32)[:,:,:3].copy()/255
def blend(mask, rgb, variation):
    global arr
    mat=(np.array(rgb,dtype=np.float32)/255)[None,None,:] * variation[...,None]
    arr=arr*(1-mask[...,None])+mat*mask[...,None]
relief=(.73+.26*shade).astype(np.float32)
blend(yard, [114,105,73], relief*(.86+.25*n3+.14*micro))
# Long-abandoned fields: weathered, irregular furrows and eroded edges, interspersed
# with reclaimed grass. No ripe crops, fences or newly ploughed soil.
field_mask=np.zeros((H,W),dtype=np.float32)
furrow_mask=np.zeros_like(field_mask)
field_edge=np.zeros_like(field_mask)
for cx,cy,rx,ry,angle in FIELDS:
    radius=math.ceil(max(rx,ry)*1.5+2)
    y0,y1=max(0,int((cy-radius)*T)),min(H,int((cy+radius)*T))
    x0,x1=max(0,int((cx-radius)*T)),min(W,int((cx+radius)*T))
    sy,sx=np.mgrid[y0:y1,x0:x1]/T
    dx,dy=sx-cx,sy-cy
    u=dx*math.cos(angle)+dy*math.sin(angle)
    v=-dx*math.sin(angle)+dy*math.cos(angle)
    patch=n3[y0:y1,x0:x1]
    dist=np.maximum(np.abs(u)/rx,np.abs(v)/ry)
    mask=np.clip((1.06-dist)*5,0,1)*np.clip(.62+.48*patch,0,1)
    # Furrows curve slightly with the slope; their visibility is interrupted by weeds.
    rows=(.5+.5*np.cos((v+.13*np.sin(u*.75))*math.tau/.67))**4
    broken=np.clip((n2[y0:y1,x0:x1]-.28)*2.1,0,1)
    field_mask[y0:y1,x0:x1]=np.maximum(field_mask[y0:y1,x0:x1],mask)
    furrow_mask[y0:y1,x0:x1]=np.maximum(furrow_mask[y0:y1,x0:x1],mask*rows*broken)
    rim=np.clip((.09-np.abs(dist-.92))*8,0,.7)*np.clip((patch-.27)*2,0,1)
    field_edge[y0:y1,x0:x1]=np.maximum(field_edge[y0:y1,x0:x1],rim)
blend(field_mask*.72,[121,111,76],relief*(.90+.19*n3+.10*micro))
blend(furrow_mask*.45,[86,79,56],relief*(.94+.14*micro))
blend(field_edge*.38,[129,121,88],relief*(.90+.2*micro))

blend(dirt, [139,117,78], relief*(.82+.28*n3+.13*micro+grain))
# Fractured, partially moss-covered local granite rather than a clean gray ribbon.
stone_noise=noise(h.shape, 2.4, 43, 2).astype(np.float32)
blend(paving, [131,124,102], relief*(.79+.31*stone_noise+.12*micro+grain))
# Weathered ash and charred soil extend beyond each burned structure. Irregular
# feathered lobes follow the terrain and mingle with paving; no circular decals.
burn_mask=np.zeros((H,W),dtype=np.float32)
for i,s in enumerate(L['structures']):
    if not s['burned']: continue
    bx,by=s['x']*T,s['y']*T
    rx,ry=39+(i*7)%13,26+(i*11)%10
    x0,x1=max(0,int(bx-2*rx)),min(W,int(bx+2*rx))
    y0,y1=max(0,int(by-2*ry)),min(H,int(by+2*ry))
    sy,sx=np.mgrid[y0:y1,x0:x1]
    dx=(sx-bx+(i%3-1)*6)/rx
    dy=(sy-by-3)/ry
    dist=np.sqrt((dx+.19*dy)**2+dy**2)
    ragged=dist+.42*(n3[y0:y1,x0:x1]-.5)+.22*(micro[y0:y1,x0:x1]-.5)
    patch=np.clip((1.35-ragged)*1.7,0,1)*(.78+.18*n3[y0:y1,x0:x1])
    burn_mask[y0:y1,x0:x1]=np.maximum(burn_mask[y0:y1,x0:x1],patch)
burn_mask*=1-.30*paving
blend(burn_mask,[47,42,35],relief*(.75+.48*n3+.19*micro))
ash=burn_mask*ss(stone_noise,.53,.85)*.45
blend(ash,[91,83,70],relief*(.89+.16*micro))
# Short irregular stone fragments, tufts and cracks at game-pixel scale.
base=Image.fromarray(np.uint8(np.clip(arr*255,0,255)),'RGB').convert('RGBA')
d=ImageDraw.Draw(base)
detail_rng=np.random.default_rng(8147)
for y in range(2,H-2,4):
    for x in range(2,W-2,4):
        if detail_rng.random()>.43: continue
        sx=x+int(detail_rng.integers(-2,3)); sy=y+int(detail_rng.integers(-2,3))
        if not (1<=sx<W-4 and 1<=sy<H-4): continue
        if burn_mask[sy,sx]>.38:
            c=base.getpixel((sx,sy))
            k=detail_rng.uniform(.50,1.35)
            color=tuple(min(255,int(n*k)) for n in c[:3])+(255,)
            d.line([(sx,sy),(sx+int(detail_rng.integers(1,4)),sy+int(detail_rng.integers(-1,2)))],fill=color,width=1)
        elif paving[sy,sx]>.43:
            if detail_rng.random()>.55: continue
            c=base.getpixel((sx,sy))
            k=detail_rng.uniform(.77,1.14)
            color=tuple(min(255,int(n*k)) for n in c[:3])+(255,)
            ww=int(detail_rng.integers(2,5)); hh=int(detail_rng.integers(1,3))
            d.polygon([(sx,sy+1),(sx+1,sy),(sx+ww,sy),(sx+ww,sy+hh),(sx+1,sy+hh+1)],fill=color)
        elif dirt[sy,sx]<.35 and rav[sy,sx]<.60 and detail_rng.random()<.30:
            c=base.getpixel((sx,sy))
            k=detail_rng.uniform(.71,1.15)
            color=tuple(min(255,int(n*k)) for n in c[:3])+(255,)
            d.line([(sx,sy+2),(sx+int(detail_rng.integers(-1,2)),sy)],fill=color,width=1)
ground_dir = ROOT / 'assets/locations'
ground_dir.mkdir(parents=True, exist_ok=True)
# Include the actual terrain beyond all four playable edges, instead of drawing the
# unrelated meadow texture underneath. Symmetric padding shares the exact edge
# texels; camera bounds and playable coordinates remain 3072 x 1920.
padded=np.pad(np.asarray(base.convert('RGB')),((GROUND_PAD,GROUND_PAD),(GROUND_PAD,GROUND_PAD),(0,0)),mode='symmetric')
Image.fromarray(padded).save(ground_dir / 'oxthraca-o3-ground.jpg', quality=77, optimize=True)


# Sample the same relief at tile centres and rasterise the authored paths.
tx, ty = np.meshgrid(np.arange(TW) + .5, np.arange(TH) + .5)
e = h[T//2::T,T//2::T]
sr = slope[T//2::T,T//2::T]
kinds = np.full((TH,TW), 'GRASS', dtype='<U16')
cost = np.ones((TH,TW), dtype=np.float32)
cover = np.zeros((TH,TW), dtype=np.float32)
elev = np.clip(np.round(e / 25), 0, 3).astype(int)
hmask = hz[T//2::T,T//2::T] > .45
kinds[hmask] = 'HEATHER'
cost[hmask] = 1.12
cover[hmask] = .25
kinds[terr[T//2::T,T//2::T]] = 'MEADOW'
# Ravine banks are steep and impassable; the low floor has a narrow navigable way.
rcentre = 106 + 5*np.sin(ty / 13)
bank = np.abs(tx-rcentre)
bank_block = (ty < 81) & (bank > 2.4) & (bank < 6.4)
kinds[bank_block] = 'CRAG'
cost[bank_block] = 0
floor = bank <= 2.4
kinds[floor] = 'HIGH_GRASS'
cost[floor] = 1.35
cover[floor] = .45

def segment_distance(a, b):
    ax,ay = a[:2]; bx,by = b[:2]
    dx,dy = bx-ax,by-ay
    f = np.clip(((tx-ax)*dx+(ty-ay)*dy)/(dx*dx+dy*dy+1e-12),0,1)
    return np.hypot(tx-ax-f*dx, ty-ay-f*dy)

def path_distance(points):
    out = np.full((TH,TW),np.inf)
    for a,b in zip(points,points[1:]):
        out = np.minimum(out,segment_distance(a,b))
    return out

roadmask = path_distance(L['road']) <= 1.45
streetmask = np.zeros((TH,TW),bool)
for name, path in L['streets'].items():
    if name == 'ravine_floor':
        width = 1.1
    else:
        width = 1.25 if name in L['main_streets'] else .92
    streetmask |= path_distance(path) <= width
for path in L['tracks'].values():
    streetmask |= path_distance(path) <= 1.15
# Tiny navigable approach to the exact authored entry and the three edges.
anchor_mask = np.zeros((TH,TW),bool)
for x,y,*_ in L['gates'] + [L['spawn']] + list(L['exits'].values()):
    anchor_mask |= np.hypot(tx-x,ty-y) <= 1.55
ways = streetmask | roadmask | anchor_mask
kinds[streetmask|anchor_mask] = 'GOAT_TRAIL'; cost[streetmask|anchor_mask] = .92
kinds[roadmask] = 'ROAD'; cost[roadmask] = .85
cover[ways] = 0.0

props = []
def tile_of(a): return [max(0,min(TW-1,int(a[0]))),max(0,min(TH-1,int(a[1])))]
def centre(a): 
    x,y=tile_of(a); return [(x+.5)*T,(y+.5)*T]
def px(a): return [round(a[0]*T,2),round(a[1]*T,2)]
def prop(kind, x, y, **extra):
    if 0 <= x < TW and 0 <= y < TH:
        props.append(dict(kind=kind, tile=tile_of((x,y)), px=px((x,y)), canopy=kind.startswith('tree_'), **extra))

def in_gap(angle, gaps):
    return any((angle-a)%360 < ((b-a)%360 or 360) for a,b in gaps)

# Walls: same courses and deliberate breaches, with physical tile collision.
wallmask = np.zeros((TH,TW),bool)
for wall in L['walls'].values():
    gaps = wall['gaps'] + wall.get('breaches',[])
    wall_width = {'high':8., 'mid':7., 'low':5.5}[wall['height']]
    for a,b in zip(wall['points'],wall['points'][1:]):
        if in_gap(a[2],gaps) or in_gap(b[2],gaps): continue
        x,y=(a[0]+b[0])/2,(a[1]+b[1])/2
        if ways[tile_of((x,y))[1],tile_of((x,y))[0]]: continue
        length=math.hypot(b[0]-a[0],b[1]-a[1])*T
        if length < 1: continue
        segment = segment_distance(a,b) <= .63
        # Visible gap wherever a designed way crosses a wall.
        if (segment & ways).any(): continue
        wallmask |= segment
        prop('ruin_wall',x,y,rot=round(math.atan2(b[1]-a[1],b[0]-a[0]),5),length=round(length+1.5,2),wall_width=wall_width)
cost[wallmask]=0

# Exactly the 61 structures of the O3 design. Bare footings/rafters are traversable,
# standing houses and stores block the footprint, with their discoveries at accessible thresholds.
structure_mask=np.zeros((TH,TW),bool)
kind_map={'house':'ruin_hut','footing':'ruin_footing','rafters':'ruin_rafters','store':'ruin_store','forge':'ruin_forge','tower':'ruin_tower','bath':'ruin_bath','council':'ruin_hearth'}
for s in L['structures']:
    x,y=s['x'],s['y']; kind=s['kind']
    if kind=='bath': x,y=BATH
    prop(kind_map[kind],x,y,model=s["model"],burned=s["burned"])
    around=np.hypot(tx-x,ty-y)
    structure_mask |= around<2.1
    if kind in ('house','tower'):
        cost[(around<1.17)&~ways]=0
    elif kind in ('council','bath','store','forge'):
        rx,ry={'council':(2.5,1.35),'bath':(2.,1.33),'store':(1.75,1.15),'forge':(1.65,1.05)}[kind]
        body=((tx-x)/rx)**2+((ty-y)/ry)**2<1.
        cost[body&~ways]=0
        structure_mask |= ((tx-x)/(rx+1.5))**2+((ty-y)/(ry+1.4))**2<1.
    else:
        cost[(around<1.1)&~ways&(cost>0)]=1.10
for x,y,face in L['gates']:
    prop('ruin_gate',x,y,rot=0 if face in ('N','S') else 1.5708)
# Ground details at the named discoveries, not additional lore/rewards.
prop('ruin_cairn',*L['shrine'])
prop('ruin_altar',*ALTAR,model='rock_altar',burned=False)
altar_body=((tx-ALTAR[0])/2.3)**2+((ty-ALTAR[1])/1.5)**2<1.
cost[altar_body&~ways]=0
structure_mask |= ((tx-ALTAR[0])/4.)**2+((ty-ALTAR[1])/3.)**2<1.
# Broken, short low terrace edges are visual rubble, not new artificial barriers.
for i,(cx,cy,rx,ry,angle) in enumerate(FIELDS):
    for offset in (-rx*.62,rx*.36):
        fx=cx+offset*math.cos(angle)-ry*math.sin(angle)
        fy=cy+offset*math.sin(angle)+ry*math.cos(angle)
        prop('ruin_field_wall',fx,fy,rot=round(angle,4))
field_tiles=field_mask[T//2::T,T//2::T]>.22

ax,ay=L['discoveries']['oxthraca-ruins.discovery.abandoned-cart']
prop('ruin_cart',ax,ay)
ox,oy=L['orchard']
for i in range(12):
    a=2*math.pi*i/12
    prop('tree_cork_oak',ox+math.cos(a)*(3.1+(i%3)*1.25),oy+math.sin(a)*2.8)
# Reclaim the terrain with spaced deterministic flora outside authored streets and compounds.
rng = np.random.default_rng(147)
for y in range(2,TH-2,3):
    for x in range(2,TW-2,3):
        if ways[y,x] or structure_mask[y,x] or wallmask[y,x] or cost[y,x]<=0: continue
        inside_town = bool(town[y*T+T//2,x*T+T//2])
        chance=.09 if inside_town else .24
        if rng.random() >= chance: continue
        kind = 'tree_cork_oak' if rng.random()<.30 and not inside_town else ('tree_pine' if rng.random()<.16 and not inside_town else 'bush_heather')
        # Long-abandoned fields remain open and overgrown with grass, not forest.
        if field_tiles[y,x] and (kind.startswith('tree_') or (x+y)%3!=0): continue
        prop(kind,x+.5,y+.5)
        if kind.startswith('tree_'):
            cost[y,x] = 1.18
            cover[y,x] = .48
# Ensure traversable routes reach the exact centres of cells with 4px body clearance.
spawn_tile=tile_of(L['spawn']); spawn=centre(L['spawn'])

def flood(start):
    q=deque([tuple(start)]); seen={tuple(start)}
    while q:
        x,y=q.popleft()
        for dx,dy in [(1,0),(-1,0),(0,1),(0,-1)]:
            nx,ny=x+dx,y+dy
            if 0<=nx<TW and 0<=ny<TH and cost[ny,nx]>0 and (nx,ny) not in seen:
                seen.add((nx,ny)); q.append((nx,ny))
    return seen

reachable=flood(spawn_tile)
def interaction(a, radius=3):
    """Choose a real walkable threshold for a structure anchor, not inside a solid house."""
    x,y=tile_of(a)
    candidates=[((xx+.5-a[0])**2+(yy+.5-a[1])**2,xx,yy)
                for yy in range(max(1,y-radius),min(TH-1,y+radius+1))
                for xx in range(max(1,x-radius),min(TW-1,x+radius+1))
                if (xx,yy) in reachable]
    if not candidates: raise ValueError(f'No reachable threshold at {a}')
    _,x,y=min(candidates)
    return [x,y],centre((x,y))

# Preserve all ten existing campaign IDs and find indices; append lore only.
data=copy.deepcopy(OLD)
data['source']['size_m']={'w':round(TW*L['metres_per_tile'],1),'h':round(TH*L['metres_per_tile'],1)}
data['title']='Oxthraca — The Broken Saddle'
data['grid']={'w':TW,'h':TH,'kinds':kinds.ravel().tolist(),'elev':elev.ravel().tolist(),'cost':np.round(cost.astype(float),2).ravel().tolist(),'cover':np.round(cover.astype(float),2).ravel().tolist()}
data['props']=props
data['road']={'waypoints':[px(a) for a in L['road']]}
data['trails']=[[px(a) for a in path] for path in [*L['streets'].values(),*L['tracks'].values()]]
new_discoveries=[]
for d in data['discoveries']:
    a=L['discoveries'][d['id']]
    if d['id'].endswith('cold-hearth'):
        a=[67,60.0]
        d['label']="Council house — cold hearth"
        d['note']="A large meeting house, with stone benches around a central hearth. The roof has collapsed. The council's voices have long fallen silent."
    elif d['id'].endswith('old-granary'):
        d['note']="Two ruined grain stores stand here. The raised floors and their stone supports are shattered; the storage jars are empty."
    elif d['id'].endswith('forge'):
        d['note']="A ruined metalworking workshop. Cold slag, a broken hammer and a blackened furnace remain among the fallen stones."
    d['authored_tile']=a
    d['tile'],d['px']=interaction(a)
    # The orchard moved east in the concept; the object id is intentionally unchanged.
    if d['id'].endswith('overgrown-orchard'):
        d['note']=d['note'].replace('western','eastern').replace('west','east')
    new_discoveries.append(d)
# The three new points give exploration lore, never extra campaign items or food.
new_sites=[
    ('rock-sanctuary','Rock-cut sanctuary',[145.,37.5],
     'Steps and small basins were cut directly into the living granite. The open-air altar overlooks the eastern height. Its rites are now forgotten.'),
    ('steam-bath','Pedra Formosa steam bath',[103.4,74.5],
     'A sunken stone chamber, reached by steps. A carved slab with a small low opening divides the rooms. Once a place of heat, water and perhaps ritual cleansing; now the stones are cold.'),
    ('abandoned-fields','Abandoned fields',[47.,100.],
     'Faint furrows and broken terrace walls survive beneath the grass. No crops have grown here for many seasons.'),
]
for index,(key,label,a,note) in enumerate(new_sites,start=len(new_discoveries)):
    tile,center=interaction(a)
    new_discoveries.append(dict(id='oxthraca-ruins.discovery.'+key,find=index,kind='lore',
        label=label,object_id=key,note=note,authored_tile=a,tile=tile,px=center))
data['discoveries']=new_discoveries
for o in data.get('objectives',[]):
    # Objectives are nonmechanical in exploration; match their existing IDs to the canonical discovery.
    mapping={'find-hearth':'cold-hearth','search-chief-house':'chief-house','search-granary':'old-granary','reach-lookout':'lookout','reach-cleft':'hidden-cleft'}
    if o['id'] in mapping:
        d=next(x for x in new_discoveries if x['id'].endswith('.'+mapping[o['id']]))
        o['px']=d['px'];o['tile']=d['tile']
for ex in data['exits']:
    a=L['exits'][ex['id']]
    t,at=interaction(a)
    ex['center']=at
    # Keep a generous threshold inside the playable edge so an exit can always be used.
    ex['rect']=[max(0,at[0]-48),max(0,at[1]-48),96,96]
data['spawns'][0]['px']=spawn
data['exploration'].update(spawn=spawn,spawn_tile=spawn_tile,camera_focus=spawn,camera_zoom=1.65,
  direct_control='playable',notes='Enter from the south approach. Explore the two fortified heights and leave by three authored exits.')
data['battle'].update(title=data['title'],subtitle='Two fortified heights · No battle',briefing='Explore the abandoned acropolis, lower town and eastern heights. Read what remains and leave by one of the three tracks.',camera_focus=spawn,camera_zoom=1.65)
data['metadata'].update(layout='o3',ground_texture='res://assets/locations/oxthraca-o3-ground.jpg',authored_layout='docs/visual-v07/data/o3_layout.json',art_status='Individually authored ruins, old fire scars, unique landmarks and abandoned fields',burned_structures=sum(s['burned'] for s in L['structures']),ground_padding=GROUND_PAD,field_plots=[list(p) for p in FIELDS],sizes=['large'])
out=ROOT/'data/scenarios/oxthraca-o3.json'
out.write_text(json.dumps(data,ensure_ascii=False,separators=(',',':'))+'\n',encoding='utf-8')
print(f'{TW}x{TH}: {len(reachable)} reachable tiles, {len(props)} props; {len(new_discoveries)} discoveries and 3 exits, {out.stat().st_size} bytes')
