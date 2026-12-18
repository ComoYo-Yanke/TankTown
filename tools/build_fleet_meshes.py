"""Adapt Quaternius CC0 meshes to the game's existing three-node vehicle rig.
Run from project root. See CREDITS.md for the source GLBs.
"""
import json,struct,math
from pathlib import Path
from math import sin,cos,tau
def load(path):
    b=Path(path).read_bytes()
    end=20+struct.unpack_from('<I',b,12)[0]
    doc=json.loads(b[20:end])
    def data(i):
        a=doc['accessors'][i]
        v=doc['bufferViews'][a['bufferView']]
        addr=end+8+v.get('byteOffset',0)+a.get('byteOffset',0)
        fmt='<'+{5123:'H',5125:'I',5126:'f'}[a['componentType']]*{'VEC3':3,'SCALAR':1}[a['type']]
        return [struct.unpack_from(fmt,b,addr+j*v.get('byteStride',struct.calcsize(fmt))) for j in range(a['count'])]
    meshes={}
    for node in doc['nodes']:
        if 'mesh' not in node or 'Track' in node['name']: continue
        name=node['name'].split('.')[0]
        meshes[name]=[]
        for p in doc['meshes'][node['mesh']]['primitives']:
            m=doc['materials'][p['material']]['name']
            if m=='Wheels': continue
            meshes[name].append((m,data(p['attributes']['POSITION']),data(p['attributes']['NORMAL']),[x[0] for x in data(p['indices'])]))
    return meshes
base=load('assets/tank/quaternius_tank.glb')
a=load('tools/fleet_sources/FA5daiyZQq.glb')
b=load('tools/fleet_sources/uYHpj7lz1J.glb')

class Piece:
    def __init__(self):
        self.v=[];self.n=[];self.uv=[];self.i=[]
    def import_part(self,src,name,size,offset,light=1.0):
        rows=src[name]
        # Transpose source axes to local rig axes and preserve mesh normals.
        def perm(v): return v[1],v[2],v[0]
        xyz=list(zip(*(perm(x) for _,vs,_,_ in rows for x in vs)))
        scale=[s/(max(l)-min(l)) for s,l in zip(size,xyz)]
        mean=[(max(l)+min(l))/2 for l in xyz]
        for m,vs,ns,indices in rows:
            if name=="Tank_body" and m in ("Main_Dark","Main_Details"): continue
            tint={'Main':.66,'Main_Dark':.34,'Main_Details':.25,'Main_Light':.9}[m]*light
            k=len(self.v)
            self.i.extend(k+j for j in indices)
            for v,n in zip(vs,ns):
                self.v.append(tuple((x-c)*s+o for x,c,s,o in zip(perm(v),mean,scale,offset)))
                r=[x/s for x,s in zip(perm(n),scale)]
                self.n.append(tuple(x/(math.hypot(*r) or 1) for x in r))
                self.uv.append((tint,0))
    def face(self,points,tint):
        p,q,r=points[:3]
        u=[x-y for x,y in zip(q,p)];v=[x-y for x,y in zip(r,p)]
        n=[u[i]*v[j]-u[j]*v[i] for i,j in [(1,2),(2,0),(0,1)]]
        m=math.hypot(*n)
        if m<1e-8:return
        n=tuple(x/m for x in n)
        k=len(self.v)
        for x in points:
            self.v.append(x);self.n.append(n)
            self.uv.append(tint if isinstance(tint,tuple) else (tint,0))
        for i in range(2,len(points)):self.i.extend([k,k+i-1,k+i])
    def prism(self,center,size,tint,bevel=.014,top=.98,sides=0):
        x,y,z=center;w,h,d=[s/2 for s in size]
        c=min(bevel,w*.69,d*.69)
        shape=[(-w+c,-d),(w-c,-d),(w,-d+c),(w,d-c),(w-c,d),(-w+c,d),(-w,d-c),(-w,-d+c)]
        if sides: shape=[(w*cos(i*tau/sides),d*sin(i*tau/sides)) for i in range(sides)]
        rings=[[(x+dx*s,y+dy,z+dz*s) for dx,dz in shape] for dy,s in [(-h,1),(h,top)]]
        self.face(rings[0],tint);self.face(rings[1][::-1],tint)
        for j in range(len(shape)):
            self.face([rings[0][j-1],rings[1][j-1],rings[1][j],rings[0][j]],tint)
    def tube(self,z,r,l,tint):
        def p(i,d): return (cos(i*tau/16)*r,sin(i*tau/16)*r,z+d*l*.5)
        for i in range(16):
            self.face([p(i,-1),p(i+1,-1),p(i+1,1),p(i,1)],tint)
        for j in [-1,1]:self.face([p(i*j,j) for i in range(16)],tint)

