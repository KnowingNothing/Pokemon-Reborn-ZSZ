"""Assemble outdoor scenery from the player's installed 32px Reborn tile library.

All coordinates refer to individual cells of the local RPG Maker tilesets.
No source PNGs, maps or bitmaps produced here are distributed in the repo.
"""
from functools import lru_cache
from pathlib import Path
import math
import random

import numpy as np
from PIL import Image, ImageEnhance, ImageOps, ImageDraw

SHEETS = Path(__file__).resolve().parents[2] / "local/game/Graphics/Tilesets"
N = Image.Resampling.NEAREST


@lru_cache(None)
def tile(name, x, y, w=1, h=1):
    with Image.open(SHEETS / (name + ".png")) as f:
        return f.crop((32*x, 32*y, 32*(x+w), 32*(y+h))).convert("RGBA")


def colorize(im, dark, middle, light):
    new = ImageOps.colorize(im.convert("L"), dark, light, middle, midpoint=127)
    new.putalpha(im.getchannel("A"))
    return new


def diffuse(im, dest, x, y):
    dest.paste(im, (int(x), int(y)), im)


def foliage(region, index):
    if region in (16, 30):
        return (tile("Tao",2,40,3,2),tile("Route4",2,19,2,3),tile("Tao",0,44,2,2))[index%3]
    if region == 28:
        if index % 3 == 0:
            return tile("Rhodochrine",5,55,3,3)
        if index % 3 == 1:
            return tile("Route2",6,35,2,2)
        return colorize(tile("Chrysolia",4,4,3,3), "#281d35","#c47736","#ffe78d")
    if region == 3 and index % 5 in (1,4):
        return tile("Chrysolia",0,82,3,3)
    return [tile("Chrysolia",4,4,3,3), tile("ObsidiaPark",5,13,3,3),
            tile("Chrysolia",5,86,3,3), tile("Aventurine",0,19,3,3),
            tile("Chrysolia",0,31,2,3)][index % 5]


@lru_cache(None)
def tree_sprite(w,h,region,variant):
    base = foliage(region,variant)
    mask = base.getbbox()
    base = base.crop(mask)
    if base.width>base.height*1.23 or base.width*1.22<base.height:
        h = min(h, round(w*base.height/base.width*1.18))
        w = min(w, round(h*base.width/base.height*1.18))
    return base.resize((w,h),N)


