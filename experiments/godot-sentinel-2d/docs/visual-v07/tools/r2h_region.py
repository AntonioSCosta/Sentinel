import numpy as np, sys, json
sys.path.insert(0, __import__('os').path.dirname(__import__('os').path.abspath(__file__)))
from r2h_paint import *
S = __import__('os').environ.get('R2H_WORK', 'work')
E = np.load(f'{S}/dem/elev_0.125.npy'); E = np.maximum(E, 0)
A = np.load(f'{S}/dem/acc_0.25.npy'); R = np.load(f'{S}/dem/recv_0.25.npy')
h, w = E.shape
yy, xx = np.mgrid[0:h, 0:w]
south = ss(yy / h, 0.35, 1.0) * 0.8 + ss(xx / w, 0.5, 1.0) * 0.35   # warmer, drier south and east
wet = 1 - ss(xx / w, 0.05, 0.75)                                       # Atlantic influence from the west
settle = None
if len(sys.argv) > 1:
    settle = np.load(sys.argv[1])
img, info = paint(E, 125, A, R, 0.25, 2, seed=11, exag=3.6, tree_r=1.0, tree_step=2, lat_south=np.clip(south,0,1), west_wet=wet, settle=settle)
img, lines = draw_rivers(img, A, R, 2, 260, lambda a: 0.7 + 0.03 * np.sqrt(a), ss_=2, smooth=3)
np.save(f'{S}/out/region_img.npy', img.astype(np.float32))
Image.fromarray((img * 255).astype(np.uint8)).save(f'{S}/out/region_raw.png')
Image.fromarray((img * 255).astype(np.uint8)).resize((1120, 1024), Image.LANCZOS).save(f'{S}/out/region_half.png')
