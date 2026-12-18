#!/usr/bin/env python3
"""Build a small atlas of eight distinct original natural granite escarpments."""
from pathlib import Path
import numpy as np
from PIL import Image

ROOT=Path(__file__).resolve().parents[1]
src=Image.open(ROOT/'docs/oxthraca-art/plateau-cliffs-source.webp').convert('RGBA')
a=np.asarray(src).copy()
alpha=a[:,:,3]
alpha[alpha<35]=0
chroma=a[:,:,:3].max(axis=2).astype(int)-a[:,:,:3].min(axis=2).astype(int)
alpha[(chroma>110)&(alpha<180)]=0
src=Image.fromarray(a)
CELL_W,CELL_H=120,112
atlas=Image.new('RGBA',(CELL_W*4,CELL_H*2))
def seam(profile, nominal, rad):
    return min(range(int(nominal-rad),int(nominal+rad)),key=lambda p: profile[p-2:p+3].mean()+abs(p-nominal)*.08)
h,w=alpha.shape
ys=[0,seam((alpha>130).sum(axis=1),h/2,h*.06),h]
for row in range(2):
    xs=[0]+[seam((alpha[ys[row]:ys[row+1]]>130).sum(axis=0),w*i/4,w*.023) for i in [1,2,3]]+[w]
    for col in range(4):
        im=src.crop((xs[col],ys[row],xs[col+1],ys[row+1]))
        bbox=im.getchannel('A').point(lambda x:255 if x>100 else 0).getbbox()
        assert bbox and bbox[2]-bbox[0]>100 and bbox[3]-bbox[1]>100
        im=im.crop(bbox); im.thumbnail((112,105),Image.Resampling.LANCZOS)
        atlas.alpha_composite(im,(col*CELL_W+(CELL_W-im.width)//2,(row+1)*CELL_H-im.height-3))
atlas.save(ROOT/'assets/locations/oxthraca/cliff_outcrops.png',optimize=True)
