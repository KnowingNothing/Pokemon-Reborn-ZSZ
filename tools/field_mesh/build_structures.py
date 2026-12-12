"""Build textured, depth-tested shells, hinged doors and room furniture for the Mac field renderer."""
import math
from pathlib import Path
import struct
import sys
import zlib
from PIL import Image, ImageDraw
import numpy as np

ROOT=Path(__file__).resolve().parents[2]
CITY=ROOT/'expedition/city'
OUT=Path(sys.argv[1])
OUT.mkdir(exist_ok=True,parents=True)
TILT=.59
S=math.sin(TILT)
C=math.cos(TILT)

class Mesh:
    def __init__(self):
        self.xyz=[]; self.uv=[]; self.faces=[]; self.hinges=[]
    def face(self,points,uv,hinge=None):
        start=len(self.xyz)
        self.xyz.extend(points); self.uv.extend(uv);self.hinges.extend([hinge]*len(points))
        for i in range(1,len(points)-1): self.faces+= [start,start+i,start+i+1]
    def save(self,name,image,painted=False,unlit=False):
        poses=[]; frames=5 if painted else 1
        for frame in range(frames):
            positions=[]
            for (x,y,z),hinge in zip(self.xyz,self.hinges):
                if hinge is not None:
                    shift=x-hinge; angle=frame/4*math.pi*.45
                    x=hinge+shift*math.cos(angle);z-=abs(shift)*math.sin(angle)
                positions.append((x,y,z))
            points=np.array(positions)
            for a in range(0,len(points)):
                # Each polygon owns its corner normals and UV seam.
                if a==0 or a in self.starts:
                    j=a;normal=np.cross(points[j+1]-points[j],points[j+2]-points[j])
                    normal/=max(abs(normal).sum(),.000001)
                    nx,ny,nz=normal
                    if nz<0: nx,ny=(1-abs(ny))*np.sign(nx),(1-abs(nx))*np.sign(ny)
                    bits=(round(nx*127)&255)|((round(ny*127)&255)<<8)
                v=tuple(round(float(x)*2048) for x in points[a])
                poses.append(struct.pack('<3hH',*v,bits))
        fixed=b''.join(struct.pack('<ff4BI',u,v,255,255,255,255,0) for u,v in self.uv)
        mat=struct.pack('<4f3If',0,0,1,1,1,1,34 if painted or unlit else 2,.1)
        raw=struct.pack('<5I',0x314d5246,len(self.xyz),len(self.faces),frames,1)+fixed+struct.pack('<%dI'%len(self.faces),*self.faces)+mat+b''.join(poses)
        (OUT/(name+'.mesh')).write_bytes(struct.pack('<I',len(raw))+zlib.compress(raw,5))
        image.save(OUT/(name+'.png'))

def polygon(mesh,points,uv,hinge=None):
    if not hasattr(mesh,'starts'):mesh.starts=set()
    mesh.starts.add(len(mesh.xyz));mesh.face(points,uv,hinge)

