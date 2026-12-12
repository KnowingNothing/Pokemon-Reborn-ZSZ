"""Calibrate the actual Mac meshes in a shared camera and bind flames to skin triangles."""
import argparse
import json
import math
from pathlib import Path
import struct
import zlib

import numpy as np

HERE = Path(__file__).resolve().parent
TRAINER = 1.70
def cameras(yaws, tilt):
    return np.array([[[math.cos(a), 0, math.sin(a)],
                      [-math.sin(a)*math.sin(tilt), -math.cos(tilt), math.cos(a)*math.sin(tilt)]]
                     for a in np.arange(yaws)*math.tau/yaws])


def roll(angle):
    c,s=math.cos(angle),math.sin(angle)
    return np.array([[c,-s,0],[s,c,0],[0,0,1]])


CAMERA=cameras(16,.42)
# Both bodies can face different ways. Cover the finest side view of the
# human head while it turns and nods, and the companion's full turning bank.
SKULL_VIEWS=np.concatenate([CAMERA @ roll(a) for a in [-.13,0,.13]])
HUMAN_VIEWS=[]
for bank in [-.06,0,.06]:
    for nod in [-.14,0,.14]:
        c,s=math.cos(nod),math.sin(nod)
        HUMAN_VIEWS.extend(cameras(48,.18) @ roll(bank) @ np.array([[1,0,0],[0,c,-s],[0,s,c]]))
DTYPE = [('uv','<f4',2),('tint','u1',4),('tag','<u4')]


def mesh(path):
    data = zlib.decompress(path.read_bytes()[4:])
    _, v, i, n, m = struct.unpack_from('<5I', data)
    attr = np.frombuffer(data, DTYPE, v, 20)
    faces = np.frombuffer(data, '<u4', i, 20+16*v).reshape(-1,3)
    xyz = np.frombuffer(data, '<i2', offset=20+16*v+4*i+32*m).reshape(n,v,4)[:,:,:3]
    return attr, faces, xyz


def spans(points, cameras=CAMERA):
    return np.array([np.ptp(points @ axes.T, axis=0) for axes in cameras])


def unit(x):
    return x / np.maximum(np.linalg.norm(x, axis=-1, keepdims=True), 1e-12)


def socket(tris, points, uv, source, by_uv):
    # Prefer the nearest point *on* the triangle, even across a UV seam.
    origin, vector, radius, length = source
    vertices = uv[tris] if by_uv else points[tris]
    delta = origin-vertices[:,0]
    a,b = vertices[:,1]-vertices[:,0], vertices[:,2]-vertices[:,0]
    dot = lambda x,y: (x*y).sum(axis=1)
    aa,ab,bb,da,db = dot(a,a),dot(a,b),dot(b,b),dot(delta,a),dot(delta,b)
    det = aa*bb-ab*ab
    denom = np.where(det>1e-14,det,1)
    u,v = (bb*da-ab*db)/denom,(aa*db-ab*da)/denom
    weights = np.stack([1-u-v,u,v],axis=-1)
    distances = np.linalg.norm(delta-u[:,None]*a-v[:,None]*b,axis=1)
    distances[(weights.min(axis=1)<-1e-6)|(det<=1e-14)] = np.inf
    for ix,jx in ((0,1),(1,2),(2,0)):
        edge=vertices[:,jx]-vertices[:,ix]
        t=np.clip(dot(origin-vertices[:,ix],edge)/np.maximum(dot(edge,edge),1e-12),0,1)
        d=np.linalg.norm(vertices[:,ix]+t[:,None]*edge-origin,axis=1)
        closer=(d<distances)&(det>1e-14)
        weights[closer]=0; weights[closer,ix]=1-t[closer]; weights[closer,jx]=t[closer]
        distances[closer]=d[closer]
    k=distances.argmin();ids=tris[k]; wt=weights[k]
    if distances[k]>(.002 if by_uv else .12):
        raise ValueError(f'No matching skin for {origin} (distance {distances[k]})')
    p=points[ids]; tangent=unit(p[1]-p[0]); normal=unit(np.cross(p[1]-p[0],p[2]-p[0]))
    bitangent=np.cross(normal,tangent)
    axis=normal if by_uv else unit(np.array(vector))
    local=np.array([tangent,bitangent,normal])@axis
    return struct.pack('<3I8f',*ids,*wt,*local,radius,length)


def bake_ports(path, config, attr, faces, points):
    tag=attr['tag'][faces[:,0]]
    allowed=((tag>>16)&15)!=1
    if 'material' in config:
        allowed &= (tag&255)==config['material']
    tris=faces[allowed]
    entries = [socket(tris,points,attr['uv'].astype(float),(uv,None,radius,length),True)
               for uv,radius,length in config.get('uv',[])]
    entries.extend(socket(tris,points,attr['uv'],s,False) for s in config.get('surface',[]))
    modes=['vents','tail','mane','plumage']
    path.write_bytes(struct.pack('<3I',0x31545250,len(entries),modes.index(config['behavior']))+b''.join(entries))


