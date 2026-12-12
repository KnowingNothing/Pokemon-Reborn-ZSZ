"""Reconstruct field-scale chibi volumes from the three registered costume views."""
import hashlib
import json
import math
from pathlib import Path
import struct
import sys
import zlib

import numpy as np
from PIL import Image, ImageFilter

ROOT = Path(__file__).resolve().parents[2]
ART = ROOT / 'local/atelier/library'
DEST = ROOT / 'local/atelier/field-models'
CLIPS = json.loads((ROOT / 'expedition/trainer_clips.json').read_text())
SIDE = 256
HEIGHT = 230
SOLE = 244
STUDIO = json.loads((ART / 'index.json').read_text())['people']


def ease(a, b, x):
    u = np.clip((x-a)/(b-a), 0, 1)
    return u*u*(3-2*u)


def read_views(name, entry):
    sheet = Image.open(ART/'people'/(name+'.png'))
    w,h = entry['w'],entry['h']
    views = []
    for d in range(3):
        cel = sheet.crop((0,d*h,w,(d+1)*h)).convert('RGBA')
        mask = np.asarray(cel)[:,:,3] > 90
        ys,xs = np.where(mask)
        height = ys.max()-ys.min()+1
        foot = xs[(ys>ys.min()+height*.84)&(ys<ys.min()+height*.97)]
        anchor = (np.percentile(foot,2)+np.percentile(foot,98))*.5
        scale = HEIGHT/height
        view = cel.transform((SIDE,SIDE),Image.Transform.AFFINE,
            (1/scale,0,anchor-SIDE*.5/scale,0,1/scale,ys.max()-(SOLE-1)/scale),
            Image.Resampling.BICUBIC)
        views.append(np.array(view))
    return views


def normals(pos, faces):
    a,b,c=pos[faces.T]
    normal=np.cross(b-a,c-a)
    inds=faces.ravel()
    n=np.stack([np.bincount(inds,np.repeat(normal[:,j],3),minlength=len(pos)) for j in range(3)],axis=1)
    return n/np.maximum(np.linalg.norm(n,axis=1,keepdims=True),1e-12)


HAIR={'misty':(.79,.996,1), 'jessie':(.30,.83,1), 'girl':(.38,.86,-1)}
HAIR_COLOUR={'misty':(.94,.42,.10), 'jessie':(.66,.20,.37), 'girl':(.215,.193,.218)}
def hair_layers(name,views):
    layers=[]
    for im in views:
        r,g,b=im[:,:,:3].astype(float).transpose(2,0,1)
        if name=='misty':color=(r>g*1.24+10)&(g>b*1.3+5)
        elif name=='jessie':color=(r>g+22)&(b>g+7)&(r>b+14)
        else:color=(np.maximum(np.maximum(r,g),b)<87)
        hair=np.asarray(Image.fromarray(color.astype('uint8')*255).filter(ImageFilter.MaxFilter(5)))>0
        out=im.copy();out[:,:,3]*=hair;layers.append(out)
    return layers