def exterior(name,x,y,w,h,image,cutout=False):
    mesh=Mesh();rise=h/C; half=w/2;d=min(.35*h,.28*w); eave=.67*rise
    cx=w/2;floor=h
    # The crop is projected on the actual wall and roof planes. At the neutral
    # camera position its stonework lines up with the source street painting.
    tex=image.copy() if cutout else image.crop((round((x-half)*image.width/720),round((y-h)*image.height/480),round((x+half)*image.width/720),round(y*image.height/480))).convert('RGB')
    # The open threshold reveals a lit recess behind both moving leaves.
    original=tex.convert('RGBA');pw,ph=original.size;band=64
    tex=Image.new('RGBA',(pw+band,ph));tex.paste(original,(0,0))
    vestibule=Image.new('RGB',(band,112));pixels=vestibule.load()
    for j in range(112):
        for i in range(band):
            glow=math.exp(-((i-47)/17)**2-((j-34)/21)**2)
            edge=min(i,band-i)/band
            pixels[i,j]=(int(27+edge*30+117*glow),int(31+edge*20+73*glow),int(38+edge*19+21*glow))
    brush=ImageDraw.Draw(vestibule)
    brush.polygon([(0,111),(13,88),(53,88),(63,111)],fill='#564438')
    for j in (91,97,105):brush.line((3, j,60,j),fill='#7d5d42')
    brush.rectangle((44,26,50,38),fill='#dca35b',outline='#413427')
    brush.line((47,27,47,38),fill='#f3bd72')
    tex.paste(vestibule.resize((band,ph)),(pw,0))
    def panel(pts,hinge=None,shade=False):
        uv=[((u+cx)/w*pw/(pw+band),(floor + z*S-v*C)/h) for u,v,z in pts]
        if shade:
            a=(pw+1)/(pw+band);b=(pw+band-1)/(pw+band)
            uv=[(a,.99),(b,.99),(b,.01),(a,.01)]
        polygon(mesh,[(u/h,v/h,z/h) for u,v,z in pts],uv,hinge/h if hinge is not None else None)
    doorw=min(w*.14,h*.125);doorh=min(eave*.81,doorw*2.9)
    if cutout:
        for a,b,z0,z1 in [(-half,-doorw,0,eave),(doorw,half,0,eave),(-doorw,doorw,doorh,eave)]:
            panel([(a,z0,0),(b,z0,0),(b,z1,0),(a,z1,0)])
    panel([(-doorw,0,-d*.32),(doorw,0,-d*.32),(doorw,doorh,-d*.32),(-doorw,doorh,-d*.32)],shade=True)
    # Separate leaves pivot about their respective jambs.
    for a,b,hinge in [(-doorw,0,-doorw),(0,doorw,doorw)]:
        panel([(a,0,.002),(b,0,.002),(b,doorh,.002),(a,doorh,.002)],hinge)
    # Streets already carry the building and its exact silhouette. Draw just
    # the moving door and recess there; an opaque roof crop would repaint
    # neighbouring pavement and anything standing in it.
    if not cutout:
        mesh.save(name,tex,True,True)
        return
    peak=(h-d*.5*S)/C
    panel([(-half,eave,0),(half,eave,0),(half*.75,peak,-d*.5),(-half*.75,peak,-d*.5)])
    panel([(-half*.75,peak,-d*.5),(half*.75,peak,-d*.5),(half,eave,-d),(-half,eave,-d)])
    for side in (-1,1):
        a=side*half
        panel([(a,0,-d),(a,0,0),(a,eave,0),(a*.75,peak,-d*.5),(a,eave,-d)])
    panel([(half,0,-d),(-half,0,-d),(-half,eave,-d),(half,eave,-d)])
    mesh.save(name,tex,True)

def painted_room(name,texture,wall_split):
    # The ground, rear wall, pilasters and door sill occupy different planes.
    # Their UV boundary falls at the painted skirting board in each room.
    room=Mesh();floor_y=-8;front=8;wall_h=5.5
    def shell(pts,texcoords):
        polygon(room,[(x/2,y/2,z/(2*S)) for x,y,z in pts],texcoords)
    shell([(-12,0,front),(12,0,front),(12,0,floor_y),(-12,0,floor_y)],
          [(0,1),(1,1),(1,wall_split),(0,wall_split)])
    shell([(-12,0,floor_y),(12,0,floor_y),(12,wall_h,floor_y),(-12,wall_h,floor_y)],
          [(0,wall_split),(1,wall_split),(1,0),(0,0)])
    for sign in (-1,1):
        x=sign*12;u=.008 if sign<0 else .992
        shell([(x,0,front),(x,0,floor_y),(x,wall_h,floor_y),(x,1.15,front)],
              [(u,.97),(u,wall_split),(u,.01),(u,.85)])
    for a,b in [(-12,-1.35),(1.35,12)]:
        shell([(a,0,front),(b,0,front),(b,.34,front),(a,.34,front)],
              [((a+12)/24,1),((b+12)/24,1),((b+12)/24,.98),((a+12)/24,.98)])
    room.save(name,texture,unlit=True)