def calibrate(models, output):
    targets=json.loads((HERE/'stature.json').read_text())
    profiles={name:(kind,size) for kind,group in targets.items() for name,size in group.items()}
    if len(profiles)!=sum(map(len,targets.values())):
        raise ValueError('Duplicate stature entry')
    roster={p.stem for p in models.glob('*.mesh') if not p.stem.startswith('trainer-')}
    if roster!=set(profiles):
        raise ValueError(f'Unreviewed or stale species: {roster.symmetric_difference(profiles.keys())}')
    ports=json.loads((HERE/'flame_ports.json').read_text())
    references={}
    regions=json.loads((HERE/'skull_regions.json').read_text())
    heights=json.loads((HERE/'../../expedition/cast_heights.json').read_text())
    for path in sorted(models.glob('trainer-*.mesh')):
        name=path.stem[len('trainer-'):]
        attr,_,xyz=mesh(path)
        head=xyz[0,attr['tint'][:,3]>242].astype(float)/2048
        references[name]=spans(head,HUMAN_VIEWS).min(axis=0)*heights.get(name,TRAINER)
    result={}
    model_output=output/'models'
    model_output.mkdir(parents=True,exist_ok=True)
    for name,(basis,ratio) in sorted(profiles.items()):
        attr,faces,xyz=mesh(models/(name+'.mesh'))
        tags=attr['tag'];fire=((tags>>16)&15)==1; body=~fire
        if fire.any()!=(name in ports): raise ValueError(f'{name}: fire material and attachment list differ')
        pose=xyz[0].astype(float)/2048
        if name in ports: bake_ports(model_output/(name+'.ports'),ports[name],attr,faces,pose)
        visible=pose[body]; shape=spans(visible)
        scale=TRAINER*ratio/(shape[:,0].max() if basis=='span' else np.ptp(visible[:,1]))
        head=body & (((tags>>28)&1)>0)
        if head.sum()<12:
            if basis=='companion_height':
                box=regions[name]
                head=body & np.all((pose>=box[:3]) & (pose<=box[3:]),axis=1)
                if head.sum()<12: raise ValueError(f'{name}: empty skull box')
            else:
                head=body
        skull=spans(pose[head],SKULL_VIEWS).max(axis=0)
        fits={}
        if basis=='companion_height':
            # A long ear, fin or tail owns its own skin when measuring the skull.
            # Use the largest projected skull across actions independently of
            # the lead's narrowest view. A camera turn never rescales the pair.
            for sample in xyz[1:,head].astype(float)/2048:
                skull=np.maximum(skull,spans(sample,SKULL_VIEWS).max(axis=0))
            fits={who:round(min(1.0,float(np.min(ref*.975/np.maximum(skull*scale,.001)))),7)
                  for who,ref in references.items()}
        ext=json.loads((models/(name+'.json')).read_text())['extents']['all']
        idle_w=shape[:,0].max()*scale; idle_h=shape[:,1].max()*scale
        result[name]={'unit':round(scale,7),'standing':[round(idle_w,6),round(idle_h,6)],
                      'side':round(shape[4,0]*scale,6),'envelope':[round(max(ext[0]*scale,idle_w),6),round(max(ext[1]*scale,idle_h),6)],
                      'head_fit':fits, 'head_ratio':round(float(np.max(skull*scale/references['boy'])),5),
                      'height_ratio':round(float(np.ptp(visible[:,1])*scale/TRAINER),5)}
    (output/'stature.json').write_text(json.dumps(result,sort_keys=True,separators=(',',':'))+'\n')
    print(f'{len(result)} field statures, {len(ports)} skinned flame rigs, {len(references)} chibi head references')


def write_contacts(models, gallery, destination):
    # The 3-D rest mesh includes tails, wing tips and fire. Measure the
    # central body in the horizontal plane, in the same units as the camera.
    targets = json.loads((HERE/'stature.json').read_text())
    statures = json.loads((gallery/'stature.json').read_text())
    result = {}
    for group, entries in targets.items():
        for name, size in entries.items():
            attr, _, xyz = mesh(models/(name+'.mesh'))
            body = ((attr['tag'] >> 16) & 15) != 1
            row = statures[name]
            points = xyz[0,body].astype(float) * row['unit'] * row['head_fit'].get('boy',1.0) / 2048
            y = points[:,1]
            height = np.ptp(y)
            trunk = points[(y >= y.min()+.13*height) & (y <= y.min()+.68*height)]
            axes = np.percentile(np.abs(trunk[:,[0,2]]),92,axis=0)
            # A long tail or one wide wing cannot inflate the whole footprint.
            reach = min(max(axes), 1.6*min(axes)+.24*height) * 53/41
            if group=='span':
                base = np.clip(.38+size*.17,.57,1.35)
            elif group=='height':
                base = np.clip(.23+size*.39,.43,1.42)
            else:
                base = np.clip(.23+size*.29,.33,.58)
            # A round body keeps its established contact distance. Long torsos
            # extend the footprint; the most expansive appendages fit the stage.
            radius = base
            if max(axes) > 1.45*min(axes) and reach > 1.45*base and base < 1.05:
                extra = .34 if group=='companion_height' else .76
                if group=='height':
                    # A muzzle extends past the low torso band on quadrupeds.
                    # Include it, bounded by trunk thickness so spines stay soft.
                    outer = np.percentile(np.abs(points[:,[0,2]]),99.5,axis=0).max()
                    reach = max(reach,min(outer,max(axes)+.55*min(axes))*53/41)
                radius = min(reach,base+extra)
            result[name] = round(float(radius),4)
    destination.write_text(json.dumps(result,sort_keys=True,indent=2)+'\n')


if __name__=='__main__':
    parser=argparse.ArgumentParser()
    parser.add_argument('models',type=Path)
    parser.add_argument('gallery',type=Path)
    parser.add_argument('--contacts',type=Path,help='write ground radii from a calibrated gallery')
    a=parser.parse_args()
    if a.contacts:
        write_contacts(a.models,a.gallery,a.contacts)
    else:
        calibrate(a.models,a.gallery)
