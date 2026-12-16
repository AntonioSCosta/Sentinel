# Priority-flood depression filling (edges drain out) and D8 flow accumulation on the 0.5 km grid.
import numpy as np, heapq
S=__import__('os').environ.get('R2H_WORK', 'work')
E=np.load(f'{S}/dem/elev_0.5.npy').astype(np.float64)
h,w=E.shape; F=E.copy(); seen=np.zeros_like(E,bool); pq=[]
for y in range(h):
  for x in (0,w-1): heapq.heappush(pq,(F[y,x],y,x)); seen[y,x]=True
for x in range(w):
  for y in (0,h-1):
    if not seen[y,x]: heapq.heappush(pq,(F[y,x],y,x)); seen[y,x]=True
N=[(-1,-1),(-1,0),(-1,1),(0,-1),(0,1),(1,-1),(1,0),(1,1)]
order=[]
while pq:
  e,y,x=heapq.heappop(pq); order.append(y*w+x)
  for dy,dx in N:
    yy,xx=y+dy,x+dx
    if 0<=yy<h and 0<=xx<w and not seen[yy,xx]:
      seen[yy,xx]=True; F[yy,xx]=max(F[yy,xx],e+1e-3); heapq.heappush(pq,(F[yy,xx],yy,xx))
# receiver = steepest descent neighbour on filled surface
R=-np.ones(h*w,np.int64); Ff=F.ravel()
for dy,dx in N:
  pass
idx=np.arange(h*w).reshape(h,w); best=np.zeros((h,w)); 
for dy,dx in N:
  sh=np.full((h,w),np.inf); 
  ys=slice(max(dy,0),h+min(dy,0)); xs=slice(max(dx,0),w+min(dx,0))
  yd=slice(max(-dy,0),h+min(-dy,0)); xd=slice(max(-dx,0),w+min(-dx,0))
  sh[yd,xd]=F[ys,xs]
  drop=(F-sh)/np.hypot(dy,dx)
  m=drop>best; best[m]=drop[m]
  tgt=np.full((h,w),-1); tgt[yd,xd]=idx[ys,xs]
  R.reshape(h,w)[m]=tgt[m]
A=np.ones(h*w)
for i in reversed(order):
  r=R[i]
  if r>=0: A[r]+=A[i]
np.save(f'{S}/dem/acc_0.5.npy',(A.reshape(h,w)*0.25).astype(np.float32))  # km2
np.save(f'{S}/dem/recv_0.5.npy',R.reshape(h,w))
print('max basin km2',A.max()*0.25)