def furnishing(name,texture,width,span,high):
    # Skinned to a solid curved face with return sides and a recessed back.
    # The rear half of the top recedes away from the front feet. The same
    # vertices project both the painted silhouette and its contact shadow.
    mesh=Mesh();ratio=texture.height/texture.width
    high=min(high,width*ratio);bottom=span*.5
    def vertex(u,v,back=False):
        arc=math.sin(math.pi*u)
        z=bottom*(.90+.10*arc)-(max(0,.40-v)/.40)**1.4*span*.85
        if back:z-=span*.34
        y=(z-bottom+high*(1-v))/C
        return ((u-.5)*width/2,max(0,y)/2,z/(2*S))
    n,m=12,12
    def patch(uv,back=False):
        polygon(mesh,[vertex(u,v,back) for u,v in uv],uv)
    for j in range(m):
        for i in range(n):
            u,v=i/n,j/m;r,b=(i+1)/n,(j+1)/m
            patch([(u,b),(r,b),(r,v),(u,v)])
    patch([(0,0),(1,0),(1,1),(0,1)],True)
    for edge in [[(0,0),(0,1)],[(1,1),(1,0)],[(1,0),(0,0)]]:
        a,b=edge
        polygon(mesh,[vertex(*a),vertex(*b),vertex(*b,True),vertex(*a,True)],[a,b,b,a])
    mesh.save('inside-'+name,texture,unlit=True)


field=OUT.parent
images={}
for line in (CITY/'addresses.txt').read_text().splitlines():
    if not line or line.startswith('#'):continue
    fields=line.split('|');z,x,y,w,h,kind,*stable_id=fields[0].split();z,x,y,w,h=map(int,(z,x,y,w,h))
    if z not in images:images[z]=Image.open(field/'city/atlas'/f'{z}.png')
    exterior(stable_id[0] if stable_id else f'home-{z}-{x}-{y}',x,y,w,h,images[z])
island=Image.open(field/'art/grove.png').convert('RGBA')
regions={8:(15,610,287,306),9:(330,627,284,280),10:(691,605,180,314),11:(952,636,296,267),12:(12,951,289,278)}
for line in (CITY/'island_homes.txt').read_text().splitlines():
    if not line or line.startswith('#'):continue
    z,x,y,prop,_=line.split('|')[0].split()
    l,t,w,h=regions[int(prop)]
    tex=island.crop((l,t,l+w,t+h))
    exterior('island-'+prop+'-'+x+'-'+y,0,0,w,h,tex,True)
props=Image.open(field/'city/art/furnishings.png').convert('RGBA')
sheets=[('interiors',(.38,.40,.42,.41)),('workrooms',(.49,.49,.45,.44)),('coastal-rooms',(.43,.44,.46,.44))]
for page,(name,splits) in enumerate(sheets):
    rooms=Image.open(field/'city/art'/(name+'.png')).convert('RGB')
    for i,split in enumerate(splits):
        x=i%2*rooms.width//2;y=i//2*rooms.height//2
        texture=rooms.crop((x,y,x+rooms.width//2,y+rooms.height//2))
        painted_room('inside-room-'+str(page*4+i),texture,split)
fields=[('desk',3.6,1.52,2.9),('case',3.6,1.25,4),('bench',2.7,1,1.8),
        ('bunk',2.4,2.18,3.35),('shelves',3.6,1.7,3.0),('archive',3.35,1.5,3.05),
        ('shrine',3.4,2.1,3.6),('clock',1.92,1.38,4.15),('loom',3.5,1.6,3.1),
        ('plant',3.4,1.5,2.7),('chart',3.65,1.72,2.7)]
for i,(key,width,span,high) in enumerate(fields):
    x=i%4;y=i//4
    item=props.crop((x*props.width//4,y*props.height//3,(x+1)*props.width//4,(y+1)*props.height//3))
    a=item.getchannel('A');bounds=a.point(lambda v: 255 if v>50 else 0).getbbox()
    if not bounds:raise ValueError('Missing furniture texture: '+key)
    furnishing(key,item.crop(bounds),width,span,high)
