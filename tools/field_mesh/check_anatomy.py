"""Check the shipped poses, soles and body materials, including alternate forms."""
import argparse
import json
from pathlib import Path
import struct
import zlib

import numpy as np

CHANNELS = {'fire': 1, 'water': 2, 'charge': 3, 'crystal': 4, 'mist': 5, 'heat': 6, 'ring': 7, 'moon': 8, 'cheek': 9, 'waterSkin': 10, 'antler': 11}


def inspect(base, idle_frames):
    metadata = json.loads(base.with_suffix('.json').read_text())['anatomy']
    raw = zlib.decompress(base.with_suffix('.mesh').read_bytes()[4:])
    _, points, indices, frames, materials = struct.unpack_from('<5I', raw)
    fixed = np.dtype([('uv', '<f4', 2), ('color', 'u1', 4), ('tag', '<u4')])
    tags = np.frombuffer(raw, fixed, count=points, offset=20)['tag']
    channels = (tags >> 16) & 15
    flex = (tags >> 11) & 31
    responsive = int(np.count_nonzero(flex > 5))
    if responsive < 12:
        raise ValueError(f'{base.name}: no articulated skin response')
    signature = int(np.count_nonzero((tags >> 29) != 0))
    if metadata.get('display') and signature < 6:
        raise ValueError(f'{base.name}: empty {metadata["display"]["kind"]} display')
    counts = {}
    for key in metadata['surfaces']:
        label = key.replace('Joint', '').replace('Region', '')
        tagged = channels == CHANNELS[label]
        count = int(np.count_nonzero(tagged))
        if not count or not np.any((tags[tagged] >> 20) & 255):
            raise ValueError(f'{base.name}: empty material region {label}')
        counts[label] = count
    offset = 20 + points*16 + indices*4 + materials*32
    xyz = np.frombuffer(raw, '<i2', offset=offset).reshape(frames, points, 4)[:idle_frames, :, :3]
    changed = np.any(xyz != xyz[0], axis=(0, 2))
    if not changed.any():
        raise ValueError(f'{base.name}: no breathing or independent idle motion')
    soles = 0
    if metadata['grounded']:
        y = xyz[0, :, 1].astype(float)
        floor = y <= y.min() + (y.max()-y.min())*.10
        if np.any(changed & floor):
            raise ValueError(f'{base.name}: idle foot drift')
        soles = int(np.count_nonzero(floor))
    ports = 0
    if counts.get('fire'):
        data = base.with_suffix('.ports').read_bytes()
        magic, ports, style = struct.unpack_from('<3I', data)
        if magic != 0x31545250 or not 1 <= ports <= 9 or len(data) != 12+44*ports:
            raise ValueError(f'{base.name}: invalid fire rig')
        all_poses = np.frombuffer(raw, '<i2', offset=offset).reshape(frames, points, 4)[:,:,:3]
        for row in struct.iter_unpack('<3I8f', data[12:]):
            indices,bary,axis,radius,length = list(row[:3]),row[3:6],row[6:9],row[9],row[10]
            tri = all_poses[:,indices,:].astype(float)/2048
            normals = np.cross(tri[:,1]-tri[:,0],tri[:,2]-tri[:,0])
            if (np.min(np.linalg.norm(normals,axis=1))<1e-8 or any(channels[list(indices)] == 1)
                or abs(sum(bary)-1)>.001 or abs(np.linalg.norm(axis)-1)>.001 or not 0<radius<length):
                raise ValueError(f'{base.name}: detached or degenerate nozzle')
        if base.name=='cyndaquil' and (ports!=4 or style!=0):
            raise ValueError('Cyndaquil needs four separately bound back vents')
    return {'responsive_vertices':responsive,'signature_vertices':signature,'sockets':ports,'part': metadata['tissue'], 'grounded': metadata['grounded'], 'fixed_sole_vertices': soles,
            'moving_vertices': int(np.count_nonzero(changed)), 'material_vertices': counts}


def check_independent_headings(gallery, sizes, clips):
    from fit_partners import mesh, roll
    from math import sin, cos, tau
    models=gallery/'models'
    heights=json.loads((gallery.parent/'cast_heights.json').read_text())

    def dimensions(points, tilt, banks):
        spans=[]
        for angle in np.arange(13)*tau/13+.092:
            camera=np.array([[cos(angle),0,sin(angle)],[-sin(angle)*sin(tilt),-cos(tilt),cos(angle)*sin(tilt)]])
            for bank in banks:
                spans.append(np.ptp(points @ (camera @ roll(bank)).T,axis=-2))
        return np.array(spans)

    references={}
    for path in models.glob('trainer-*.mesh'):
        name=path.stem[len('trainer-'):]
        attr,_,xyz=mesh(path)
        skull=xyz[0,attr['tint'][:,3]>242].astype(float)/2048
        references[name]=dimensions(skull,.18,[-.047,.037]).min(axis=0)*heights.get(name,1.70)

    frames=np.cumsum([0,*clips.values()])[:-1]+np.array(list(clips.values()))//2
    for name,row in sizes.items():
        if not row['head_fit']: continue
        attr,_,xyz=mesh(models/(name+'.mesh'))
        skull=((attr['tag']>>28)&1)>0
        points=xyz[frames][:,skull].astype(float)/2048
        if points.shape[1]<12: raise ValueError(f'{name}: no measured skull')
        widest=dimensions(points,.42,[-.119,.107]).max(axis=(0,1))*row['unit']
        for human,ref in references.items():
            if np.any(widest*row['head_fit'][human]>ref):
                raise ValueError(f'{name}: head exceeds independently facing {human}')


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('expedition', type=Path)
    parser.add_argument('--report', type=Path)
    args = parser.parse_args()
    gallery = args.expedition/'gallery'
    roster = json.loads((gallery/'index.json').read_text())['mon']
    clips = json.loads((args.expedition/'mesh_clips.json').read_text())
    idle = clips['idle']
    result = {name: inspect(gallery/'models'/name, idle) for name in sorted(roster)}
    sizes = json.loads((gallery/'stature.json').read_text())
    if set(sizes)!=set(roster): raise ValueError('Stature roster differs from the installed models')
    for name, row in sizes.items():
        fits = row['head_fit']
        if fits and (max(fits.values()) > 1 or min(fits.values()) <= 0 or row['head_ratio']*fits['boy'] > .981):
            raise ValueError(f'{name}: head larger than the field reference')
    check_independent_headings(gallery,sizes,clips)
    if args.report:
        args.report.write_text(json.dumps(result, ensure_ascii=False, indent=2)+'\n')
    print(f"{len(result)} subjects, {sum(item['grounded'] for item in result.values())} planted idle poses, material masks and independent head limits passed")
