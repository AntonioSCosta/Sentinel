import numpy as np, pickle, sys
sys.path.insert(0,'/tmp/claude-0/s/268416436751/scratchpad/p1/scripts')
from r2h_lib import *
S='/tmp/claude-0/s/268416436751/scratchpad/p1'
E=np.load(f'{S}/dem/elev_0.25.npy'); cell=0.25
row=lambda lat:int((41.595-lat)*110.57/cell)
inflows=[]
for lat,km2,name in [(41.52,42000,'north river'),(39.82,52000,'south river'),(40.58,6000,'tormes'),(40.12,4500,'tietar')]:
    y,x=lowest_edge(E,'e',row(lat),int(8/cell)); inflows.append((y,x,km2)); print(name,y,x,E[y,x])
A,R=drainage(E,cell,inflows,outlets='ws')
np.save(f'{S}/dem/acc_0.25.npy',A.astype(np.float32)); np.save(f'{S}/dem/recv_0.25.npy',R)
print('max',A.max())