def home_sprite(width,height,kind,z,door):
    # Keep the actual doorway centred on the same hinge as the enterable building.
    snow = z==16
    timber = tile("Aventurine",3,15,5,4)
    roof = timber.crop((0,0,160,79))
    walls = timber.crop((0,79,160,128))
    variant = round((door[0]+door[2])/2)
    mid = width//2
    destination = Image.new("RGBA",(width,height))
    roof_palette=("#522941","#c74739","#ffba71")
    if snow:
        roof_palette=("#252c41","#6a91bd","#f6ffff")
    elif kind in ("hall","office") and z==3:
        roof_palette=("#1e303a","#258187","#ace4c8")
    elif variant%3==1:
        roof_palette=("#47233a","#b73847","#ff985f")
    # Separate the chimney and roof slope so the dormer and eaves can vary by building.
    roof=colorize(roof,*roof_palette)
    # Retain the grey masonry of the chimney while changing the tile palette.
    roof.paste(timber.crop((110,0,142,48)),(110,0))
    if snow:
        src=tile("Ametrine",0,9,5,4)
        roof=src.crop((0,0,160,81))
    elif variant in (248,88,289,514,616):
        roof=tile("Chrysolia",0,20,5,2)
        roof=colorize(roof,*roof_palette)
    rx,ry,b,h=door
    high=round((h-ry)*3.2)
    half=round((b-rx)*1.6)
    floor=height-1
    edge=round(height*.605)
    if snow:
        edge=round(height*.64)
    # Pillars, horizontal siding, window shutters and door from the timber cabin.
    house_w=width-2*round(.035*width)
    x0=mid-house_w//2
    walls=walls.resize((house_w,height-edge+4),N)
    destination.paste(walls,(x0,edge-4),walls)
    # Rebuild the recessed porch with a matching-sized leaf.
    entry=timber.crop((64,93,96,128)).resize((half*2,high),N)
    trim=timber.crop((59,87,101,128)).resize((half*2+10,high+10),N)
    diffuse(trim,destination,mid-half-5,floor-high-9)
    diffuse(entry,destination,mid-half,floor-high+1)
    roof=roof.resize((width,edge+4),N)
    diffuse(roof,destination,0,0)
    if not snow:
        # Ridge, roof vents, decorative bargeboard and inset eyebrow window.
        d = ImageDraw.Draw(destination)
        ink,brick,bright=roof_palette
        # Short staggered seams between fired ceramic shingles.
        pixels=np.array(destination)
        region=pixels[:edge,:,:3].astype(int)
        y,x=np.indices(region.shape[:2])
        mask=(pixels[:edge,:,3]>0) & (region[:,:,0]>110) & (region[:,:,0]-region[:,:,1]>42)
        rows=y//11
        highlight=((y%11==1) | ((x+rows%2*9)%18==4)) & mask
        shade=((y%11==0) | ((x+rows%2*9)%18<2)) & mask
        region[highlight]+=18
        region[shade]-=[29,18,10]
        pixels[:edge,:,:3]=np.clip(region,0,255)
        destination=Image.fromarray(pixels)
        d=ImageDraw.Draw(destination)
        if width>185:
            ww=round(min(width*.44,height*.55))
            top=edge-round(ww*.58)
            bottom=edge+3
            x=mid
            d.polygon([(x-ww//2,bottom),(x,top),(x+ww//2,bottom)],fill="#efd298",outline=ink,width=4)
            d.line((x-ww//2,bottom+1,x+ww//2,bottom+1),fill="#673a2e",width=6)
            for k in (-1,1):
                d.line((x,top,x+ww//2*k,bottom),fill=ink,width=12)
                d.line((x,top-2,x+ww//2*k,bottom-2),fill=brick,width=7)
                d.line((x,top-5,x+ww//2*k,bottom-5),fill=bright,width=2)
            pane=timber.crop((36,94,60,117))
            span=round(min(ww*.34,(bottom-top)*.43))
            diffuse(pane.resize((span,span),N),destination,x-span//2,bottom-span-4)
    # Split planting beds frame the door. Nothing gets baked over the aperture.
    for side in [-1,1]:
        x=mid+side*round(width*.326)
        if snow:
            tubs=tile("Ametrine",4,8)
        elif kind=="shop":
            tubs=tile("Chrysolia",4,30,2,1)
        else:
            tubs=tile("ObsidiaPark",4,11+variant%7)
        s=min(round(width*.155),round(height*.207))
        tubs=tubs.resize((s,s),N)
        diffuse(tubs,destination,x-s//2,height-s)
    return destination


@lru_cache(None)
def grass_blade(z,variant):
    im=tile("Aventurine",2,3,1,2).crop((0,0,32,58))
    if z==28:
        im=colorize(im,"#253623","#799244","#ffdb86")
    if z==29:
        im=colorize(im,"#0c3736","#499447","#cff16e")
    if variant%2:
        im=ImageOps.mirror(im)
    return im.resize((32,35+2*variant),N)


def grass_rows(z,plan):
    rng=random.Random(100+z)
    for left,top,right,bottom in plan['grass']:
        for row in range(top,bottom+1):
            strip=Image.new("RGBA",((right-left+1)*32,46))
            for i in range(right-left+1):
                a=grass_blade(z,rng.randrange(5))
                diffuse(a,strip,i*32,46-a.height)
            yield ((row+1)*10,left*32,(row+1)*32-46,strip)


def mountain_rock(z,variant):
    if z==31:
        if variant%5==0:
            return tile("Tao",0,18,3,3)
        return tile("Tao",0,11,3,3)
    if z in (16,30):
        return [tile("Route4",0,9,3,3),tile("Ametrine",0,13,3,3),
                tile("Route4",0,0,3,3)][variant%3]
    return tile("Chrysolia",0,90,3,3)


def entrance(z):
    if z in (30,31):
        return colorize(tile("Cavetiles",0,3,3,3),"#090c22","#586a86","#d6f5ff")
    return colorize(tile("Cavetiles",0,3,3,3),"#090f22","#52644b","#c9c482")


def blit_center(out,chip,x,y,size=None):
    if size:
        chip=chip.resize(size,N)
    diffuse(chip,out,x-chip.width//2,y-chip.height)


def rock_faces(out,land,z,rng):
    """Build ledges from a top row, a shaded face and broken talus at its foot."""
    mask=Image.new("L",out.size,0)
    blocks=Image.new("RGB",out.size)
    steps=[(190,136,202),(550,273,340)] if z==30 else []
    if z==31:
        wall=tile("Tao",0,11,3,3)
    elif z in (16,30):
        wall=tile("Route4",0,9,3,3)
    else:
        wall=tile("Chrysolia",0,90,3,3)
    for j in range(1,47):
        for i in range(1,71):
            x,y=i*32,j*32
            if land[y,x] or not land[y+32,x]:
                continue
            if any(abs(i*10-u)<26 and v-18<j*10<w+8 for u,v,w in steps):
                continue
            h=64 if z==29 else 96
            chip=wall.crop((32,0,64,96)).resize((32,h),N)
            if not land[y+32,x-32]:
                chip=wall.crop((0,0,32,96)).resize((32,h),N)
            elif not land[y+32,x+32]:
                chip=wall.crop((64,0,96,96)).resize((32,h),N)
            for k in range(h//32):
                yy=y+32-h+k*32
                if yy<0:continue
                part=chip.crop((0,k*32,32,k*32+32))
                blocks.paste(part,(x-16,yy),part)
                mask.paste(part.getchannel("A"),(x-16,yy))
    out.paste(blocks, mask=Image.fromarray(np.where(land,0,np.asarray(mask)).astype(np.uint8)))
    stair=tile("Aventurine",3,9,3,1).resize((92,48),N)
    d=ImageDraw.Draw(stair)
    for edge in (0,84):
        d.rectangle((edge,0,edge+7,47),fill="#59404a")
        d.rectangle((edge+1,0,edge+5,47),fill="#94604b")
        d.line((edge+2,0,edge+2,47),fill="#f5cf92",width=2)
        for y in (7,30):
            d.rectangle((edge+2,y,edge+5,y+3),fill="#473747")
            d.line((edge+2,y,edge+4,y),fill="#e1ad78")
    for x,lo,hi in steps:
        for y in range(round(lo*3.2)-24,round(hi*3.2),48):
            h=min(48,round(hi*3.2)-y)
            diffuse(stair.crop((0,0,92,h)),out,round(x*3.2)-46,y)


def wild_surface(z,plan,soil,land,road,water,items):
    """Composite the local materials at native resolution before packing the tiles."""
    rng=random.Random(500+z)
    ground=Image.fromarray(soil)
    w,h=ground.size
    rock=z in (16,30,31)
    # Understory has a few discrete tones. Exposed ground shows through the canopy.
    if z==31:
        colors=["#191c35","#151929","#101326"]
    elif z in (16,30):
        colors=["#434962","#566079","#363850"]
    elif z==28:
        colors=["#524b2a","#635635","#725735"]
    else:
        colors=["#164738","#214c3f","#1c503a"]
    leaves=Image.new("RGB",(w,h),colors[0])
    brush=ImageDraw.Draw(leaves)
    for _ in range(5300):
        x,y=rng.randrange(w),rng.randrange(h)
        brush.polygon([(x,y-9),(x+13,y),(x,y+8),(x-13,y)],fill=rng.choice(colors))
    if z==31:
        arr = np.asarray(loam(31,ground.size,612))
        arr[water]=soil[water]*np.array([.43,.75,.91])
        ground=Image.fromarray(arr)
    if rock:
        leaves=crags(z,ground.size)
    # Set broader undergrowth masses well behind the bank and clear of paths.
    for y in range(5,h+72,48):
        for x in range(-15,w+48,68):
            a,b=x+rng.randrange(-13,14),y+rng.randrange(-11,11)
            if rock:
                if rng.random()>.17 or z==31: continue
                block=mountain_rock(z,rng.randrange(2))
            else:
                block=foliage(z,rng.randrange(5))
            blit_center(leaves,block,a,b)
    leaves=ImageEnhance.Color(leaves).enhance(.82)
    ground.paste(leaves,mask=Image.fromarray((~(land|water)).astype(np.uint8)*255))
    # Narrow strata and earth along the two edges of a worn trail.
    if z!=31:
        dry=land & ~water
        apron=np.zeros_like(road)
        for shift in (3,6):
            for axis in (0,1):
                apron |= np.roll(road,shift,axis=axis) | np.roll(road,-shift,axis=axis)
        arr=np.array(ground)
        rim=dry & ~road & apron
        arr[rim]=arr[rim]*.79+np.array([105,109,98])*.21
        ground=Image.fromarray(arr)
    # Ferns, wildflowers, gravel, autumn leaves, ice and crystals. Keep the
    # middle of the path readable; border plantings gather in irregular pockets.
    flora=[tile("Aventurine",6,8),tile("Aventurine",7,7),tile("ObsidiaPark",4,12),
           tile("ObsidiaPark",4,14),tile("Aventurine",6,10),tile("Rhodochrine",2,53),
           tile("Chrysolia",2,86),tile("Rhodochrine",2,52)]
    if z==28:
        flora=[tile("Rhodochrine",2,54),tile("Rhodochrine",3,53),
               tile("Route2",7,34),tile("Rhodochrine",1,53),*flora[:4]]
    if z in (16,30):
        flora=[tile("Ametrine",4,8),tile("Ametrine",7,8),tile("Tao",5,44),
               tile("Route4",4,19),tile("Tao",6,44)]
    if z==31:
        flora=[tile("Tao",5,15),tile("Iolia",1,10),tile("Ametrine",4,30),
               tile("Tao",7,15),tile("Iolia",0,12)]
    for _ in range(1060 if z==29 else (650 if not rock else 695)):
        x,y=rng.randrange(45,w-45),rng.randrange(43,h-42)
        if not land[y,x] or road[y,x]: continue
        if land[y-18:y+18,x-18:x+18].all() and rng.random()>.13:
            continue
        pool=rng.sample(flora,2)
        for _ in range(rng.randrange(2,5)):
            a,b=x+rng.randint(-36,36),y+rng.randint(-22,22)
            if a<12 or a>w-12 or b<32 or b>h-10 or not land[b,a] or road[b,a] or water[b,a]: continue
            bot=rng.choice(pool)
            blit_center(ground,bot,a,b)
    # Patches of stars reflected in the lake floor and mineral veins on its banks.
    if z==31:
        for _ in range(180):
            x,y=rng.randrange(55,w-55),rng.randrange(75,h-35)
            if not water[y,x]:continue
            if not water[y-20:y+20,x-20:x+20].all():
                blit_center(ground,tile("Iolia",rng.randrange(4),rng.choice([10,11,12])),x,y)
            else:
                blit_center(ground,tile("Ametrine",5,30),x,y)
    if z in (19,28,29,3):
        for f in items:
            if f.get('kind')!='rail':
                continue
            a,b,c,d,_=f["anchors"]
            if abs(b-d)>3:continue
            cols=rng.choice([11,12,13,15,16])
            for x in range(round(a)+4,round(c),9):
                blit_center(ground,tile("ObsidiaPark",4,cols),round(x*3.2),round(b*3.2)+20)
    if z in (16,30,31):
        rock_faces(ground,land,z,rng)
    for x,y in plan["caverns"]:
        blit_center(ground,entrance(z),round(x*3.2),round(y*3.2)-3,(203,181))
    return ground


def outcrop(kind,z,w,h,x):
    if kind=="crystal":
        source=Image.new("RGBA",(158,135))
        cluster=tile("Ametrine",0,37,2,2)
        for side,a,b in [(False,83,18),(True,14,29)]:
            blade=ImageOps.mirror(cluster) if side else cluster
            diffuse(blade,source,a,b)
        diffuse(tile("Tao",0,49,4,2),source,14,38)
        diffuse(tile("Shaymin",2,41),source,64,23)
        for side,xx in enumerate((31,59,84,107)):
            diffuse(tile("Iolia",side%2,10),source,xx,87-(xx%5))
        diffuse(tile("Victory Road",3,14),source,20,94)
        diffuse(tile("Iolia",0,12),source,100,86)
        diffuse(tile("Iolia",1,10),source,61,91)
        if x%4==2:
            source=colorize(source,"#372343","#bd57b2","#ffe9e3")
        elif x%4==3:
            source=colorize(source,"#14295c","#329e9c","#b8fff3")
        elif x%4==0:
            source=colorize(source,"#281453","#8362c7","#f4e9ff")
    else:
        source=tile("Tao",5,15,2,1) if z==31 else tile("Ametrine",6,42,2,2)
    return source.crop(source.getbbox()).resize((w,h),N)


def border_props(z,cells,water):
    """The front row of tree crowns and stone spires crosses the path edge."""
    rng = random.Random(z+491)
    sprites=[tree_sprite(107,125,z,n) for n in range(5)]
    if z==31:
        sprites=[tile("Shaymin",0,34,2,3),tile("Tao",3,13,2,2),
                 tile("Tao",0,49,4,2),tile("Shaymin",2,34,2,3)]
    if z==30:
        sprites.extend([tile("Route4",2,19,2,3),tile("Tao",3,4,2,2)])
    exclusions={29:[(160,110,53)],30:[(380,230,52)],31:[(600,130,54)]}
    for row in range(26):
        for col in range(30):
            x=col*24+row%2*13+rng.randrange(-4,5)
            y=row*19+rng.randrange(-4,6)
            if not (6<x<715 and 10<y<478):continue
            if water[y-6:y+5,x-6:x+6].any() or cells[y-10:y+9,x-7:x+8].any():continue
            if not cells[max(0,y-40):y+34,max(0,x-31):x+30].any():continue
            if z in (3,19,28,29) and not cells[max(0,y-28):y+18,max(0,x-20):x+20].any():continue
            if any(abs(x-a)<d and abs(y-b)<55 for a,b,d in exclusions.get(z,[])):continue
            if rng.random() < (.61 if z in (16,30,31) else .40):continue
            p=rng.choice(sprites)
            yield y,round(x*3.2)-p.width//2,round(y*3.2)-p.height,p,None


def loam(z, size, seed):
    """A seamless series of gravel tiles, with no grid or straight mortar joins."""
    rng=random.Random(seed)
    palettes={
        31:["#4a506b","#545d73","#383f57","#384358","#70778f"],
        30:["#abb6be","#c6cfd4","#8397a1","#919ba2","#ebeeda"],
        29:["#bd9568","#d9b578","#98775a","#a58460","#e6ce85"],
        28:["#dcbc87","#e2ca96","#b89762","#c5a472","#fbecb6"],
        19:["#dbc18e","#eed19a","#c2a46f","#b89a6f","#fff2c1"],
    }
    base,light,shade,dark,rim=palettes[z]
    chips=[]
    for i in range(16):
        im=Image.new('RGB',(32,32),base)
        d=ImageDraw.Draw(im)
        for _ in range(21):
            x,y=rng.randrange(32),rng.randrange(32)
            d.line((x,y,x+rng.randint(1,4),y),fill=rng.choice([shade,light]),width=rng.randrange(1,3))
        if i%4==0:
            x,y=rng.randint(6,22),rng.randint(4,28)
            d.polygon([(x-4,y-1),(x+4,y-3),(x+6,y+1),(x,y+3),(x-5,y+2)],fill=dark)
            d.line((x-4,y,x+1,y-2,x+4,y-2),fill=rim,width=2)
        chips.append(np.asarray(ImageEnhance.Color(im).enhance(.82)))
    h,w=size[1]//32,size[0]//32
    indices=np.random.default_rng(seed).integers(0,16,(h,w))
    return np.array(chips)[indices].transpose(0,2,1,3,4).reshape(*size[::-1],3)


def scree(profile, z):
    """Break the ridge lines into shelves and weathered channels at the tile scale."""
    w,h=profile.size
    rng=np.random.default_rng(305+z)
    # Two-pixel material details match the cliffs and snow caps in Route 4.
    def field(sx,sy):
        n=rng.standard_normal((h//sy+1,w//sx+1),dtype=np.float32)
        return np.asarray(Image.fromarray(n).resize((w//2,h//2),Image.Resampling.BICUBIC))

    y,x=np.ogrid[0:h:2,0:w:2]
    fracture=field(7,12)
    beds=field(36,19)
    rubble=field(4,4)
    dy=10*beds+5*field(11,7)+rubble
    dx=11*field(26,47)+4*fracture+1.2*rubble
    row=np.clip(np.rint(y+dy).astype(int),0,h-1)
    col=np.clip(np.rint(x+dx).astype(int),0,w-1)
    relief=np.asarray(profile)[row,col].astype(np.float32)
    # A narrow highlight above each fault, a dark lip below it. Draw the
    # miniature stone faces in stepped values rather than soft noise.
    strata=fracture+0.54*beds+0.32*rubble
    step=np.floor(strata*1.1)
    tilt=(step-np.roll(step,1,axis=0))+(step-np.roll(step,1,axis=1))
    shade=np.clip(tilt,-2,2)*7+step*2
    shade[relief[:,:,0]>185]*=.48
    if z==31:
        shade*=.57
    relief+=shade[:,:,None]
    return Image.fromarray(np.clip(relief,0,255).astype(np.uint8)).resize((w,h),N)


def crags(z,size):
    """Overlapping granite ridges, with snow and directional light."""
    width,height=size
    ice = z!=31
    palettes=([["#49577a","#5b6d91","#788ba7","#99a9bf","#b5c9d8","#d4e4eb","#eef6fa"],
               ["#303d5f","#495775","#657695","#8197b2","#abbfd4","#c9dce7","#f0f8ff"]]
              if ice else
              [["#0e1427","#171d34","#222b40","#30374e","#41485e","#45516c","#505b78"],
               ["#10142b","#1c213a","#282f47","#323b59","#414866","#4b5879","#5f6688"]])
    out=Image.new('RGB',size,palettes[0][1])
    rng=random.Random(891+z)
    d=ImageDraw.Draw(out)
    for band,y in enumerate(range(-72,height+232,113 if ice else 86)):
        x=-180
        while x<width+90:
            w=rng.randint(112,275) if ice else rng.randint(92,181)
            h=rng.randint(105,192) if ice else rng.randint(85,133)
            palette=palettes[rng.randrange(2)]
            cx=x+rng.randrange(w//3,2*w//3)
            cy=y+rng.randrange(-48,49)
            x0,x1=x,x+w
            top=(cx,cy-h)
            core=(cx+rng.randrange(-25,21),cy-h*.43)
            left=(x+int(.22*w),cy-h*.57)
            right=(x+int(.74*w),cy-h*.66)
            p=(cx+int(.21*w),cy+16)
            q=(cx-int(.28*w),cy+12)
            edge=(x+w,cy+54)
            bottom=(x+int(w*.55),cy+54)
            d.polygon([(x-65,cy+54),left,top,right,edge,bottom],fill=palette[1])
            d.polygon([(x-64,cy+48),left,top,q],fill=palette[4])
            d.polygon([top,left,q,core],fill=palette[3])
            d.polygon([core,q,bottom],fill=palette[2])
            d.polygon([core,top,right,p,bottom],fill=palette[1])
            d.polygon([right,p,edge],fill=palette[2])
            d.polygon([top,core,p],fill=palette[0])
            for _ in range(17):
                u=rng.randint(x+12,x+w-10)
                v=cy-rng.randint(5,h//3)
                d.polygon([(u,v),(u+rng.randrange(-7,8),v+14),(u+rng.randrange(-22,22),v+41)],fill=palette[rng.randrange(1,4)])
            if ice:
                a=cy-h
                d.polygon([top,right,(cx+w*.13,a+h*.29),(cx+w*.11,a+h*.48),
                           (cx+w*.04,a+h*.26),core,(cx-w*.07,a+h*.31),left],fill=palette[5])
                d.polygon([left,top,(cx-w*.06,a+h*.28),(cx-w*.14,a+h*.32)],fill=palette[6])
            x+=int(w*.76)
    return scree(out,z)
