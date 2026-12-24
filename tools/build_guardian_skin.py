"""Bake a seamless reef-scale diffuse map with nacre ridges and mottling."""
from pathlib import Path
import numpy as np
from PIL import Image

rng = np.random.default_rng(342)
y,x = np.mgrid[:512,:512]/512.
def noise(n):
    field = rng.uniform(-1,1,(n,n))
    u,v = x*n,y*n
    i,j = u.astype(int),v.astype(int)
    a,b = u-i,v-j
    a,b=a*a*(3-2*a),b*b*(3-2*b)
    return ((1-a)*field[j,i]+a*field[j,(i+1)%n])*(1-b)+b*((1-a)*field[(j+1)%n,i]+a*field[(j+1)%n,(i+1)%n])

coarse=noise(6)
cloud=coarse+.63*noise(12)+.32*noise(27)+.14*noise(56)
u=x*20+.55*noise(5)+.11*noise(21)
v=y*24+.65*noise(6)+.16*noise(18)
# Overlapping rows with a bright leading lip and recessed base.
dx=(u+.5*(np.floor(v)%2))%1-.5
dy=(v+.44*dx*dx*3)%1
micro=noise(126)
rim=np.exp(-((dy-.12)/.077)**2)
s=1-.26*dy-.28*(dy>.89)+.14*rim+.09*micro+.047*noise(245)
s*=.95-.31*np.exp(-((cloud+.12)/.19)**2)
c=s[:,:,None]*np.array([218,241,248])[None,None]
c+=np.clip(cloud-.42,0,.38)[:,:,None]*np.array([201,83,-54])
c+=((noise(53)>.62)&(cloud>.24))[:,:,None]*[101,75,60]
c[:8,:8]=255
Image.fromarray(c.clip(0,255).astype('uint8')).save(Path(__file__).resolve().parents[1]/'assets/ocean/shelf_scales.webp',quality=94)
