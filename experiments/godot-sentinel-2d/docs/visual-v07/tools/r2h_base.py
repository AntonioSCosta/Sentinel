# Reproject the Terrarium mosaic to a local equirectangular grid in km and derive drainage.
import numpy as np, math, heapq, json, sys
S=__import__('os').environ.get('R2H_WORK', 'work')
z=10; LON0,LAT0,LON1,LAT1=-8.65,39.12,-5.0,41.78
H=np.load(f'{S}/dem/z10.npy')
def tx(lon): return (lon+180)/360*2**z*256
def ty(lat):
    r=np.radians(lat); return (1-np.log(np.tan(r)+1/np.cos(r))/np.pi)/2*2**z*256
ox,oy=int(tx(LON0)),int(ty(LAT1))
# target window (km) chosen for R2-H
W_KM,H_KM=280,256
CLON,CLAT=float(sys.argv[1]),float(sys.argv[2])   # window centre
RES=float(sys.argv[3]) # km per px
kx=111.32*math.cos(math.radians(CLAT)); ky=110.57
nx,ny=int(W_KM/RES),int(H_KM/RES)
xs=(np.arange(nx)+0.5)*RES-W_KM/2; ys=(np.arange(ny)+0.5)*RES-H_KM/2
lon=CLON+xs/kx; lat=CLAT-ys/ky
LON,LAT=np.meshgrid(lon,lat)
px=tx(LON)-ox; py=ty(LAT)-oy
x0=np.floor(px).astype(int); y0=np.floor(py).astype(int); fx=px-x0; fy=py-y0
x0=np.clip(x0,0,H.shape[1]-2); y0=np.clip(y0,0,H.shape[0]-2)
E=(H[y0,x0]*(1-fx)*(1-fy)+H[y0,x0+1]*fx*(1-fy)+H[y0+1,x0]*(1-fx)*fy+H[y0+1,x0+1]*fx*fy).astype(np.float32)
np.save(f'{S}/dem/elev_{RES}.npy',E)
print('elev',E.shape,E.min(),E.max(),'lon',lon[0],lon[-1],'lat',lat[-1],lat[0])
