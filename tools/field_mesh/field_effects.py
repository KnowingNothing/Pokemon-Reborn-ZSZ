"""Loopable field-scale media at Retina resolution, with transparent edges."""
import math
import sys
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw

DEST=Path(sys.argv[1]);DEST.mkdir(parents=True,exist_ok=True)
N=128;COUNT=32
Y,X=np.mgrid[0:N,0:N]/(N-1);X=2*X-1;Y=1-2*Y
rng=np.random.default_rng(6671)
noise=rng.random((48,48))
def fade(a,b,p):
    q=np.clip((p-a)/(b-a),0,1);return q*q*(3-2*q)
def field(x,y):
    i=np.floor(x).astype(int);j=np.floor(y).astype(int)
    fx=fade(0,1,x-i);fy=fade(0,1,y-j)
    a=noise[j%48,i%48]*(1-fx)+noise[j%48,(i+1)%48]*fx
    b=noise[(j+1)%48,i%48]*(1-fx)+noise[(j+1)%48,(i+1)%48]*fx
    return a*(1-fy)+b*fy
def advect(x,y,p):
    # Two advection windows overlap across their reset, giving continuous
    # convection without reversing the direction of rising material.
    p=p%1.;q=(p+.5)%1.;a=(1-math.cos(2*math.pi*p))*.5
    return (field(x,y-5*p)*a+field(x+7,y-5*q)*(1-a))
def raster(rgb,alpha):
    out=np.zeros((N,N,4),'uint8');out[:,:,:3]=np.uint8(np.clip(rgb,0,255));out[:,:,3]=(np.clip(alpha,0,1)*255).astype('uint8')
    return Image.fromarray(out)
def mix(c,d,k):return np.array(c)+(np.array(d)-c)*k[:,:,None]
def boxblur_edge(dx,dy):
    return (1-fade(.89,1,abs(dx)))*(1-fade(.89,1,abs(dy)))
