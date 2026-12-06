"""Draw the physical atlas from numeric relief. Optional author tool, not a build dependency.
Source, attribution and projection: expedition/city/globe/README.md.
Run with Python 3 + numpy + netCDF4 + Pillow and the path to earth_gebco_06m_p.grd.
"""
import sys
from pathlib import Path
import numpy as np
from netCDF4 import Dataset
from PIL import Image

out = Path(__file__).resolve().parents[1] / "expedition/city/globe"
rng = np.random.default_rng(712)


def rgb(field, palette):
    xp, colors = zip(*palette)
    return np.stack([np.interp(field, xp, [(k >> s) & 255 for k in colors])
                     for s in (16, 8, 0)], axis=2).astype("f")


def save(name, a):
    Image.fromarray(np.clip(a, 0, 255).astype("uint8")).save(out / (name+".png"))


def relief(path):
    with Dataset(path) as grid:
        assert grid["lon"][0] == -179.95 and grid["lat"][0] == -89.95
        z = np.roll(np.asarray(grid["z"][:], "f")[::-1], -1540, axis=1)
    y, x = np.indices(z.shape, dtype="f")
    lat = 89.95-y/10
    # Elevation classes, sea floor etching and NW side lighting.
    colors = rgb(z, [(-8000,0x04152c),(-5500,0x0b263d),(-3000,0x104859),
                     (-1200,0x137485),(-200,0x239fa1),(-0.1,0x66d5cc),
                     (0,0x95cb89),(80,0x43977a),(250,0x629761),(500,0xb2b776),
                     (1200,0xe2b775),(2600,0xb2744a),(3700,0xd6a97b),
                     (4400,0xfaf3d9),(5800,0xfffbf9)])
    polar = np.clip((np.abs(lat)-61+(np.maximum(z,0)/250))/14, 0, 1) * (z>=0)
    colors += (np.array([213,239,243],"f")-colors) * polar[:,:,None]
    dy, dx = np.gradient(z)
    colors *= (1+np.tanh((dx+dy)/np.where(z>0,255,740))*np.where(z>0,0.47,0.22))[:,:,None]
    coast = np.zeros(z.shape,bool)
    for axis in (0,1):
        for offset in (1,-1):
            coast |= (z>=0)&(np.roll(z,offset,axis=axis)<0)
    colors[coast] = (250,222,137)
    marks = ((x-260)%150<2) | (y%150<2)
    colors[marks] += (np.array([202,213,213])-colors[marks])*0.14
    colors += rng.normal(0,1.94,z.shape).astype("f")[:,:,None]
    save("earth",colors)


def field(x,y,n):
    # Periodic value noise in longitude for a seamless scrolling map.
    grid = rng.normal(size=(n,n)).astype("f")
    a,b = x*n,y*n
    i,j = np.floor(a).astype(int),np.floor(b).astype(int)
    def smooth(d):
        return d*d*(3-2*d)
    s,t = smooth(a-i),smooth(b-j)
    def blend(k):
        return (1-s)*grid[k%n,i%n]+s*grid[k%n,(i+1)%n]
    return ((1-t)*blend(j)+t*blend(j+1)).astype("f")


def cloud():
    y,x = np.indices((900,1800),dtype="f")/1800
    # Several rotating systems and a meandering polar front.
    for u,v,twist in [(0.53,0.17,4.3),(0.75,0.32,-4.1),(.30,.34,-2.7),(.14,.16,2.9)]:
        a,b = x-u,y-v
        t = twist*np.exp(-460*(a*a+b*b))
        x,y=u+a*np.cos(t)-b*np.sin(t),v+b*np.cos(t)+a*np.sin(t)
    x=x+0.008*field(x,y,22)
    y=y+0.007*field(x,y,18)
    h=sum(field(x,y*1.38,10*2**k)*0.66**k for k in range(7))
    m=np.clip(0.49+0.26*h,0,1)
    dy,dx=np.gradient(h)
    c=rgb(m,[(0,0x0b1632),(0.40,0x23375c),(0.52,0x537697),(0.7,0xc1d5e4),(1,0xfff2da)])
    c *= (1+0.25*np.tanh((dx+dy)*5))[:,:,None]
    alpha=(np.interp(m,[0,.30,.48,.72,1],[165,164,152,224,249]))
    save("cloud", np.dstack((c,alpha)))


if __name__ == "__main__":
    relief(sys.argv[1])
    cloud()