def write(path,parts):
    doc=dict(asset={'version':'2.0','generator':'Steel Town / Quaternius adaptations'},scene=0,scenes=[dict(nodes=[0,1,2])],nodes=[],meshes=[],accessors=[],bufferViews=[])
    raw=bytearray()
    def put(vs,fmt,typ):
        raw.extend(bytes(-len(raw)%4))
        start=len(raw)
        for v in vs:raw.extend(struct.pack('<'+fmt,*v))
        i=len(doc['accessors'])
        doc['bufferViews'].append(dict(buffer=0,byteOffset=start,byteLength=len(raw)-start))
        ac=dict(bufferView=i,componentType=5126 if fmt!='H' else 5123,count=len(vs),type=typ)
        if fmt=='3f': ac.update(min=list(map(min,zip(*vs))),max=list(map(max,zip(*vs))))
        doc['accessors'].append(ac)
        return i
    for i,(title,p) in enumerate(zip(['Body','Upper','Slide'],parts)):
        attr=dict(POSITION=put(p.v,'3f','VEC3'),NORMAL=put(p.n,'3f','VEC3'),TEXCOORD_0=put(p.uv,'2f','VEC2'))
        doc['nodes'].append(dict(name=title,mesh=i))
        doc['meshes'].append(dict(name=title,primitives=[dict(attributes=attr,indices=put([(j,) for j in p.i],'H','SCALAR'))]))
        print(path,title,len(p.i)//3)
    raw.extend(bytes(-len(raw)%4))
    doc['buffers']=[dict(byteLength=len(raw))]
    js=json.dumps(doc).encode()
    js+=b' '*(-len(js)%4)
    Path('assets/tank/'+path+'.glb').write_bytes(struct.pack('<4sIII4s',b'glTF',2,len(raw)+len(js)+28,len(js),b'JSON')+js+struct.pack('<I4s',len(raw),b'BIN\0')+raw)
for heavy in [False,True]:
    hull,top,gun=Piece(),Piece(),Piece()
    hull.import_part(base if heavy else a,'Tank_body',(3.05,1.09,4.36),(0,.695,0))
    if heavy:
        top.import_part(a,'Tank_Turret',(2.77,.86,2.64),(0,.218,0))
        gun.import_part(b,'Tank_Gun',(.37,.37,3.0),(0,0,-.69),1.1)
    else:
        top.import_part(base,'Tank_Turret',(1.83,1.14,1.89),(0,.374,0))
        gun.import_part(a,'Tank_Gun',(.187,.168,1.75),(0,0,-.815),2.6)
    metal=(.24,.20);rubber=(.065,.20);steel=(.68,.20);glass=(.5,.45)
    # Adapter ring, backing plate and inset fittings.
    top.prism((0,-.189,0),(1.58,.176,1.58),metal,sides=32)
    hull.prism((0,1.116,-.24),(1.98,.206,1.98),.46,sides=24)
    hull.prism((0,1.109,1.62),(1.92,.26,.85),.46,.065)
    hull.prism((0,.774,2.08),(1.5,.34,.15),.36,.05)
    for i in range(11):
        hull.prism((-.65+.13*i,.776,2.163),(.055,.248,.029),metal)
    if not heavy:
        top.prism((-.25,.312,.25),(.64,.137,.64),.31,sides=16)
        top.prism((-.25,.39,.25),(.552,.063,.552),.74,sides=16)
        top.prism((.44,.28,-.218),(.32,.16,.26),.38)
        top.prism((.44,.299,-.355),(.254,.094,.019),glass)
    # Deck louvers, paired lamps and segmented skirt panels.
    for s in [-1,1]:
        hull.prism((s*.48,1.232,1.655),(.86,.068,.76),rubber)
        for j in range(10):
            hull.prism((s*.48,1.276,1.34+.069*j),(.774,.035,.036),metal)
        for z in [-1.94,1.96]:
            hull.prism((s*1.22,.85,z),(.45,.159,.33),.42,.034)
            hull.prism((s*1.22,.959,z),(.43,.222,.31),metal,.045)
            hull.prism((s*1.22,.964,z+.16*(1 if z>0 else -1)),(.30,.115,.033),(.9,.72 if z<0 else .94))
        hull.prism((s*1.37,.986,.015),(.39,.1,3.86),.53)
        for j in range(6):
            z=-1.575+.63*j
            h=.46 if heavy else .195
            hull.prism((s*1.505,.98-h/2,z),(.165,h,.607),.54 if j%2 else .66,.042)
            for dz in [-.222,.222]:
                hull.prism((s*1.594,.91,z+dz),(.024,.044,.045),steel,.005)
            if heavy:
                hull.prism((s*1.59,.677,z),(.018,.143,.45),.39)
        if heavy:
            for j in range(4):
                top.prism((s*1.276,.174,-.79+.514*j),(.285,.45,.49),.69 if j%2 else .53,.043,.75)
            top.prism((s*.58,.241,1.253),(.91,.45,.34),.48,.044)
            top.prism((s*.58,.473,1.253),(.948,.052,.362),.29)
        else:
            hull.prism((s*1.19,1.092,1.26),(.45,.238,.91),.41,.03)
            for z in [1.02,1.49]:
                hull.prism((s*1.19,1.212,z),(.48,.032,.067),metal)
    if heavy:
        top.prism((-.46,.647,.31),(.78,.158,.78),.35,sides=20)
        top.prism((-.46,.744,.31),(.68,.065,.68),.74,sides=20)
        top.prism((.52,.637,-.29),(.56,.31,.43),.53,.035)
        top.prism((.52,.66,-.509),(.41,.15,.021),glass)
        top.prism((0,.071,-1.204),(.67,.518,.52),.4,.074)
        gun.tube(-.116,.202,.29,metal)
        gun.tube(-1.18,.126,.30,.76)
    else:
        top.prism((0,.074,-.803),(.46,.355,.35),.51,.067)
        gun.tube(-.166,.136,.35,metal)
        gun.tube(-1.6,.104,.19,.72)
    x=.78 if heavy else .46
    z=.82 if heavy else .55
    top.prism((x,.485,z),(.155,.42,.155),metal,sides=10)
    top.prism((x,1.09,z),(.022,.94,.022),rubber,sides=8)
    top.prism((x,1.557,z),(.041,.062,.041),steel,sides=8)
    tip=-2.19 if heavy else -1.69
    gun.tube(tip,.122 if heavy else .096,.071,metal)
    gun.tube(tip-.037,.092 if heavy else .066,.009,rubber)
    write('Ridge23' if heavy else 'Swift12',[hull,top,gun])
