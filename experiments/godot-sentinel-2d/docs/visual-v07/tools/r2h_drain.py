import numpy as np, pickle, sys
sys.path.insert(0,__import__('os').path.dirname(__import__('os').path.abspath(__file__)))
from r2h_lib import *
S=__import__('os').environ.get('R2H_WORK', 'work')
E=np.load(f'{S}/dem/elev_0.25.npy'); cell=0.25
row=lambda lat:int((41.595-lat)*110.57/cell)
inflows=[]
for lat,km2,name in [(41.52,42000,'north river'),(39.82,52000,'south river'),(40.58,6000,'tormes'),(40.12,4500,'tietar')]:
    y,x=lowest_edge(E,'e',row(lat),int(8/cell)); inflows.append((y,x,km2)); print(name,y,x,E[y,x])
A,R=drainage(E,cell,inflows,outlets='ws')
np.save(f'{S}/dem/acc_0.25.npy',A.astype(np.float32)); np.save(f'{S}/dem/recv_0.25.npy',R)
print('max',A.max())
