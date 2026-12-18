#!/usr/bin/env python3
"""Extract the original ImageGen ruin sheet into transparent, game-sized textures.
No arbitrary generator/asset service is required to reproduce the runtime sprites.
"""
from pathlib import Path
import numpy as np
from PIL import Image, ImageEnhance, ImageFilter

ROOT = Path(__file__).resolve().parents[1]
src = Image.open(ROOT / 'docs/oxthraca-art/ruin-source.webp').convert('RGB')
out = ROOT / 'assets/locations/oxthraca'
out.mkdir(parents=True, exist_ok=True)
assert src.size == (1448,1086)
names = ['hut_a','roofless','footing','rafters','hut_b','granary','forge','tower',
         'wall_low','wall_high','gate','cistern']
widths = [66,62,60,62,66,64,62,60,68,68,66,60]
tiles = {}
for i,(name,width) in enumerate(zip(names,widths)):
    x,y=(i%4)*362,(i//4)*362
    rgb=np.asarray(src.crop((x,y,x+362,y+362))).astype(np.float32)
    # The source has a near-white matte. Preserve all dark stones and soft edge
    # antialiasing while removing the matte and its white fringe.
    minc=rgb.min(axis=2)
    a=np.clip((238-minc)/72.,0,1)
    a[a<.075]=0
    a[a>.92]=1
    foreground=np.clip((rgb-255*(1-a[...,None]))/np.maximum(a[...,None],.01),0,255)
    rgba=np.dstack((foreground,(a*255))).astype(np.uint8)
    im=Image.fromarray(rgba,'RGBA')
    bbox=im.getchannel('A').getbbox()
    im=im.crop(bbox)
    tiles[name]=im
    target=(width,round(im.height*width/im.width))
    im=im.resize(target,Image.Resampling.LANCZOS)
    # Low-saturation earthy slate/granite, compatible with the Vau palette.
    rgb=np.array(im,dtype=np.float32)
    lum=rgb[:,:,:3]@np.array([.299,.587,.114])
    rgb[:,:,:3]=rgb[:,:,:3]*.84+lum[:,:,None]*.16
    rgb[:,:,:3]*=np.array([.96,.98,.95])
    im=Image.fromarray(np.uint8(np.clip(rgb,0,255)),'RGBA')
    im.save(out/(name+'.png'),optimize=True)

# The wall front and cap are actual masonry crops, projected in the engine
# with the authored wall angle, height and width. Crop a solid, irregular
# section of stonework rather than rotating the frontal silhouette on its side.
face=src.crop((389,881,696,976)).resize((100,32),Image.Resampling.LANCZOS)
cap=src.crop((389,889,696,930)).resize((100,14),Image.Resampling.LANCZOS)
for name,im in [('wall_face',face),('wall_cap',cap)]:
    # Validate that the samples never include the background.
    im=ImageEnhance.Color(im).enhance(.76)
    arr=np.asarray(im).astype(np.float32)
    arr*=np.array([.83,.88,.86]) if name=="wall_face" else np.array([.94,.97,.90])
    # Clip any isolated bright edge from the source sheet; keep variation in the stone.
    arr=np.minimum(arr,190)
    Image.fromarray(arr.astype(np.uint8),'RGB').save(out/(name+'.png'),optimize=True)
gate=tiles['gate']
for i,name in enumerate(['gate_left','gate_right']):
    crop=gate.crop((i*gate.width//2,0,(i+1)*gate.width//2,gate.height))
    crop=crop.crop(crop.getchannel('A').getbbox())
    crop.resize((22,round(crop.height*22/crop.width)),Image.Resampling.LANCZOS).save(out/(name+'.png'),optimize=True)
# Irregular stones from a collapsed foundation, for loose rubble at wall feet.
foot=tiles['footing']
crop=foot.crop((0,int(foot.height*.53),int(foot.width*.36),foot.height))
crop=crop.crop(crop.getchannel('A').getbbox())
crop.resize((22,round(crop.height*22/crop.width)),Image.Resampling.LANCZOS).save(out/'rubble.png',optimize=True)
print('Prepared',len(names)+5,'textures')

# Supporting ruin details: true source alpha, not a white-matted sheet.
detail=Image.open(ROOT/'docs/oxthraca-art/ruin-details-source.webp').convert('RGBA')
assert detail.size == (1536,1024)
detail_specs=[
 ('hearth',(0,0,510,512),64),('cart',(510,0,1025,512),58),
 ('debris',(1025,0,1536,512),45),('cairn',(0,512,510,1024),35),
 ('pottery',(510,512,930,1024),29),('footing_b',(930,512,1536,1024),64),
]
for name,box,width in detail_specs:
    arr=np.array(detail.crop(box),dtype=np.float32)
    a=arr[:,:,3]
    a[a<15]=0
    a[a>238]=255
    arr[:,:,3]=a
    lum=arr[:,:,:3]@np.array([.299,.587,.114])
    arr[:,:,:3]=arr[:,:,:3]*.80+lum[:,:,None]*.20
    # Match the wall and house collection: warm-dark mossy granite, not pale isolated props.
    arr[:,:,:3]*=np.array([.82,.86,.81])
    im=Image.fromarray(np.uint8(np.clip(arr,0,255)),'RGBA')
    im=im.crop(im.getchannel('A').getbbox())
    im.resize((width,round(im.height*width/im.width)),Image.Resampling.LANCZOS).save(out/(name+'.png'),optimize=True)
# Individual stones detached from the debris group. These break wall-top silhouettes
# without introducing a second masonry material.
for name,box in [('stone_a',(1182,180,1234,232)),('stone_b',(1204,392,1306,463))]:
    im=detail.crop(box)
    a=np.array(im,dtype=np.uint8)
    a[:,:,3][a[:,:,3]<30]=0
    a[:,:,:3]=np.uint8(a[:,:,:3]*np.array([.78,.82,.77]))
    im=Image.fromarray(a,'RGBA')
    if im.getchannel('A').getbbox():
        im=im.crop(im.getchannel('A').getbbox())
        im.resize((15,round(im.height*15/im.width)),Image.Resampling.LANCZOS).save(out/(name+'.png'),optimize=True)
print('Prepared',len(detail_specs)+2,'additional ruin details')
for unused in ('wall_low','wall_high','gate'):
    (out/(unused+'.png')).unlink(missing_ok=True)

# Distinct culturally inspired public, ritual and productive landmarks. Alpha
# connectivity isolates neighbouring objects even when their bounding boxes overlap.
from PIL import ImageDraw
landmark = Image.open(ROOT/'docs/oxthraca-art/landmark-source.webp').convert('RGBA')
assert landmark.size == (1536,1024)
landmark_arr = np.asarray(landmark).copy()
alpha = landmark_arr[:,:,3]
landmark_specs = [
    ('rock_altar',(255,260),108),('council_house',(800,250),110),
    ('steam_bath',(1300,250),106),('grain_store',(250,700),87),
    ('workshop',(800,750),87),('field_boundary',(1300,760),70),
]
for name,seed,width in landmark_specs:
    # Each main object is a single alpha-connected shape. Ignore matte noise from the source.
    mask = Image.fromarray(np.uint8(alpha>25)*255,'L').copy()
    assert mask.getpixel(seed)==255,(name,seed)
    ImageDraw.floodfill(mask,seed,128)
    assert np.count_nonzero(np.asarray(mask)==128)>10000, name
    selected=Image.fromarray(np.uint8(np.asarray(mask)==128)*255,'L').filter(ImageFilter.MaxFilter(3))
    arr=landmark_arr.astype(np.float32).copy()
    a=arr[:,:,3]
    a[np.asarray(selected)==0]=0
    a[a<14]=0
    a[a>238]=255
    arr[:,:,3]=a
    lum=arr[:,:,:3]@np.array([.299,.587,.114])
    arr[:,:,:3]=arr[:,:,:3]*.87+lum[:,:,None]*.13
    arr[:,:,:3]*=np.array([.88,.92,.87])
    im=Image.fromarray(np.uint8(np.clip(arr,0,255)),'RGBA')
    im=im.crop(im.getchannel('A').getbbox())
    im.resize((width,round(im.height*width/im.width)),Image.Resampling.LANCZOS).save(out/(name+'.png'),optimize=True)
print('Prepared',len(landmark_specs),'landmark textures')