def frame(kind,t):
    a=t*math.tau;r=np.hypot(X,Y);phi=np.arctan2(Y,X)
    if kind in ('fire','smoke','dark','steam'):
        h=(Y+1)*.5
        w=advect(X*1.64+8,h*3.4+4,t)
        n=advect(X*3.2+w*2.8+4,h*5.3+3,t)*.68+advect(X*6.1-w,h*8.3,t)*.32
        core=abs(X+(w-.5)*(.10+.95*h)+.12*np.sin(h*7-a)*(h+.12))
        if kind=='fire':
            width=.47+.22*np.sin(h*3.6)-.51*h
            density=width-core+(n-.48)*(.41+1.42*h)
            alpha=fade(-.09,.22,density)*fade(.02,.2,h)*(1-fade(.63+.27*w,.985,h))*boxblur_edge(X,Y)
            temp=np.clip(.17+density*.75+.66*(1-h)+.35*(n-.5),0,1)
            rgb=mix([226,57,14],[255,174,44],fade(.28,.67,temp))
            rgb=rgb+(np.array([255,246,163])-rgb)*fade(.67,.98,temp)[:,:,None]
        else:
            w=advect(X*3+3,Y*3+6,t)
            cloud=(1-fade(.24,.99,r+(w-.5)*.55))
            alpha=cloud*(.21+.60*n)*boxblur_edge(X,Y)
            colors={'smoke':([58,60,68],[148,140,143]),'dark':([41,31,66],[160,117,199]),'steam':([102,156,183],[232,246,249])}
            rgb=mix(*colors[kind],n)
        return raster(rgb,alpha)
    if kind in ('water','ring','psychic','wind','waterjet'):
        if kind=='waterjet':
            line=Y-.07*np.sin(X*6-a)-.04*np.sin(X*13+a*2)
            thickness=.045+.12*((X+1)*.5)
            alpha=(1-fade(thickness*.52,thickness*1.4,abs(line)))*(1-fade(.85,1,abs(X)))
            rgb=mix([53,148,221],[217,252,255],.52+.43*np.cos(line*22+X*2-a))
        else:
            spin=phi*3-a*2; off=.030*np.sin(spin)+.02*np.sin(phi*5+a)
            rr=r+off
            band=np.exp(-((rr-.69-.07*np.sin(a))/.04)**2)+.48*np.exp(-((rr-.50+.06*np.cos(a))/.026)**2)
            bright=.35+.65*(.5+.5*np.cos(phi*2.0+a))**2
            alpha=band*bright
            rgb=mix([48,147,207],[233,252,255],np.clip(bright*.79+band*.21,0,1))
            if kind=='psychic':rgb=mix([131,82,213],[255,205,238],bright)
            if kind=='wind':alpha*=fade(-.8,.22,np.sin(phi*2+rr*10-a));rgb=mix([156,193,183],[245,252,218],bright)
        return raster(rgb,alpha)
    im=Image.new('RGBA',(N,N));dr=ImageDraw.Draw(im)
    def p(x,y):return (round((x+1)*.5*(N-1)),round((1-y)*.5*(N-1)))
    if kind=='electric':
        def ridge(x):return math.sin(math.pi*(x+1)/2)*(.11*math.sin(x*11+a)+.14*math.cos(x*7-a*2)+.07*math.sin(x*19+a*3))
        points=[(x,ridge(x)) for x in np.linspace(-.94,.94,17)]
        for j in (4,8,12):
            x,y=points[j];sign=(-1)**(j//4);branch=[(x,y),(x+.06,y+sign*.18),(x+.13,y+sign*.14),(x+.22,y+sign*(.38+.07*math.sin(a)))]
            dr.line([p(*q) for q in branch],fill=(255,221,110,190),width=2)
        for w,c in [(10,(255,157,34,42)),(5,(255,197,62,215)),(2,(255,252,222,255))]:
            dr.line([p(*q) for q in points],fill=c,width=w,joint='curve')
    elif kind in ('leaf','petal','shard','stone'):
        if kind=='stone':
            xy=[(-.67,.12),(-.28,.60),(.35,.52),(.75,.12),(.46,-.48),(-.29,-.57)]
            colors=['#a77a52','#d4a171','#826349','#bb8a61','#765b49','#d7b38a']
        elif kind=='shard':
            xy=[(0,.86),(.30,.23),(.23,-.39),(-.04,-.75),(-.29,-.30),(-.27,.38)]
            colors=['#e3feff','#87d0ed','#6eadd8','#b8efff','#87dae7','#f1ffff']
        else:
            xy=[(0,.86),(.33,.46),(.43,-.14),(.14,-.51),(-.08,-.71),(-.43,-.24),(-.39,.33)]
            colors=(['#d4ed9c','#89c978','#629e66','#699c59','#88b65e','#b0d987','#8ac971'] if kind=='leaf' else ['#fff0e8','#f5bcd4','#d588aa','#ce84a1','#f6d0de','#f8b7cb','#f5c0d3'])
        turning=.70+.27*math.cos(a);slant=.13*math.sin(a)
        xy=[(x*turning+y*slant,y) for x,y in xy]
        for i,q in enumerate(xy):dr.polygon([p(.07*math.sin(a),-.02),p(*q),p(*xy[(i+1)%len(xy)])],fill=colors[i])
    return im
for kind in ('fire','smoke','dark','steam','ring','waterjet','wind','psychic','electric','leaf','petal','shard','stone'):
    atlas=Image.new('RGBA',(N*8,N*4))
    for i in range(COUNT):atlas.paste(frame(kind,i/COUNT),(i%8*N,i//8*N))
    atlas.save(DEST/(kind+'.png'))

# White alpha masks, tinted at draw time. The fan's near half-width matches
# the 0.18-cell allowance on both sides of the caster in Battle#contains?.
cone = Image.new("RGBA", (512, 512))
half = round(256 * 0.18 / (0.18 + 2.15))
ImageDraw.Draw(cone).polygon([(0, 256 - half), (511, 0), (511, 511), (0, 256 + half)], fill="white")
cone.save(DEST / "cone.png")


def mask(name, alpha):
    out = Image.new("RGBA", (alpha.shape[1], alpha.shape[0]), "white")
    out.putalpha(Image.fromarray(np.uint8(255 * np.clip(alpha, 0, 1))))
    out.save(DEST / (name + ".png"))


v, u = np.mgrid[-1:1:512j, -1:1:768j]
mask("vignette", fade(0.48, 1.48, np.hypot(u, v)))
v, u = np.mgrid[-1:1:128j, 0:1:768j]
mask("ray", (1 - fade(0.45, 1.0, u)) * (1 - fade(u * .63, u + .02, np.abs(v))))
