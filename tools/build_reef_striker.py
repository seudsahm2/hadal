"""Build both starter attack submarines at three levels of detail.
Run with python tools/build_reef_striker.py from the project root.
Model coordinates are metres, +Z forward, +Y up. No source mesh required.
"""
from pathlib import Path
from collections import defaultdict
import json
import struct
import math
import numpy as np

OUT = Path(__file__).resolve().parents[1] / 'assets/models/ships_lod'
ids=['rov7_tidelance','uaf9_shadow_ray']
def axle(ray): return 1.82 if ray else 1.55
# Linear paint values tuned for the game's underwater lights.
finish = {
 'Carbon':(.041,.066,.107,.82,.24), 'Brass':(.93,.51,.129,.85,.26),
 'Cobalt':(.054,.19,.39,.71,.21),
 'Porcelain':(.59,.66,.72,.44,.29), 'Silver':(.32,.41,.47,.86,.28),
 'Undersuit':(.029,.048,.073,.91,.31), 'Gasket':(.009,.017,.028,.97,.7),
 'Oxide':(.86,.127,.028,.43,.35), 'Ember':(.47,.049,.009,.5,.32),
 'Sapphire':(.002,.03,.063,.98,.09), 'Reflection':(.038,.17,.26,.92,.14),
 'Intake':(.067,.104,.114,.78,.44), 'Titanium':(.17,.23,.29,.92,.26),
 'Emissive_Cyan':(.04,.89,.97,.55,.14), 'Emissive_Running':(1,.235,.05,.5,.3),
 'Emissive_Ice':(.55,.95,1,.5,.1),
}

