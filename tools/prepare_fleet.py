"""Run with compact or ranger, using the downloaded Mint GLB in .godot/."""
import sys,math
name_arg=sys.argv[1]
if name_arg not in ('compact','ranger'): raise SystemExit('Expected compact or ranger')
compact=name_arg=='compact'
if compact:
 cut,low,side,nose,cy,cz=.15,-.20,.49,.68,.407,-.13
else:
 cut,low,side,nose,cy,cz=.005,-.147,.245,.212,.071,-.242
import struct,json
f=open('.godot/'+name_arg+'.glb','rb')
f.seek(12)
l,t=struct.unpack('<II',f.read(8));d=json.loads(f.read(l));f.read(8);buf=f.read()
def data(i):
 a=d['accessors'][i];v=d['bufferViews'][a['bufferView']];p=v.get('byteOffset',0)+a.get('byteOffset',0)
 fmt={5123:'H',5125:'I',5126:'f'}[a['componentType']]*{'SCALAR':1,'VEC2':2,'VEC3':3}[a['type']]
 return list(struct.iter_unpack(fmt,buf[p:p+struct.calcsize(fmt)*a['count']]))
V=data(0);I=[i[0] for i in data(3)]

N,T=data(1),data(2)
src=[a+b+c for a,b,c in zip(V,N,T)]
images=[buf[v.get('byteOffset',0):v.get('byteOffset',0)+v['byteLength']] for v in d['bufferViews'][4:7]]
def clip(poly,k,h,sign):
 out=[]
 for a,b in zip(poly,poly[1:]+poly[:1]):
  if (a[k]-h)*sign>=0: out.append(a)
  if (a[k]-h)*(b[k]-h)<0:
   t=(h-a[k])/(b[k]-a[k]);out.append(tuple(u+t*(v-u) for u,v in zip(a,b)))
 return out
pieces=[[],[],[]]
for i in range(0,len(I),3):
 p=[src[j] for j in I[i:i+3]]
 body=clip(p,1,cut,-1)
 top=clip(p,1,cut,1)
 pieces[0].append(clip(body,1,low,1))
 pieces[0].append(clip(clip(clip(body,1,low,-1),0,side,-1),0,-side,1))
 pieces[1].append(clip(top,2,nose,-1))
 pieces[2].append(clip(top,2,nose,1))
# Close each cut with a separate flat normal and a planar UV patch.
for j,axis,h,center,normal in [
 (0,1,cut,(0,cut,cz),(0,1,0)),
 (1,1,cut,(0,cut,cz),(0,-1,0)),
 (1,2,nose,(0,cy,nose),(0,0,1)),
 (2,2,nose,(0,cy,nose),(0,0,-1))]:
 edges=[]
 for poly in pieces[j]:
  edge=[p for p in poly if abs(p[axis]-h)<1e-7]
  if len(edge)==2: edges.append(edge)
 uv0=edges[0][0][6:]
 def capv(p):
  return tuple(p[:3])+normal+(uv0[0]+p[0]*.008,uv0[1]+p[3-axis]*.008)
 for a,b in edges:
  u,v=(axis+1)%3,(axis+2)%3
  cross=(a[u]-center[u])*(b[v]-center[v])-(a[v]-center[v])*(b[u]-center[u])
  if cross*normal[axis]<0:a,b=b,a
  pieces[j].append([capv(center),capv(a),capv(b)])
d.update(nodes=[],meshes=[],bufferViews=[],accessors=[],scenes=[{'nodes':[0,1,2]}])
out=bytearray()
def add(b):
 while len(out)%4:out.append(0)
 d['bufferViews'].append(dict(buffer=0,byteOffset=len(out),byteLength=len(b)))
 out.extend(b)
 return len(d['bufferViews'])-1
for im,b in zip(d['images'],images): im['bufferView']=add(b)
for j,polys in enumerate(pieces):
 verts={};indices=[]
 for p in polys:
  for i in range(1,len(p)-1):
   for v in (p[0],p[i],p[i+1]):indices.append(verts.setdefault(v,len(verts)))
 pos=[];nor=[];uv=[]
 for x,y,z,a,b,c,u,v in verts:
  if j==0:
   sx,sy,sz=(1.72,1.30,2.67) if compact else (3.52,2.85,2.96)
   pos.append((-sx*x,1.26+(y-cut)*sy,-sz*(z-( -.11 if compact else -.218))))
  elif j==1:
   sx,sy,sz=(1.68,1.27,1.72) if compact else (3.48,3.96,2.94)
   pos.append((-sx*x,(y-cy)*sy+.055,-sz*(z-cz)))
  else:
   sx,sy,sz=(1.78,1.65,3.45) if compact else (3.24,3.35,3.2)
   pos.append((-sx*x,(y-cy)*sy,-sz*(z-nose)))
  n=(-a/sx,b/sy,-c/sz);l=math.hypot(*n) or 1;nor.append(tuple(e/l for e in n));uv.append((u,v))
 name=['Body','Upper','Slide'][j]
 d['nodes'].append(dict(name=name,mesh=j))
 d['meshes'].append(dict(name=name,primitives=[dict(attributes={'POSITION':4*j,'NORMAL':4*j+1,'TEXCOORD_0':4*j+2},indices=4*j+3,material=0)]))
 for vs,fmt,typ in [(pos,'3f','VEC3'),(nor,'3f','VEC3'),(uv,'2f','VEC2'),([(i,) for i in indices],'H','SCALAR')]:
  acc=dict(bufferView=add(b''.join(struct.pack('<'+fmt,*v) for v in vs)),componentType=5123 if typ=='SCALAR' else 5126,count=len(vs),type=typ)
  if vs is pos: acc.update(min=list(map(min,zip(*pos))),max=list(map(max,zip(*pos))))
  d['accessors'].append(acc)
 print(name,len(verts),len(indices)//3)
d['materials'][0]['doubleSided']=True
d['buffers']=[dict(byteLength=len(out))]
while len(out)%4:out.append(0)
s=json.dumps(d).encode()
s+=b' '*(-len(s)%4)
open('assets/tank/'+name_arg.capitalize()+'.glb','wb').write(struct.pack('<4sIII4s',b'glTF',2,len(out)+len(s)+28,len(s),b'JSON')+s+struct.pack('<I4s',len(out),b'BIN\0')+out)