def geometry(name,views,head,hair):

    masks=[im[:,:,3]>96 for im in views]
    # Broad rings follow the hat, cheek, chin, coat and sole silhouettes. A
    # detached tuft in a drawing cannot extrude a second face across the head.
    positions=[];triangles=[];parts=[];longitudes=[]
    angles=np.arange(48)*math.tau/48
    sa,ca=np.sin(angles),np.cos(angles)
    def ink(d,y,layer=masks):
        j=int(round(SOLE-y*HEIGHT))
        if j<0 or j>=SIDE:return np.array([])
        rows=layer[d][max(0,j-1):min(SIDE,j+2)]
        return (np.where(rows.any(axis=0))[0]-128)/HEIGHT
    def bounds(q,fallback):
        return (float(q.min()),float(q.max())) if len(q)>1 else fallback
    def ring(part,lo,hi,rows,side=0):
        heights=np.linspace(lo,hi,rows)
        sections=[]
        for y in heights:
            f=ink(0,y);p=ink(1,y)
            a,b=bounds(f,(-.018,.018));c,d=bounds(p,(-.022,.022))
            if part=='hair':
                direction=HAIR[name][2]
                fh=ink(0,y,hair);ph=ink(1,y,hair)
                fh=fh[fh*direction>(.035 if name!='misty' else .053)]
                ph=ph[ph>(.044 if name!='girl' else .068)]
                a,b=bounds(fh,(direction*.112-.009,direction*.112+.009))
                c,d=bounds(ph,(.085,.104))
                taper=.18+.82*min(ease(lo,lo+.03,y),ease(-hi,-hi+.022,-y))
                cx=(a+b)*.5;cz=(c+d)*.5
                # Place the root inside the main hair mass. A side ponytail
                # grows upward and long hair hangs from the upper attachment.
                root=ease(-lo-.11,-lo,-y) if name=='misty' else ease(hi-.12,hi,y)
                cx=cx*(1-root*.26);cz=cz*(1-root*.48)
                a,b=cx+(a-cx)*taper,cx+(b-cx)*taper
                c,d=cz+(c-cz)*taper,cz+(d-cz)*taper
                if name=='girl':
                    # The long ponytail leaves the green tie, bows behind the
                    # shoulder, then tapers back towards the jacket.
                    k=(y-lo)/(hi-lo);knots=[0,.19,.43,.68,.88,1]
                    cx=np.interp(k,knots,[-.139,-.174,-.157,-.111,-.060,-.030])
                    cz=np.interp(k,knots,[.168,.212,.238,.228,.167,.098])
                    rx=np.interp(k,knots,[.006,.038,.061,.074,.055,.025])
                    rz=np.interp(k,knots,[.007,.039,.061,.071,.056,.026])
                    a,b,c,d=cx-rx,cx+rx,cz-rz,cz+rz
            elif part=='head':
                if name=='misty':
                    b=min(b,.178);d=min(d,.123)
                elif name=='jessie':
                    b=min(b,.215+.055*ease(.67,.88,y));d=min(d,.145)
                elif name=='girl':
                    a=max(a,-.225);d=min(d,.132)

                # Round the underside of the jaw into the neck, independently
                # of a coat collar or the arm visible behind it in profile.
                taper=.18+.82*ease(lo,lo+.073,y)
                a,b=(a+b)*.5+(a-b)*.5*taper,(a+b)*.5+(b-a)*.5*taper
                c,d=(c+d)*.5+(c-d)*.5*taper,(c+d)*.5+(d-c)*.5*taper
            elif part=='body':
                a=max(-.182,a*.69);b=min(.182,b*.69)
                taper=1-.59*ease(hi-.075,hi,y)
                a*=taper;b*=taper
                c=max(-.171,c);d=min(.195,d)
            elif part=='leg':
                half=f[f*side>.003];a,b=bounds(half,(min(.05*side,.11*side),max(.05*side,.11*side)))
                if side>0:a=max(a,.009);b=min(b,.173)
                else:a=max(a,-.173);b=min(b,-.009)
                c=max(c,-.145);d=min(d,.12)
            else:
                available=f[(f*side>.035)&(f*side<.225)]
                reach=min(.205,max(.091,max(available*side,default=.13)))
                wrist=.028+.009*ease(.27,.48,y)
                if part=='arm':
                    # The hands belong to the outer portion of the costume.
                    # A projected backpack stays near the spine.
                    outer=reach;inner=max(.043,outer-2*wrist)
                    a,b=(inner,outer) if side>0 else (-outer,-inner)
                    front=.014+.012*math.cos((y-lo)/(hi-lo)*math.pi);c,d=-front-wrist,-front+wrist
                    taper=.16+.84*min(ease(lo,lo+.022,y),ease(-hi,-hi+.035,-y))
                    mid=(a+b)/2;a=mid+(a-mid)*taper;b=mid+(b-mid)*taper
                    mid=(c+d)/2;c=mid+(c-mid)*taper;d=mid+(d-mid)*taper
            sections.append([a,b,c,d])
        # Adjacent depth slices share a slope instead of stair-stepping when
        # a highlight, a stray ink pixel or a hair tip crosses a scan line.
        sections=np.array(sections)
        filt=np.array([.08,.23,.38,.23,.08])
        if part=='hair':filt=np.convolve(filt,filt)
        for j in range(4):sections[:,j]=np.convolve(np.pad(sections[:,j],len(filt)//2,mode='edge'),filt,mode='valid')
        start=sum(len(v) for v in positions);ns=len(sa)
        for row,(y,(a,b,c,d)) in enumerate(zip(heights,sections)):
            x=(a+b)*.5+sa*max(.003,(b-a)*.5);z=-(c+d)*.5+ca*max(.003,(d-c)*.5)
            positions.append(np.stack([x,np.full(ns,y),z],axis=1))
            parts.extend([part]*ns);longitudes.extend(ca)
            if not row:continue
            i=start+(row-1)*ns
            for k in range(ns):
                nxt=(k+1)%ns
                triangles.extend(((i+k,i+nxt,i+nxt+ns),(i+k,i+nxt+ns,i+k+ns)))
        for row,reverse in [(0,True),(rows-1,False)]:
            j=start+row*ns
            for k in range(1,ns-1):
                tri=(j,j+k,j+k+1)
                triangles.append(tri if not reverse else tri[::-1])
    neck=1-head
    ring('leg',.003,.337,19,-1);ring('leg',.003,.337,19,1)
    ring('body',.286,neck+.037,22)
    ring('arm',.273,.547,19,-1);ring('arm',.273,.547,19,1)
    if hair:ring('hair',*HAIR[name][:2],31)
    ring('head',neck-.025,.922 if name=='misty' else .997,40)
    return np.concatenate(positions).astype('f4'),np.array(triangles,dtype='<u4'),np.array(parts),np.array(longitudes)


def dilated_texture(im):
    # Extend just the colours outside the silhouette. Oblique texture samples
    # at a hair spike do not bring the transparent background into the hair.
    rgb=im[:,:,:3].copy();valid=im[:,:,3]>75
    for _ in range(15):
        sums=np.zeros_like(rgb,dtype='uint16');n=np.zeros_like(valid,dtype='uint8')
        for axis,by in ((0,-1),(0,1),(1,-1),(1,1)):
            use=np.roll(valid,by,axis)&~valid
            sums[use]+=np.roll(rgb,by,axis)[use];n[use]+=1
        add=n>0;rgb[add]=sums[add]/n[add,None];valid|=add
    return Image.fromarray(rgb)


def eyes(im,head,side,closed):
    if closed:return [(0,0,0,0)]*(1 if side else 2)
    rgb=im[:,:,:3].astype(float);alpha=im[:,:,3]
    y,x=np.indices(alpha.shape);top=SOLE-HEIGHT;h=head*HEIGHT
    skin=(rgb[:,:,0]>rgb[:,:,1]*1.025)&(rgb[:,:,1]>rgb[:,:,2]*1.06)&(rgb[:,:,0]>145)&(alpha>180)
    face=skin&(y>top+h*.39)&(y<top+h*.99)&(abs(x-128)<h*.47)
    if face.sum()<25:return [(0,0,0,0)]*(1 if side else 2)
    cx=np.mean(x[face]);cy=np.mean(y[face])-.105*h
    lum=rgb@np.array([.27,.56,.17]);light=(lum>184)&(alpha>200)
    radius=max(2,round(h*.065))
    sparkle=np.asarray(Image.fromarray(light.astype('uint8')*255).filter(ImageFilter.BoxBlur(radius)))/255
    out=[]
    for dx in ([-.11] if side else [-.18,.18]):
        ex=cx+dx*h;ok=(abs(x-ex)<h*.14)&(abs(y-cy)<h*.13)&(alpha>210)&(lum<146)
        score=ok*(178-lum)*sparkle/(1+6*abs(x-ex)/h+12*abs(y-cy)/h)
        if score.max()<3:out.append((0,0,0,0));continue
        iy,ix=np.unravel_index(score.argmax(),score.shape)
        out.append((ix/SIDE,iy/SIDE,h*.112/SIDE,h*.113/SIDE))
    return out


def rotate(p,n,w,axis,angle,pivot):
    a=angle*w;c=np.cos(a);s=np.sin(a)
    i,j=((1,2),(2,0),(0,1))[axis]
    x=p[:,i]-pivot[i];y=p[:,j]-pivot[j]
    p[:,i]=x*c-y*s+pivot[i];p[:,j]=x*s+y*c+pivot[j]
    x=n[:,i].copy();y=n[:,j].copy()
    n[:,i]=x*c-y*s;n[:,j]=x*s+y*c


def poses(name,rest,base_normals,parts,head):
    x,y,z=rest.T
    sign=np.where(x>=0,1.,-1.)
    arm=(parts=='arm').astype(float)
    leg=(parts=='leg').astype(float)
    knee=leg*(1-ease(.14,.23,y));foot=knee*(1-ease(.05,.105,y))
    elbow=arm*(1-ease(.375,.455,y))
    core=ease(.22,.52,y);skull=np.where(parts=='hair',.83,ease(1-head-.065,1-head+.07,y))
    result=[]
    for clip,count in CLIPS.items():
        for i in range(count):
            loop=clip in ('idle','walk','run');phase=i/(count if loop else count-1)
            a=2*math.pi*phase;w=clip in ('walk','run');run=clip=='run'
            step=math.sin(a) if w else 0
            lift=abs(math.sin(a))*(.023 if run else .012) if w else 0
            action=math.sin(math.pi*phase)**2
            reach=action if clip in ('toss','command') else 0
            greet=action if clip=='greet' else 0;mend=action if clip=='mend' else 0
            dodge=action if clip=='dodge' else 0;hurt=action if clip=='hurt' else 0
            p=rest.copy();n=base_normals.copy()
            if clip in ("sit","kneel"):
                # Flex knees before bringing thighs forward. Shoes remain below
                # the seat, shoulders drop towards the lap/ground partner.
                base=1.0 if clip=="sit" else .81
                rotate(p,n,knee,0,1.35*base,(0,.176,0))
                rotate(p,n,leg,0,-1.43*base,(0,.31,0))
                rotate(p,n,elbow,0,-.80,(0,.405,0))
                rotate(p,n,arm,0,-.40,(0,.52,0))
                rotate(p,n,core,0,.13 if clip=="sit" else .33,(0,.30,0))
                p[:,1]-=.15 if clip=="sit" else .21
            # Distal joints first, so their parent's rotation carries them.
            rotate(p,n,foot,0,sign*step*.26,(0,.066,0))
            rotate(p,n,knee,0,-np.maximum(0,sign*step)*(.79 if run else .55)-dodge*.65,(0,.176,0))
            rotate(p,n,leg,0,-sign*step*(.71 if run else .50)+dodge*.43,(0,.31,0))
            rotate(p,n,elbow,0,-(.13+(.24 if run else .1)*abs(step)+.57*mend+.42*reach+.24*greet),(0,.405,0))
            raised=np.where(sign>0,1.,.14)
            rotate(p,n,arm,0,sign*step*(.69 if run else .43)-raised*(1.33*reach+.93*greet)-mend*.66,(0,.52,0))
            rotate(p,n,arm,2,sign*(.32*greet+.12*reach+.14*dodge),(0,.51,0))
            rotate(p,n,core,0,(.14 if run else .025 if w else 0)+.17*dodge+.08*reach-.09*hurt,(0,.30,0))
            rotate(p,n,skull,1,.034*math.sin(a-.28)*w+.065*greet,(0,1-head,0))
            if name in HAIR:
                lo,hi,_=HAIR[name];root=lo if name=='misty' else hi
                tail=(parts=='hair')*ease(.0,hi-lo,abs(y-root))
                sway=np.sin(a-1.6*tail)*(.15 if run else .092 if w else .018)
                rotate(p,n,tail,1,sway,(0,root,-.09))
            p[:,1]+=lift-.052*dodge-.024*mend+core*.0032*math.sin(a)
            packed=np.empty((len(p),4),dtype='<i2');packed[:,:3]=np.round(p*2048)
            octa=n/np.maximum(np.abs(n).sum(axis=1,keepdims=True),1e-12)
            xy=octa[:,:2].copy();lower=octa[:,2]<0
            xy[lower]=(1-abs(xy[lower,::-1]))*np.where(xy[lower]<0,-1,1)
            enc=np.clip(np.rint(xy*127),-127,127).astype('int16')
            packed[:,3]=(enc[:,0]&255)|((enc[:,1]&255)<<8)
            result.append(packed.tobytes())
    return result,skull


def build(name,signature):
    info=STUDIO[name];out=DEST/('trainer-'+name)
    meta=out.with_suffix('.json')
    if meta.exists() and all(out.with_suffix(ext).is_file() for ext in ('.mesh','.png')) and json.loads(meta.read_text())['version']==signature:return
    views=read_views(name,info);head=info['head']
    hair=hair_layers(name,views) if name in HAIR else []
    masks=[v[:,:,3]>90 for v in hair]
    p,faces,parts,longitude=geometry(name,views,head,masks);n=normals(p,faces)
    frames,skull=poses(name,p,n,parts,head)
    f=np.zeros(len(p),np.dtype([('uv','<f4',(2,)),('tint','u1',(4,)),('mat','<u4')]))
    landmarks=eyes(views[0],head,False,name in ('brock','brock_dp','fern'))+eyes(views[1],head,True,name in ('brock','brock_dp','fern'))
    front=(128+p[:,0]*HEIGHT)/SIDE
    v=(SOLE-p[:,1]*HEIGHT)/SIDE
    side=(128-p[:,2]*HEIGHT)/SIDE
    f['uv'][:,0]=front;f['uv'][:,1]=v
    tint=np.stack([side,(128-p[:,0]*HEIGHT)/SIDE,longitude*.5+.5,skull],axis=1)
    f['tint']=np.clip(np.rint(tint*255),0,255)
    if hair:f['mat'][parts=='hair']=4
    atlas=Image.new('RGB',(SIDE*3,SIDE))
    for i,image in enumerate(views):atlas.paste(dilated_texture(image),(i*SIDE,0))
    material=struct.pack('<4f3If',0,0,1,1,1,1,4,.1)
    for rect in landmarks:material+=struct.pack('<4f3If',*rect,0,0,0,0)
    if hair:material+=struct.pack('<4f3If',*HAIR_COLOUR[name],1,1,1,12,.1)
    raw=b''.join([struct.pack('<5I',0x314d5246,len(p),faces.size,len(frames),len(material)//32),f.tobytes(),faces.tobytes(),material,*frames])
    def save(ext,data):
        dest=out.with_suffix(ext);tmp=out.with_suffix(ext+'.tmp');tmp.write_bytes(data);tmp.replace(dest)
    save('.mesh',struct.pack('<I',len(raw))+zlib.compress(raw,3))
    tmp=out.with_suffix('.png.tmp');atlas.save(tmp,'PNG');tmp.replace(out.with_suffix('.png'))
    save('.json',json.dumps(dict(version=signature,vertices=len(p),triangles=len(faces),eyes=landmarks)).encode())
    print(name,len(p),'vertices',flush=True)


if __name__=='__main__':
    DEST.mkdir(exist_ok=True,parents=True)
    version=hashlib.sha256(Path(__file__).read_bytes()+(ART/'version').read_bytes()+json.dumps(CLIPS).encode()).hexdigest()
    for name in sys.argv[1:] or STUDIO:build(name,version)