def make(level,ray=False):
    shaft=axle(ray)
    data=defaultdict(lambda:([],[],[]))
    n=(10,16,24)[level]
    def mesh(m,points,faces,group='keel'):
        P,T,N=data[group,m]
        p=np.array(points,dtype=float)
        t=np.array(faces,dtype=int)
        a,b,c=p[t[:,0]],p[t[:,1]],p[t[:,2]]
        normals=np.cross(b-a,c-a)
        valid=np.linalg.norm(normals,axis=1)>1e-10
        t,normals=t[valid],normals[valid]
        normals/=np.linalg.norm(normals,axis=1)[:,None]
        accum=np.zeros_like(p)
        for j in range(3):
            np.add.at(accum,t[:,j],normals)
        length=np.linalg.norm(accum,axis=1)
        accum[length<1e-9]=[0,1,0]
        accum/=np.linalg.norm(accum,axis=1)[:,None]
        T.extend((t+len(P)).tolist())
        P.extend(p.tolist())
        N.extend(accum.tolist())

    def loft(m,rows,sides=n,power=.74,group='keel',closed=True,skin=None):
        # Keep distinct long plates out of each other's depth bins.
        core=rows
        rows=[rows[0]]
        for a,b in zip(core,core[1:]):
            count=max(1,math.ceil((b[0]-a[0])/(1.06,.65,.37)[level]))
            rows.extend(tuple(x+(y-x)*u/count for x,y in zip(a,b)) for u in range(1,count+1))
        # Rows from aft to bow. Offset superellipses define the chines.
        p,t=[],[]
        def shape(x): return math.copysign(abs(x)**power,x)
        for j,(z,x,y,w,h) in enumerate(rows):
            for i in range(sides):
                theta=math.tau*i/sides
                p.append([x+w*shape(math.cos(theta)),y+h*shape(math.sin(theta)),z])
                if j and (skin is None or skin(theta,z)):
                    a=(j-1)*sides+i
                    b=(j-1)*sides+(i+1)%sides
                    t.extend([[a,b,a+sides],[b,b+sides,a+sides]])
        if closed:
            b=len(p)-sides
            for i in range(1,sides-1):
                t.extend([[0,i+1,i],[b,b+i,b+i+1]])
        if rows[-1][0] < rows[0][0]: t=[tri[::-1] for tri in t]
        mesh(m,p,t,group)

    def panel(m,pts,group='keel'):
        # Clockwise or anticlockwise deck polygons. Exterior normal up.
        p=np.asarray(pts)
        if np.cross(p[1]-p[0],p[2]-p[0])[1]<0: p=p[::-1]
        mesh(m,p,[[0,i,i+1] for i in range(1,len(pts)-1)],group)

    def rail(m,x,h,z1,z2,w,d):
        loft(m,[(z1,x,h,w,d),(z2,x,h,w,d)],6,.46)

    def band(m,x,y,z,r,t,deep):
        loft(m,[(z,x,y,r,r),(z+deep,x,y,r,r)],n,1,closed=False)
        loft(m,[(z,x,y,r,r),(z-.003,x,y,r-t,r-t)],n,1,closed=False)

    # The submarine's continuous pressure hull, with a blunt sonar bulb,
    # a pinched stern, and a flattened keel. Each interval owns its paint.
    def hull(rows,paints,sides=n,exp=1.0):
        for j,m in enumerate(paints):
            loft(m,rows[j:j+2],sides,exp,closed=False)
    def post(m,x,z,y0,y1,r,top=None):
        p=[]; t=[]
        sides=8+4*level
        for y,rad in [(y0,r),(y1,top if top!=None else r)]:
            for j in range(sides):
                a=2*math.pi*j/sides
                p.append([x+rad*math.cos(a),y,z+rad*math.sin(a)])
        for i in range(sides):
            j=(i+1)%sides
            t.extend([[i,i+sides,j],[j,i+sides,j+sides]])
        for i in range(1,sides-1):
            t.append([sides,sides+i+1,sides+i])
        mesh(m,p,t)
    def disk(m,x,y,z,r,depth=.05):
        loft(m,[(z,x,y,r,r),(z+depth,x,y,r,r)],n,1)
    paint='Cobalt' if ray else 'Porcelain'
    trim='Brass' if ray else 'Oxide'
    skin='Carbon' if ray else 'Undersuit'
    light='Emissive_Ice' if ray else 'Emissive_Cyan'
    w=1.82 if ray else 1.62
    hp=.70 if ray else .95
    profile=[(-5.31,0,-.06,.24,.34),(-4.67,0,0,1,.89),(-3.9,0,0,1.27,1.12),
        (-3.69,0,0,1.32,1.16),(-2.44,0,0,w-.06,1.35),(-.4,0,0,w,1.41),
        (2.32,0,0,w,1.38),(2.54,0,0,w-.01,1.37),(3.75,0,0,w-.11,1.29),
        (4.34,0,0,w-.21,1.19),(4.46,0,0,w-.245,1.15),(5.2,0,.02,1.12,.9),
        (5.66,0,.02,.73,.61),(5.91,0,.03,.28,.26),(5.95,0,.03,.01,.01)]
    hull(profile,[skin,skin,trim,paint,paint,paint,trim,paint,paint,'Titanium',skin,skin,'Gasket','Intake'],n,hp)
    disk('Titanium',0,-.06,-5.39,.38,.36)
    disk('Gasket',0,-.06,-5.43,.296,.08)
    disk(trim,0,-.06,-5.47,.17,.06)
    disk(light,0,-.06,-5.485,.086,.02)
    # A raised missile deck and a functional sail with a wraparound bridge,
    # optronic masts and depth planes. No glazed aircraft canopy.
    loft(skin,[(-4.86,0,.54,.29,.21),(-3.1,0,1.03,.77,.27),
         (-1.44,0,1.29,.92,.21),(2.96,0,1.24,.84,.22),(4.08,0,1.05,.5,.18)],8,.42)
    mastZ=.34 if ray else 1.09
    z=mastZ
    if ray:
        # Low-observable swept sail with a continuous optical band.
        loft('Carbon',[(z-2,0,1.48,.27,.12),(z-.71,0,1.86,.69,.59),
          (z+.64,0,1.91,.73,.45),(z+2.19,0,1.49,.4,.17)],10,.38)
        loft('Brass',[(z-1.07,0,2.02,.64,.06),(z+.72,0,2.01,.74,.062),
          (z+1.97,0,1.596,.43,.054)],8,.43)
        loft('Sapphire',[(z-1.23,0,2.18,.46,.15),(z-.67,0,2.32,.68,.235),
          (z+.53,0,2.29,.73,.227),(z+1.52,0,1.93,.47,.129)],12,.48)
        loft('Cobalt',[(z-1.39,0,2.19,.36,.081),(z-.57,0,2.53,.662,.105),
          (z+.59,0,2.46,.686,.104),(z+1.473,0,2.021,.503,.058)],10,.5)
        post('Intake',0,z,2.46,2.84,.216,.165)
        post('Brass',0,z,2.837,2.91,.169)
        post('Carbon',0,z,2.909,3.17,.146)
        post('Emissive_Ice',0,z,3.171,3.21,.117)
        rail('Emissive_Cyan',0,.03,5.7,5.952,.26,.034)
    else:
        loft(paint,[(z-2.2,0,1.43,.23,.09),(z-1.25,0,1.62,.47,.42),
             (z-.92,0,1.85,.51,.69),(z+.48,0,1.81,.56,.74),
             (z+.84,0,1.68,.5,.59),(z+1.25,0,1.41,.35,.19)],10,.42)
        loft(trim,[(z-1.09,0,2.17,.34,.11),(z-.53,0,2.16,.538,.105),
               (z+.67,0,2.16,.569,.103),(z+.9,0,2.13,.46,.083)],8,.4)
        loft('Sapphire',[(z-1.07,0,2.41,.38,.13),(z-.81,0,2.41,.546,.19),
                (z+.53,0,2.4,.577,.18),(z+.864,0,2.4,.382,.159)],12,.48)
        loft(skin,[(z-.99,0,2.573,.29,.08),(z-.69,0,2.58,.54,.084),
                  (z+.56,0,2.57,.55,.083),(z+.814,0,2.57,.38,.048)],10,.5)
        for i in range(2 if not ray else 3):
            x=.22*(1-i) if ray else (.17 if i else -.17)
            b=z-.42+i*.32; h=3.05+.29*(i%2)
            post('Titanium',x,b,2.59,h,.066,.044)
            post('Gasket',x,b,h-.07,h+.093,.093)
            rail(light,x,h+.03,b+.06,b+.124,.052,.033)
    post('Silver',0,3.31,1.367,1.504,.393)
    post('Intake',0,3.31,1.49,1.531,.31)
    post(trim,0,3.31,1.53,1.56,.175)
    if not ray:
        # Mag-winch throat in the forward sonar housing.
        disk('Silver',0,-.18,5.81,.248,.22)
        disk('Gasket',0,-.18,6.03,.186,.075)
        disk('Oxide',0,-.18,6.10,.085,.054)
    for s in [-1,1]:
        x=s*shaft
        # Twin cylindrical ballast pods with recessed tube doors on the bow.
        r=.88 if ray else .754
        tank=[(-5.97,x,-.09,.859,.859),(-5.72,x,-.09,.91,.91),(-5.47,x,-.09,.886,.886),
            (-5.2,x,-.09,.91,.91),(-4.38,x,-.06,.93,.93),(-3.36,x,0,r+.076,r+.086),
            (-3.16,x,0,r+.08,r+.09),(1.76,x,0,r+.073,r+.08),(1.95,x,0,r+.07,r+.082),
            (3.78,x,0,r,r),(4.25,x,0,r-.08,r-.08),(4.41,x,0,r-.146,r-.146)]
        hull(tank,['Titanium',trim,skin,paint,paint,trim,paint,trim,paint,skin,'Silver'])
        disk('Gasket',x,0,4.365,r-.15,.045)
        for y in [-.266,.266]:
            disk('Titanium',x,y,4.391,.254,.072)
            disk('Intake',x,y,4.456,.195,.042)
            disk('Gasket',x,y,4.496,.153,.01)
        # Annular duct, guide vanes, bronze scimitar propellers.
        band('Silver',x,-.09,-5.974,.86,.088,.036)
        band(light,x,-.09,-5.977,.777,.037,.12)
        loft('Gasket',[(-5.24,x,-.09,.65,.65),(-5.97,x,-.09,.741,.741)],n,1,closed=False)
        disk('Intake',x,-.09,-5.39,.75,.06)
        disk('Titanium',x,-.09,-5.968,.197,.449)
        disk(trim,x,-.09,-5.989,.124,.054)
        for i in range(7 if not ray else 9):
            a=i*math.tau/(7 if not ray else 9)
            def pt(rad,theta,d):return [rad*math.cos(a+theta*s),rad*math.sin(a+theta*s),d]
            p=[pt(.145,0,0),pt(.44,.06,.034),pt(.695,.42,.07),pt(.708,.64,.04),
               pt(.54,.626,-.04),pt(.24,.39,-.055),pt(.143,.33,-.037)]
            mesh('Brass' if not ray else 'Silver',p,[f[::(-s)] for f in [[0,1,5],[0,5,6],[1,2,4],[2,3,4],[1,4,5]]],'rotor_'+str(s))
        # Short, square control surfaces at sail and stern.
        if ray:
            for k in range(3):
                rail(light,s*(.69-.033*k),2.246-.084*k,z+.57+k*.24,z+.77+k*.24,.026,.031)
        else:
            loft(skin,[(z-.4,s*.9,1.94,.68,.058),(z+.115,s*.9,1.95,.72,.079),
                        (z+.29,s*.89,1.95,.66,.035)],6,.43)
            rail(trim,s*1.57,1.95,z-.4,z+.19,.08,.06)
            rail(light,s*.439,2.41,z+.795,z+.844,.079,.047)
        loft(skin,[(-5.855,s*2.45,-.08,.65,.05),(-5.13,s*2.58,-.08,.73,.09),
            (-4.27,s*2.34,-.08,.47,.072)],8,.5)
        rail(trim,s*3.13,-.075,-5.74,-4.89,.103,.066)
        rail('Emissive_Running',s*3.15,-.068,-5.78,-5.64,.094,.049)
        # Dorsal and ventral rudders protect the screws.
        if ray:
            for sign in [-1,1]:
                loft('Carbon',[(-5.8,s*2.2,sign*.982,.112,.586),(-4.78,s*2.146,sign*1.123,.18,.735),
                   (-3.11,s*1.99,sign*.755,.22,.206)],6,.54)
                loft('Brass',[(-5.8,s*2.2,sign*1.538,.099,.043),(-4.78,s*2.146,sign*1.834,.156,.07),
                   (-3.18,s*1.99,sign*1.006,.194,.042)],6,.54)
        for sign in ([] if ray else [-1,1]):
            loft(trim if sign>0 else skin,[(-5.61,s*.68,sign*.83,.077,.82),
              (-4.99,s*.66,sign*.92,.113,.86),(-4.07,s*.64,sign*.66,.14,.45)],6,.51)
        # Ballast flood grilles, navigation strips, maintenance walkways.
        rail(skin,x,r+.034,-3.04,1.75,.336,.091)
        rail(trim,x+s*.29,r+.127,-3,1.61,.05,.034)
        rail(light,x,r+.13,-2.86,-1.61,.106,.028)
        rail('Emissive_Running',x,.827,-5.29,-4.73,.255,.033)
        rail(skin,x+s*(r+.045),.05,-3.13,3.39,.069,.198)
        rail(light,x+s*(r+.114),.087,-2.4,1.51,.029,.031)
        if level:
            for j in range(8):
                u=-1.44+.38*j
                rail('Titanium',x,r+.125,u,u+.138,.189,.042)
                rail('Gasket',x+s*(r+.067),-.316,u,u+.189,.032,.081)
            for j in range(0 if ray else 3):
                rail('Titanium',s*.57,2.408,z-.61+j*.362,z-.57+j*.362,.032,.17)
            for j in range(5):
                rail('Gasket',s*.71,1.23,-3.23+j*.285,-3.1+j*.285,.125,.053)
            for j in range(2):
                disk('Gasket',x+s*(.34+j*.065),.24-j*.45,4.37,.115,.068)
                disk(light,x+s*(.34+j*.065),.24-j*.45,4.43,.086,.042)
        if ray:
            # Shadow Ray: flanking armoured silencers and VLS covers.
            o=2.75*s
            loft('Carbon',[(-4.91,s*2.44,.13,.112,.235),(-3.51,o,.13,.42,.54),
               (1.865,o,.09,.51,.58),(3.28,s*2.56,.09,.42,.48),(4.11,s*2.405,.05,.174,.21)],10,.5)
            loft('Brass',[(-4.41,s*2.66,.4,.102,.053),(-3.39,o,.672,.132,.059),
                 (1.86,o,.65,.156,.063),(3.95,s*2.475,.282,.106,.073)],8,.53)
            rail('Emissive_Cyan',s*3.213,.18,-2.76,1.65,.057,.061)
            for j in range(3):
                post('Titanium',s*.385,-2.91+j*.662,1.182,1.469,.303)
                post('Carbon',s*.385,-2.91+j*.662,1.462,1.505,.246)
                rail(trim,s*.385,1.508,-2.98+j*.662,-2.871+j*.662,.134,.012)
        if level==2:
            for j in range(14):
                a=j*math.tau/14
                rail('Gasket',x+.816*math.cos(a),-.09+.816*math.sin(a),-5.996,-5.94,.022,.022)
            for j in range(4):
                post('Titanium',s*.677,-.95+j*.71,1.414,1.59,.029)
            rail('Silver',s*.677,1.596,-.95,1.18,.028,.025)
    return data

