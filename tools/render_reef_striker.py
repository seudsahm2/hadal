"""Render the submarine menu art directly from its show mesh with a depth buffer.
This is a build-time software renderer. The in-race mesh stays fully 3D.
"""
import math
import numpy as np
from PIL import Image
from build_reef_striker import make,finish,OUT,ids,axle

def unit(v):
    return v/np.maximum(np.linalg.norm(v,axis=-1,keepdims=True),1e-9)

def draw(azimuth, elevation, file,ray):
    v=unit(np.array([math.sin(azimuth),elevation,math.cos(azimuth)]))
    x=unit(np.cross(v,[0,1,0]))
    up=np.cross(x,v)
    matrix=np.stack((x,-up,v))
    width,height=2048,1280
    layers=[]
    for (group,m),(p,t,n) in make(2,ray).items():
        p=np.asarray(p)
        if group!='keel':p+=np.array([int(group.split('_')[1])*axle(ray),-.09,-5.83])
        layers.append((p@matrix.T,t,np.asarray(n),m))
    pp=np.concatenate([p for p,_,_,_ in layers])
    scale=.922*min(width/np.ptp(pp[:,0]),height/np.ptp(pp[:,1]))
    mid=(pp.min(0)[:2]+pp.max(0)[:2])/2
    depth=np.full((height,width),-99.,np.float32)
    normal=np.zeros((height,width,3),np.float32)
    mats=np.zeros((height,width),np.uint8)
    for xyz,tri,n,m in layers:
        xyz[:,:2]=(xyz[:,:2]-mid)*scale+[width/2,height/2]
        for i,j,k in tri:
            p=xyz[i];q=xyz[j];r=xyz[k]
            u=q-p;w=r-p
            det=u[0]*w[1]-u[1]*w[0]
            if abs(det)<.00001: continue
            lo,top=np.floor(np.minimum(np.minimum(p,q),r)[:2]).astype(int)
            hi,bot=np.ceil(np.maximum(np.maximum(p,q),r)[:2]).astype(int)+1
            Y,X=np.ogrid[top:bot,lo:hi]
            a=((X-p[0])*w[1]-(Y-p[1])*w[0])/det
            b=((Y-p[1])*u[0]-(X-p[0])*u[1])/det
            z=p[2]+a*u[2]+b*w[2]
            dst=depth[top:bot,lo:hi]
            mask=(a>=0)&(b>=0)&(a+b<=1)&(z>dst)
            if not mask.any():continue
            dst[mask]=z[mask]
            normal[top:bot,lo:hi][mask]=n[i]+a[mask,None]*(n[j]-n[i])+b[mask,None]*(n[k]-n[i])
            mats[top:bot,lo:hi][mask]=list(finish).index(m)
    result=np.zeros((height,width,4),np.uint8)
    def midmap(t):return np.exp(-np.square(t))
    for top in range(0,height,64):
        region=np.s_[top:top+64,:]
        y,xp=np.where(depth[region]>-98)
        if not len(y):continue
        y+=top
        z=depth[y,xp]
        pos=np.c_[(np.c_[xp,y]-[width/2,height/2])/scale+mid,z]@matrix
        xx,hh,zz=pos.T
        N=unit(normal[y,xp])
        ids=mats[y,xp]
        colors=np.asarray(list(finish.values()))[ids]
        base=colors[:,:3]**1.55
        metal,rough=colors[:,3],colors[:,4]
        def material(m):return ids==list(finish).index(m)
        ceramic=material('Cobalt' if ray else 'Porcelain')
        glass=material('Sapphire')
        # Paint cut lines, anti-slip pads, a racing stripe and inspection marks
        # in hull coordinates. The primer stays visible at the panel edges.
        def band(field,w):return np.abs(field)<w
        def paint(mask,c):base[ceramic & mask]=c
        lateral=np.abs(xx)
        seam=np.abs((zz+hh*.19+.14)%1.54-.77)
        paint((seam<.013)|(band(hh-.083,.012)),[.022,.039,.055])
        paint(band(hh-.018,.054),[.056,.075,.088])
        paint((lateral>2.3)&band(zz+2.44,.067),[.98,.53,.06] if ray else [.94,.092,.009])
        paint((lateral>2.3)&band(zz+2.22,.027),[.088,.10,.114])
        paint((hh>1.68)&band(zz-.4,.031),[.025,.036,.046])
        for i,line in enumerate(['1110111','1010101','1010111','1010001','1110111'] if ray else ['1110111','1010001','1010010','1010100','1110100']):
            for j,ink in enumerate(line):
                if ink=='1':
                    if ray:
                        mask=material('Carbon')&(lateral>3.1)&band(zz-.63-j*.119,.061)&band(hh+.04+i*.079,.04)
                        base[mask]=[.63,.74,.91]
                    else:paint((lateral>1.85)&band(zz-.63-j*.119,.061)&band(hh-.69+i*.079,.04),[.008,.023,.039])
        ao=np.zeros(len(xp))
        for j in range(20):
            a=j*2.399963
            d=(.05+.65*((j*7)%20)/20)*scale
            ix=(xp+int(math.cos(a)*d)).clip(0,width-1)
            iy=(y+int(math.sin(a)*d)).clip(0,height-1)
            dz=depth[iy,ix]-z
            horizon=(dz*scale-.52*d)/d
            ao+=np.clip(horizon,0,1)*np.clip(1-np.abs(dz)*.55,0,1)
        occlusion=np.exp(-.12*ao)
        nv=np.abs(N@v)
        refl=2*(N@v)[:,None]*N-v
        key=unit(np.array([-.41,.79,.47]))
        sun=np.maximum(N@key,0)
        diffuse=.18+.31*(N[:,1]+1)+1.23*sun
        base[glass]=[.003,.026,.049]
        c=base*diffuse[:,None]*np.array([.89,.98,1.03])
        c*=occlusion[:,None]
        # Long studio softboxes reflected in wet metal, black polymer and glass.
        rx,ry,rz=refl.T
        env=(.07+.13*np.clip(ry,0,1)+.58*midmap((ry-.37-.14*rx)/.078)
             +.39*midmap((ry-.65)/.021)+.7*midmap((rx+.63)/.057)*(ry>.1)
             +.52*midmap((rz-.47)/.032)*(ry>0))
        shine=(.084+.21*metal)*env+.94*np.power(np.maximum(refl@key,0),48)
        shine[glass]*=1.95
        c+=shine[:,None]*np.array([.6,.88,1.0])*occlusion[:,None]
        c+=((1-nv)**4*.51)[:,None]*[.28,.74,1]
        for m in ['Emissive_Cyan','Emissive_Ice','Emissive_Running']:
            c[material(m)]=np.array(finish[m][:3])*3
        # Filmic highlight shoulder.
        c=np.maximum(0,c)
        c=c*(2.51*c+.03)/(c*(2.43*c+.59)+.14)
        result[y,xp,:3]=np.clip(c**.5*254,0,255).astype(np.uint8)
        result[y,xp,3]=255
    # Resolve a 2x2 sampling grid to premultiplied coverage.
    pix=result.astype(np.float32).reshape(height//2,2,width//2,2,4).mean((1,3))
    pix[:,:,:3]*=255/np.maximum(1,pix[:,:,3:])
    Image.fromarray(pix.clip(0,255).astype(np.uint8)).save(file)

if __name__=='__main__':
    for ray in [False,True]:draw(.91,.51,OUT.parents[1]/'images'/f'ship_{ids[ray]}.png',ray)

