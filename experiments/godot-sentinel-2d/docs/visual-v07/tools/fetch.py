# Fetch Terrarium elevation tiles (AWS Terrain Tiles) for a lon/lat box and mosaic them to a float32 .npy.
import sys, math, os, io, urllib.request, numpy as np
from PIL import Image
z=int(sys.argv[1]); lon0,lat0,lon1,lat1=map(float,sys.argv[2:6]); out=sys.argv[6]; cache=sys.argv[7]
def tx(lon): return (lon+180)/360*2**z
def ty(lat):
    r=math.radians(lat); return (1-math.log(math.tan(r)+1/math.cos(r))/math.pi)/2*2**z
x0,x1=int(tx(lon0)),int(tx(lon1)); y0,y1=int(ty(lat1)),int(ty(lat0))
os.makedirs(cache,exist_ok=True)
H=np.zeros(((y1-y0+1)*256,(x1-x0+1)*256),np.float32)
for y in range(y0,y1+1):
  for x in range(x0,x1+1):
    p=f"{cache}/{z}_{x}_{y}.png"
    if not os.path.exists(p):
      d=urllib.request.urlopen(f"https://s3.amazonaws.com/elevation-tiles-prod/terrarium/{z}/{x}/{y}.png",timeout=30).read()
      open(p,'wb').write(d)
    a=np.asarray(Image.open(p).convert('RGB'),np.float32)
    H[(y-y0)*256:(y-y0+1)*256,(x-x0)*256:(x-x0+1)*256]=a[...,0]*256+a[...,1]+a[...,2]/256-32768
# crop to exact box
px0=int((tx(lon0)-x0)*256); px1=int((tx(lon1)-x0)*256); py0=int((ty(lat1)-y0)*256); py1=int((ty(lat0)-y0)*256)
H=H[py0:py1,px0:px1]
np.save(out,H); print(H.shape,H.min(),H.max())