def write(level,name,ray):
    ID=ids[ray]
    blob=bytearray()
    j={'asset':{'version':'2.0','generator':'Hadal '+ID},'scene':0,
       'scenes':[{'nodes':[]}],'nodes':[],'meshes':[],'materials':[],
       'bufferViews':[],'accessors':[],'extras':{'length':11.96}}
    def acc(values,typ,bounds=False):
        arr=np.asarray(values,dtype='<u2' if typ=='SCALAR' else '<f4')
        while len(blob)%4:blob.append(0)
        a={'bufferView':len(j['bufferViews']),'componentType':5123 if typ=='SCALAR' else 5126,
           'type':typ,'count':len(arr)}
        if bounds:a.update(min=arr.min(axis=0).tolist(),max=arr.max(axis=0).tolist())
        j['bufferViews'].append({'buffer':0,'byteOffset':len(blob),'byteLength':arr.nbytes})
        blob.extend(arr.tobytes())
        j['accessors'].append(a)
        return len(j['accessors'])-1
    def node(label,position,**kw):
        k=len(j['nodes'])
        j['nodes'].append(dict(name=label,translation=position,**kw))
        j['scenes'][0]['nodes'].append(k)
        return k
    for label,(r,g,b,metal,rough) in finish.items():
        mat={'name':label,'pbrMetallicRoughness':{'baseColorFactor':[r,g,b,1],
             'metallicFactor':metal,'roughnessFactor':rough}}
        if label.startswith('Emissive_'):mat['emissiveFactor']=[r,g,b]
        mat['extras']={'relief':{'Sapphire':.12,'Oxide':.15,'Emissive_Cyan':.08,
                                  'Emissive_Running':.12,'Emissive_Ice':.1}.get(label,0)}
        j['materials'].append(mat)
    groups=defaultdict(list)
    total=0
    for (group,m),(p,t,n) in make(level,ray).items():
        total+=len(p)
        groups[group].append({'attributes':{'POSITION':acc(p,'VEC3',True),'NORMAL':acc(n,'VEC3')},
                  'indices':acc(np.asarray(t).flatten(),'SCALAR'),'material':list(finish).index(m)})
    clip={'name':'Swim_Pumpjets','samplers':[],'channels':[]}
    for label,prims in groups.items():
        pos=[0,0,0] if label=='keel' else [int(label.split('_')[1])*axle(ray),-.09,-5.83]
        k=node(label,pos,mesh=len(j['meshes']))
        j['meshes'].append({'primitives':prims})
        if label!='keel':
            angles=np.arange(9)*math.pi/8*np.sign(pos[0])
            clip['channels'].append({'sampler':len(clip['samplers']),'target':{'node':k,'path':'rotation'}})
            clip['samplers'].append({'input':acc_time(j,blob),'output':acc([[0,0,math.sin(a),math.cos(a)] for a in angles],'VEC4'),'interpolation':'LINEAR'})
    if clip['samplers']:j['animations']=[clip]
    node('Socket_Camera_Cockpit',[0,2.41,1.91])
    if ray: node('Socket_MHD_Field',[0,0,0])
    else: node('Socket_Harpoon_Muzzle',[0,-.18,6.157])
    for side,label in [(-1,'Left'),(1,'Right')]:
        node('Socket_Thruster_'+label,[side*axle(ray),-.09,-5.99])
        node('Socket_Wingtip_'+label,[side*3.22,-.08,-5.6])
    while len(blob)%4:blob.append(0)
    j['buffers']=[{'byteLength':len(blob)}]
    desc=json.dumps(j,separators=(',',':')).encode()
    desc+=b' '*(-len(desc)%4)
    raw=struct.pack('<4sIIII',b'glTF',2,28+len(desc)+len(blob),len(desc),0x4E4F534A)+desc
    raw+=struct.pack('<II',len(blob),0x004E4942)+blob
    print(name,total,'vertices',len(raw),'bytes')
    assert total<(5000,10000,18000)[level]
    (OUT/f'{ID}.{name}.glb').write_bytes(raw)

def acc_time(j,blob):
    while len(blob)%4:blob.append(0)
    j['accessors'].append({'bufferView':len(j['bufferViews']),'type':'SCALAR',
                           'componentType':5126,'count':9,'min':[0],'max':[.5]})
    j['bufferViews'].append({'buffer':0,'byteOffset':len(blob),'byteLength':36})
    blob.extend(struct.pack('<9f',*[i/16 for i in range(9)]))
    return len(j['accessors'])-1

if __name__=='__main__':
    for ray in [False,True]:
        for i,lod in enumerate(['far','race','show']):write(i,lod,ray)

