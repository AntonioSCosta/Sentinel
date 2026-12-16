import numpy as np
from PIL import Image
S=__import__('os').environ.get('R2H_WORK', 'work')
E=np.load(f'{S}/dem/elev_0.5.npy'); A=np.load(f'{S}/dem/acc_0.5.npy')
gy,gx=np.gradient(E,500.0)
sh=np.clip(0.55+(-gx*0.7+ -gy*0.7)*1.2,0,1)
e=np.clip(E/2000,0,1)
img=np.stack([sh*(0.45+0.5*e),sh*(0.55+0.3*e),sh*(0.35+0.4*e)],-1)
m=A>150; img[m]=[0.1,0.35,0.6]
m=A>3000; img[m]=[0,0.2,0.9]
im=Image.fromarray((img*255).astype('uint8')).resize((1120,1024),Image.NEAREST)
im.save(f'{S}/out/preview_rivers.png')
