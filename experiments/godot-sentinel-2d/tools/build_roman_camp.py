"""Rebuild the original camp artwork and scenario from the two source sheets.
Coordinates are combat tile centres. Grid, props and terrain share one layout.
"""
from pathlib import Path
import json, math, random
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'assets/locations/roman_camp'
OUT.mkdir(parents=True, exist_ok=True)
rng = random.Random(147)
W,H,T,P=64,40,16,176
names = [
 ('tents',['tent_a','tent_b','tent_c','store_tent','command','supply_awning','horse_picket','smith']),
 ('defenses',['tower_a','tower_b','gate_left','gate_right','palisade_front','palisade_side','supplies','hearth'])]
atlas=Image.new('RGBA',(480,480)); rects={}
for row,(sheet,ids) in enumerate(names):
 im=Image.open(ROOT/f'docs/roman-camp-art/{sheet}.webp').convert('RGBA')
 for i,id in enumerate(ids):
  x,y=i%4,i//4
  cell=im.crop((round(x*im.width/4),round(y*im.height/2),round((x+1)*im.width/4),round((y+1)*im.height/2)))
  a=cell.getchannel('A'); bbox=a.point(lambda n:255 if n>64 else 0).getbbox()
  cell=cell.crop(bbox); cell.thumbnail((114,114),Image.Resampling.LANCZOS)
  j=row*8+i; u,v=(j%4)*120+3,(j//4)*120+3
  atlas.paste(cell,(u,v)); rects[id]=[u,v,cell.width,cell.height]
atlas.save(OUT/'camp_props.png')
(ROOT/'data/scenarios/roman-camp-art.json').write_text(json.dumps(rects,indent=2)+'\n')
# Wall and ditch are separate blocked rings. Three real, wide passages.
X0,X1,Y0,Y1=20,55,5,30
def opening(x,y):
 return (35<=x<=41 and y>=28) or (15<=y<=20 and x<=22) or (45<=x<=50 and y<=7)
def ring(x,y,r):
 return ((x in (X0-r,X1+r) and Y0-r<=y<=Y1+r) or (y in (Y0-r,Y1+r) and X0-r<=x<=X1+r))
def px(x,y): return [x*16+8,y*16+8]
kinds=[]; elev=[]; cost=[]; cover=[]; props=[]
def prop(kind,x,y,model='',length=34,rot=0):
 props.append(dict(kind=kind,tile=[x,y],px=px(x,y),model=model,length=length,rot=rot,canopy=kind.startswith('tree')))
def block(x,y):
 if 0<=x<W and 0<=y<H:
  i=y*W+x; kinds[i]='CRAG'; cost[i]=0; cover[i]=0.1
for y in range(H):
 for x in range(W):
  inside=X0<x<X1 and Y0<y<Y1
  road=(35<=x<=41 and y>=12) or (15<=y<=20 and x<=41) or (45<=x<=50 and y<=18)
  b=(ring(x,y,0) or ring(x,y,2)) and not opening(x,y)
  kinds.append('CRAG' if b else ('ROAD' if road else ('MEADOW' if inside else 'GRASS')))
  cost.append(0 if b else (1 if road or inside else 1.12)); elev.append(0); cover.append(.05 if inside else .18)
# Real wall geometry per tile, with upright stake posts. Gate pier art connects to the wall endpoints.
for y in range(Y0,Y1+1):
 for x in range(X0,X1+1):
  if ring(x,y,0) and not opening(x,y):
   prop('camp_wall',x,y,'palisade_front',16,0 if y in (Y0,Y1) else math.pi/2)
for x,y,m in [(20,5,'tower_a'),(55,5,'tower_b'),(20,30,'tower_b'),(55,30,'tower_a')]:
 prop('camp_building',x,y,m,49)
for x,y,m in [(34,30,'gate_left'),(42,30,'gate_right'),(44,5,'gate_left'),(51,5,'gate_right'),(20,14,'gate_left'),(20,21,'gate_right')]:
 prop('camp_building',x,y,m,36)
# Footprints describe the physical base, not the height of roofs.
buildings=[
 ('tent_a',25,12,53,3,2),('tent_b',30,12,53,3,2),
 ('tent_c',25,23,53,3,2),('tent_a',30,23,53,3,2),
 ('tent_b',25,27,53,3,2),('tent_c',30,27,53,3,2),
 ('tent_b',45,12,53,3,2),('tent_a',51,12,53,3,2),
 ('tent_c',45,22,53,3,2),('tent_b',51,22,53,3,2),
 ('command',38,10,105,6,3),('store_tent',26,8,66,4,2),
 ('smith',51,8,56,3,2),('horse_picket',49,27,89,5,2),
 ('supply_awning',29,19,62,3,2),('supplies',32,8,31,2,1),
 ('hearth',44,27,31,2,1)]
for model,x,y,w,bw,bh in buildings:
 prop('camp_building',x,y,model,w)
 for yy in range(y-bh+1,y+1):
  for xx in range(x-bw//2,x+(bw+1)//2): block(xx,yy)
# Exterior vegetation, not in approach lanes; passable small brush, solid trees & boulders.
for _ in range(125):
 x,y=rng.randrange(1,63),rng.randrange(1,39)
 if 16<=x<=59 and 1<=y<=34 or (33<=x<=43 and y>=34) or (14<=y<=21 and x<=22): continue
 if cost[y*W+x]<=0 or any(p['tile']==[x,y] for p in props): continue
 kind=rng.choice(['bush_heather','bush_heather','boulder_granite','tree_cork_oak','tree_pine'])
 prop(kind,x,y)
 if kind!='bush_heather': block(x,y)
# Texture: layered mottled heath, compacted earth and realistic shadows in ditch / berm.
iw,ih=W*T+P*2,H*T+P*2
Y,X=np.mgrid[-P:H*T+P,-P:W*T+P].astype(np.float32)
rs=np.random.default_rng(147)
def noise(step):
 a=rs.integers(0,256,(max(2,ih//step),max(2,iw//step)),dtype=np.uint8)
 return np.asarray(Image.fromarray(a).resize((iw,ih),Image.Resampling.BICUBIC)).astype(np.float32)/255-.5
n=noise(65)*25+noise(17)*17+noise(3)*10+rs.normal(0,2.4,(ih,iw))
def mix(src,dst,a): return src*(1-a[...,None])+np.array(dst)*a[...,None]
# Signed rectangular distance, softer edges with slight irregularity.
d=np.maximum(np.maximum((X0*16+8)-X,X-(X1*16+8)),np.maximum((Y0*16+8)-Y,Y-(Y1*16+8)))
j=noise(24)*5
interior=np.clip((-d-3+j)/13,0,1)
a=np.tile(np.array([105.,113.,72.]),(ih,iw,1))+n[...,None]
a=mix(a,np.array([145,119,85]),interior*.94)+n[...,None]*.32
# Worn, irregular lanes blend into trampled grass rather than hard-edged rectangles.
def soft_band(v, width, fade):
 return np.clip((width+fade-np.abs(v))/fade,0,1)
south=soft_band(X-616+noise(72)*22,29,25)*np.clip((Y-162)/45,0,1)
west=soft_band(Y-288+noise(90)*18,27,24)*np.clip((646-X)/57,0,1)
north=soft_band(X-768+noise(65)*16,22,22)*np.clip((300-Y)/35,0,1)
lanes=np.maximum(np.maximum(south,west),north)
a=mix(a,[169,143,108],lanes*.48*interior)
a=mix(a,[153,129,91],lanes*.80*(1-interior))
# Lichen/grass islands, worn spaces around the tents, darker patches of settled earth.
grass=np.clip((noise(51)+noise(15)*.32-.09)*2.1,0,.60)
a=mix(a,[108,111,72],grass*interior*(1-lanes*.85))
for model,x,y,w,bw,bh in buildings:
 qx,qy=px(x,y)
 foot=np.exp(-(((X-qx)/(w*.82))**2+((Y-qy+5)/(w*.37))**2))
 a=mix(a,[132,109,78],foot*.30)
# Carved ditch and raised, grassy berm. Soft transitions follow the wall,
# but exposed soil at both faces and a shaded trench floor give them depth.
gap=np.maximum(np.maximum(
 soft_band(X-616,43,9)*np.clip((Y-444)/25,0,1),
 soft_band(Y-288,40,9)*np.clip((365-X)/30,0,1)),
 soft_band(X-768,38,9)*np.clip((122-Y)/25,0,1))
closed=1-gap
ditch=np.clip((13-np.abs(d-33+j))/5,0,1)*closed
bank=np.exp(-((d-12+j)/10)**2)*closed
a=mix(a,[82,66,45],ditch*.96)
a=mix(a,[124,116,76],bank*.92)
# Narrow exposed banks, bright inner earth edge and dark outer cut face.
a=mix(a,[161,135,94],np.exp(-((d-20+j)/3.3)**2)*closed*.85)
a=mix(a,[65,53,36],np.exp(-((d-42+j)/3.8)**2)*closed*.89)
a=mix(a,[170,145,101],np.exp(-((d-47+j)/3.4)**2)*closed*.62)
a+=n[...,None]*(.35+.24*ditch[...,None])
a+=lanes[...,None]*noise(7)[...,None]*9
im=Image.fromarray(np.uint8(np.clip(a,0,255)),'RGB')
draw=ImageDraw.Draw(im,'RGBA')
for i in range(10500):
 x,y=rng.randrange(iw),rng.randrange(ih)
 dx,dy=x-P,y-P; inside=328<dx<888 and 88<dy<488
 col=(74,59,39,42) if inside else (52,68,35,55)
 if rng.random()<.45: col=(199,182,129,55)
 draw.line((x,y,x+rng.choice([1,2,3]),y+rng.choice([0,1,-1])),fill=col,width=1)
# cart wheel ruts in the main gate approach, subtly curved
for off in (-13,13):
 points=[(P+616+off+math.sin(y*.025)*2,P+y) for y in range(488,790,4)]
 draw.line(points,fill=(89,69,43,78),width=2)
im.save(OUT/'roman-camp-ground.jpg',quality=92,subsampling=0)
def squad(id,name,x,y,heading,role,n,hero=False,officer=False):
 return dict(id=id,name=name,px=px(x,y),heading=heading,roles=(['viriato'] if hero else [])+[role]*n,officer=officer,scout=role=='velite',order='defend')
spawns=[squad(1,'Wolves',34,36,-math.pi/2,'espadeiro',5,True),squad(2,'Bears',41,36,-math.pi/2,'lanceiro',5),squad(3,'Ravens',12,18,0,'fundeiro',5)]
# 24 soldiers, 17 legionaries and 7 velites.
romans=[squad(101,'Main Gate Guard',38,27,math.pi/2,'legionario',6),squad(102,'West Gate Guard',23,17,math.pi,'legionario',6),squad(103,'Commander’s Guard',38,15,math.pi/2,'legionario',5,officer=True),squad(104,'West Skirmishers',25,16,math.pi,'velite',4),squad(105,'Courtyard Reserve',47,17,math.pi/2,'velite',3)]
def exit(id,name,x,y):
 p=px(x,y); return dict(id=id,name=name,center=p,rect=[p[0]-35,p[1]-27,70,54])
battle=dict(id='roman-camp',type='camp_assault',title='Roman Marching Camp',subtitle='Breach the gates. Seize the command courtyard and defeat the garrison.',camera_focus=px(34,20),camera_zoom=1.3,allow_extract_victory=False,time_limit_s=420,mission_zone=px(38,15),mission_radius=53,mission_hold_s=15)
data=dict(format='sentinel.godot2d.scenario/1',export='sentinel.godot2d.export/1',id='roman-camp',title=battle['title'],seed=147,tile_px=16,grid=dict(w=W,h=H,kinds=kinds,elev=elev,cost=cost,cover=cover),props=props,road=dict(waypoints=[px(38,39),px(38,30),px(38,15),px(47,15),px(47,5),px(47,1)]),trails=[[px(3,18),px(20,18),px(38,18)]],exits=[exit('south','south approach',38,38),exit('west','west approach',3,18)],prep_anchors=[],objectives=[],spawns=spawns,roman_column=romans,battle=battle,metadata=dict(battlefield_art='roman_camp',ground_texture='res://assets/locations/roman_camp/roman-camp-ground.jpg',ground_padding=P))
(ROOT/'data/scenarios/roman-camp.json').write_text(json.dumps(data,separators=(',',':'))+'\n')
