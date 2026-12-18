#!/usr/bin/env python3
"""Build a compact O3 atlas from four original 4x3 asset sheets (Pillow + numpy).
Source pictures are retained for re-export. No building sprite is reused.
"""
from pathlib import Path
import json
import numpy as np
from PIL import Image

ROOT=Path(__file__).resolve().parents[1]
SPECS={
    "dwellings": (["ruin_hut"]*9+["ruin_rafters"]*3, {4,5,8,11}),
    "footings_a": (["ruin_footing"]*12, {4,8,11}),
    "footings_b": (["ruin_footing"]*10+["ruin_rafters"]*2, {4,8,12}),
    "rafters": (["ruin_rafters"]*12, {3,6,9,12}),
}
CELL=88
atlas=Image.new("RGBA",(CELL*8,CELL*6))
models=[]
def seam(profile, nominal, search):
    left=max(1,int(nominal-search))
    right=min(len(profile)-1,int(nominal+search))
    return min(range(left,right),key=lambda p: profile[max(0,p-2):p+3].mean()+abs(p-nominal)*.04)
for name,(families,burned) in SPECS.items():
    img=Image.open(ROOT/f"docs/oxthraca-art/unique-{name}.webp").convert("RGBA")
    a=np.asarray(img).copy()
    # Ignore tiny low-alpha speckles left over from generation and tinted matte edges.
    alpha=a[:,:,3]
    alpha[alpha<35]=0
    chroma=a[:,:,:3].max(axis=2).astype(int)-a[:,:,:3].min(axis=2).astype(int)
    alpha[(chroma>110)&(alpha<180)]=0
    img=Image.fromarray(a)
    h,w=alpha.shape
    ys=[0]+[seam((alpha>130).sum(axis=1),h*i/3,h*.045) for i in [1,2]]+[h]
    for row in range(3):
        y0,y1=ys[row:row+2]
        xs=[0]+[seam((alpha[y0:y1]>130).sum(axis=0),w*i/4,w*.025) for i in [1,2,3]]+[w]
        for col in range(4):
            i=row*4+col+1
            x0,x1=xs[col:col+2]
            tile=img.crop((x0,y0,x1,y1))
            box=tile.getchannel("A").point(lambda x:255 if x>100 else 0).getbbox()
            assert box and (box[2]-box[0])>80 and (box[3]-box[1])>60,(name,i,box)
            tile=tile.crop(box)
            # Original texture perspective is preserved; no 90-degree rotation.
            scale=min(68/tile.width,78/tile.height)
            tile=tile.resize((round(tile.width*scale),round(tile.height*scale)),Image.Resampling.LANCZOS)
            n=len(models)
            ax=(n%8)*CELL+4; ay=(n//8)*CELL+4
            atlas.alpha_composite(tile,(ax,ay))
            models.append(dict(id=f"unique_{name}_{i:02}",family=families[i-1],
                               burned=i in burned,region=[ax,ay,tile.width,tile.height]))
atlas.save(ROOT/"assets/locations/oxthraca/unique_ruins.png",optimize=True)
(ROOT/"data/scenarios/oxthraca-unique-models.json").write_text(json.dumps({"models":models},indent=2)+"\n")
print(f"{len(models)} individual variants, {sum(m['burned'] for m in models)} fire-damaged")
