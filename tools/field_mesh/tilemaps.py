"""Compile the playable 32 px terrain grids and their independently sorted scenery.

The navigation plan supplies shores, paths, doorways, prop anchors and bases.
Only the journal overview is flattened. The game reads tile IDs and draws the
foreground objects at the same world pivots that were used for collision.
"""
import base64
import math
import random
import zlib

import numpy as np
from PIL import Image, ImageDraw, ImageEnhance

TILE = 32
COLS, ROWS = 72, 48
SIZE = (TILE * COLS, TILE * ROWS)
SCALE = TILE / 10
INK = "#283947"
BARK = "#684433"
SNOW = "#f1fbf8"
PINE = "#175653"


def px(value):
    return round(value * SCALE)


def point(x, y):
    return px(x), px(y)


def ground_chip(kind, seed, winter, autumn):
    """Author the repeating material tiles at their final integer pixel size."""
    rng = random.Random(seed)
    chip = Image.new("RGB", (TILE, TILE))
    d = ImageDraw.Draw(chip)
    if kind == "stone":
        mortar, shade, light = "#a59d8a", "#c6b89e", "#fff3ce"
        tones = ["#e6d6b7", "#e9d9bb", "#e2cead", "#ecdbb8"]
        if winter:
            mortar, shade, light = "#8797a5", "#a7b7bf", "#ecf2e3"
            tones = ["#cbd3cf", "#d6d9cf", "#c8cfce", "#d3d5cc"]
        d.rectangle((0, 0, 31, 31), fill=mortar)
        for j in range(4):
            y = j * 8
            for x in range(-8 * (j % 2), 32, 16):
                d.rectangle((x, y, x + 14, y + 6), fill=shade)
                d.rectangle((x + 1, y, x + 13, y + 5), fill=rng.choice(tones))
                d.line((x + 1, y, x + 13, y), fill=light)
                if rng.randrange(3) == 0:
                    d.line((x + 5, y + 4, x + 8, y + 4), fill=shade)
    elif kind == "water":
        d.rectangle((0, 0, 31, 31), fill="#388ead" if not winter else "#527e9f")
        for i in range(6):
            x, y = rng.randrange(29), rng.randrange(31)
            d.line((x, y, x + rng.randrange(3, 15), y), fill=rng.choice(["#5eb6c3", "#287ca5", "#62b4c9"]))
            if i == 0:
                d.line((x + 1, y + 1, x + 4, y + 1), fill="#bcf0e5")
    elif kind == "planks":
        d.rectangle((0, 0, 31, 31), fill="#674a3b")
        for y in range(0, 32, 8):
            d.rectangle((0, y, 31, y + 6), fill=rng.choice(["#bb774a", "#cf9253", "#c88c5c"]))
            d.line((0, y, 31, y), fill="#f1bd72")
            d.line((3, y + 3, 17, y + 3), fill="#a16845")
            for x in (2, 29):
                d.point((x, y + 2), fill=INK)
    elif kind == "thicket":
        base, shadow, body, rim = "#246351", "#1d5949", "#428354", "#80b95b"
        if autumn:
            base, shadow, body, rim = "#50653d", "#3a563f", "#79934c", "#c2c865"
        if winter:
            base, shadow, body, rim = "#507994", "#305572", "#6997ad", "#bfdeec"
        d.rectangle((0, 0, 31, 31), fill=base)
        for y in range(0, 36, 8):
            for x in range(-4, 36, 8):
                a = x + (4 if y % 16 else 0)
                d.polygon([(a - 5, y), (a, y - 5), (a + 4, y), (a + 3, y + 4),
                           (a, y + 5), (a - 5, y + 3)], fill=shadow)
                d.rectangle((a - 3, y - 2, a + 2, y + 2), fill=body)
                d.line((a - 3, y - 1, a - 1, y - 3, a + 1, y - 3), fill=rim)
                if not rng.randrange(9):
                    d.rectangle((a, y, a + 1, y + 1), fill="#ffd283")
    else:
        base, highlight, deep = "#91ce70", "#b4e186", "#72b765"
        if autumn:
            base, highlight, deep = "#c0d578", "#dce78f", "#a4ba55"
        if winter:
            base, highlight, deep = "#d9edf0", "#f6fffa", "#b2d6e1"
        d.rectangle((0, 0, 31, 31), fill=base)
        for _ in range(7):
            x, y = rng.randrange(28), rng.randrange(28)
            d.line((x, y, x + rng.randrange(2, 6), y), fill=rng.choice([deep, highlight]))
        for _ in range(2):
            x, y = rng.randrange(2, 28), rng.randrange(4, 30)
            d.line((x - 1, y - 2, x + 1, y, x + 3, y - 3), fill=deep)
            d.point((x, y - 2), fill=highlight)
        if kind == "flowers":
            petal = rng.choice(["#fff9d5", "#f1a5a3", "#fcda68"])
            for _ in range(3):
                x, y = rng.randrange(3, 29), rng.randrange(3, 28)
                d.line((x - 2, y + 1, x, y + 3, x + 2, y + 1), fill="#427455")
                d.line((x - 2, y, x + 2, y), fill=petal, width=2)
                d.line((x, y - 1, x, y + 2), fill=petal, width=2)
                d.point((x, y), fill="#e87b43")
    return ImageEnhance.Color(chip).enhance(0.82)


def layer(kind, district, rng):
    chips = [np.asarray(ground_chip(kind, i, district == 16, district == 28)) for i in range(12)]
    weights = rng.integers(0, len(chips), size=(ROWS, COLS))
    if kind == "grass":
        flowers = [np.asarray(ground_chip("flowers", i, False, district == 28)) for i in range(4)]
        patches = rng.random((ROWS, COLS)) < (0.10 if district != 16 else 0.0)
        weights[patches] = len(chips) + rng.integers(0, 4, size=patches.sum())
        chips.extend(flowers)
    grid = np.array(chips)[weights]
    return grid.transpose(0, 2, 1, 3, 4).reshape(SIZE[1], SIZE[0], 3)


def terrain(district, plan, items):
    rng = np.random.default_rng(district)
    # The land mask is the simulation's geometry, not an image of the scene.
    cells = np.frombuffer(zlib.decompress(base64.b64decode(plan["land"])), np.uint8).reshape(480, 720)
    uy = np.minimum(479, np.rint(np.arange(SIZE[1]) / SCALE).astype(int))
    ux = np.minimum(719, np.rint(np.arange(SIZE[0]) / SCALE).astype(int))
    land = cells[np.ix_(uy, ux)] != 0
    grass = layer("grass", district, rng)
    soil = layer("thicket", district, rng)
    y, x = np.ogrid[:SIZE[1], :SIZE[0]]
    if district == 19:
        water = (x > px(357) + 142 * np.sin(y / 196)) & (x < px(586) + 137 * np.sin(y / 224))
    elif district == 16:
        water = ((y > px(146) + 55 * np.sin(x / 184)) & (y < px(358) + 52 * np.cos(x / 108))
                 & (x > px(172) + 45 * np.sin(y / 137)) & (x < px(602) + 70 * np.sin(y / 106)))
    elif district == 3:
        water = (y > px(373)) | ((y > px(203)) & (x < px(90)))
    else:
        water = (x > px(581) - 69 * np.cos(y / 149)) | (y > px(414))
    water &= ~land
    soil[water] = layer("water", district, rng)[water]
    # Shallow water follows the whole shore, including the far bank. Test
    # against the dry mask, without wrapping an edge onto the opposite coast.
    shoal = np.zeros_like(water)
    for step in (7, 15, 23):
        shoal[:, step:] |= ~water[:, :-step]
        shoal[:, :-step] |= ~water[:, step:]
        shoal[step:] |= ~water[:-step]
        shoal[:-step] |= ~water[step:]
    shoal &= water
    soil[shoal] = soil[shoal] * .62 + np.array([159, 225, 208]) * .38
    # The bank has a dark vertical face and a narrow sunlit grass lip.
    shore = ~land & np.roll(land, 7, axis=0)
    soil[shore] = (118, 96, 67) if district != 16 else (86, 135, 156)
    soil[~land & np.roll(land, 3, axis=0)] = (63, 108, 65) if district != 16 else (156, 203, 218)
    soil[land] = grass[land]
    routes = Image.new("L", SIZE)
    pen = ImageDraw.Draw(routes)
    for line in plan["lanes"]:
        pts = [point(x, y) for x, y in line]
        pen.line(pts, fill=1, width=px(14), joint="curve")
        for x0, y0 in (pts[0], pts[-1]):
            pen.ellipse((x0 - 21, y0 - 21, x0 + 21, y0 + 21), fill=1)
    if district == 3:
        pen.ellipse((*point(310, 126), *point(410, 201)), fill=1)
    if district == 28:
        pen.ellipse((*point(320, 229), *point(400, 311)), fill=1)
    for item in items:
        if "home" in item:
            x0, y0, *_ = item["bounds"]
            pen.rectangle((*point(x0 - 9, y0 - 1), *point(x0 + 9, y0 + 10)), fill=1)
    stone = (np.asarray(routes) != 0) & land
    paving = layer("stone", district, rng)
    soil[stone] = paving[stone]
    boundary = np.zeros_like(stone)
    for axis in (0, 1):
        for direction in (-1, 1):
            boundary |= np.roll(stone, direction, axis) & ~stone & land
    soil[boundary] = (138, 139, 96) if district != 16 else (132, 158, 165)
    # Bridges share the anchor lines of their two railings.
    bridge = None
    if district == 19:
        bridge = (x > px(394)) & (x < px(479)) & (y > px(180)) & (y < px(245))
    if district == 16:
        bridge = (x > px(418)) & (x < px(557)) & (y > px(254)) & (y < px(292))
    if bridge is not None:
        mask = bridge & land
        soil[mask] = layer("planks", district, rng)[mask]
    ground = Image.fromarray(soil)
    garden(ground, district, items, land & ~stone, shoal)
    return ground, cells, water[np.ix_(np.arange(480) * 32 // 10, np.arange(720) * 32 // 10)]


def garden(ground, district, items, grass, shoal):
    """Plant borders on the grass beside a fence, leaving the paths open."""
    rng = random.Random(830 + district)
    d = ImageDraw.Draw(ground)
    if district == 28:
        # A compass rose inset in the orchard paving.
        x, y = point(360, 270)
        for r, color, width in ((109,"#b59163",5),(103,"#fff2cc",4),(91,"#cbb284",3),(32,"#c09869",5)):
            d.ellipse((x-r, y-r, x+r, y+r), outline=color, width=width)
        for i in range(8):
            a = math.pi * i / 4
            r = 90 if i % 2 == 0 else 60
            u, v = math.cos(a), math.sin(a)
            tip = (x+r*u, y+r*v)
            for side, fill in ((1,"#a98860"),(-1,"#fff2ca")):
                d.polygon([(x,y), tip, (x+19*u+side*10*v,y+19*v-side*10*u)], fill=fill)
        d.ellipse((x-12,y-12,x+12,y+12), fill="#66a9a1",outline="#836843",width=4)
    for item in items:
        if item.get("kind") != "rail" or district == 16:
            continue
        x, y, u, v, _ = item["anchors"]
        if abs(y-v) > 2:
            continue
        for a in range(px(x)+4, px(u)-2, 9):
            b = px(y+3) + rng.randrange(8)
            if not grass[b-4:b+6,a-4:a+6].all():
                continue
            d.ellipse((a-6,b-1,a+6,b+5),fill="#548758")
            d.polygon([(a-5,b-3),(a-2,b+3),(a+4,b+2),(a+6,b-4),(a,b-1)],fill="#85b45b")
            if rng.randrange(5):
                tone = rng.choice(("#fdf1c5","#ffbb83","#dd796b","#f9da6c"))
                d.line((a-3,b-2,a+3,b-2),fill=tone,width=3)
                d.line((a,b-5,a,b+1),fill=tone,width=3)
                d.rectangle((a-1,b-3,a+1,b-2),fill="#f6a44c")
    for _ in range(3600):
        x, y = rng.randrange(11, ground.width-11), rng.randrange(8, ground.height-8)
        if not shoal[y-4:y+5,x-8:x+9].all():
            continue
        d.line((x-9,y+4,x+8,y+4),fill="#b5eee0",width=2)
        if district == 16 or rng.randrange(3):
            d.ellipse((x-6,y-3,x+6,y+3),fill="#729ca1",outline="#546e80")
            d.line((x-3,y-2,x+2,y-2),fill="#def3e6",width=2)
        else:
            d.pieslice((x-8,y-4,x+8,y+4),30,350,fill="#72b88a",outline="#367f72",width=2)
            d.line((x-3,y-2,x+2,y-2),fill="#f5daae",width=2)


def export_chips(ground, sheet):
    """Deduplicate the transition variants as well as the plain tiles."""
    ids, cells = {}, []
    for y in range(0, ground.height, TILE):
        row = []
        for x in range(0, ground.width, TILE):
            tile = ground.crop((x, y, x + TILE, y + TILE))
            row.append(ids.setdefault(tile.tobytes(), len(ids)))
        cells.append(row)
    width = 48
    atlas = Image.new("RGB", (width * TILE, math.ceil(len(ids) / width) * TILE))
    for raw, number in ids.items():
        atlas.paste(Image.frombytes("RGB", (TILE, TILE), raw), (number % width * TILE, number // width * TILE))
    atlas.save(sheet, compress_level=3)
    return cells


def cottage(width, height, kind, district, door):
    """One freestanding, transparent building with a sill at its floor pivot."""
    w, h = width, height
    mid = w // 2
    im = Image.new("RGBA", (w, h))
    d = ImageDraw.Draw(im)
    wall = round(h * 0.55)
    left, right = round(w * 0.045), round(w * 0.955)
    half, high = round((door[2] - door[0]) * SCALE / 2), px(door[3] - door[1])
    roof = ["#6e3842", "#a03f3b", "#d55741", "#e76f46", "#ff9a56"]
    if district == 16:
        roof = ["#354859", "#496174", "#7da5bd", "#b8dbe2", "#eff9ff"]
    elif district == 3 and kind in ("office", "hall"):
        roof = ["#234855", "#2e606b", "#448c91", "#66b8ae", "#a9e4c9"]
    # Cream clapboard, masonry foundation, timber and lit panes.
    d.rectangle((left, wall - 5, right, h-1), fill="#724c42", outline=INK, width=3)
    d.rectangle((left+4, wall, right-4, h-9), fill="#f4d6a1")
    for y in range(wall, h-10, 9):
        d.line((left+5, y, right-5, y), fill="#d9b17c", width=2)
    for x in (left+3, right-8, mid-half-7, mid+half+1):
        d.rectangle((x, wall, x+4, h-6), fill="#875542")
        d.line((x+1, wall, x+1, h-7), fill="#bd8659")
    d.rectangle((left+3, wall, right-3, wall+10), fill="#a37655")
    d.line((left+4, h-7, right-4, h-7), fill="#d6b99a", width=2)
    for x in ((left+mid-half)//2, (right+mid+half)//2):
        hw = max(5, (mid-half-left)//3-2)
        top = wall + round(h*.092)
        bottom = h-round(h*.105)
        d.rectangle((x-hw-3,top-3,x+hw+3,bottom+3), fill="#fff2cc", outline=BARK, width=2)
        d.rectangle((x-hw,top,x+hw,bottom), fill="#315566")
        d.rectangle((x-hw+2,top+4,x+hw-2,bottom-2), fill="#5d97a4" if district!=16 else "#ffb854")
        d.polygon([(x-hw+2,bottom-2),(x+hw-2,top+6),(x+hw-2,bottom-2)],fill="#9bd6d4" if district!=16 else "#ffdd88")
        d.line((x,top,x,bottom),fill="#fff4d2",width=3)
        d.line((x-hw,(top+bottom)//2,x+hw,(top+bottom)//2),fill="#fff4d2",width=2)
        d.rectangle((x-hw-5,bottom+3,x+hw+5,bottom+8),fill="#854535",outline=INK,width=1)
        for xx in range(x-hw, x+hw, 6):
            d.ellipse((xx-3,bottom-1,xx+4,bottom+5),fill=PINE)
            d.rectangle((xx-1,bottom-3,xx+2,bottom),fill="#ffb656" if xx%4 else "#ef7563")
    d.rectangle((mid-half-3,h-high-4,mid+half+3,h), fill="#85553a",outline=INK,width=2)
    d.rectangle((mid-half,h-high,mid+half,h-1),fill="#4b3431")
    for a,b in ((mid-half+2,mid-2),(mid+2,mid+half-2)):
        d.rectangle((a,h-high+3,b,h-4),fill="#ac5b3f",outline="#e69462",width=2)
        d.rectangle((a+2,h-high+6,b-2,h-high//2),fill="#397384",outline=BARK,width=2)
    for x in (mid-4,mid+4):
        d.ellipse((x-2,h-high//3-2,x+2,h-high//3+2),fill="#ffe77b")
    # Offset chimney, steep tiled roof, double fascia, dormer and ridge caps.
    x = round(w*.72)
    d.rectangle((x,2,x+round(w*.11),round(h*.27)),fill="#a66554",outline=INK,width=2)
    d.rectangle((x-3,0,x+round(w*.11)+3,7),fill="#dbbf91",outline=INK,width=2)
    ridge = round(h*.11)
    d.polygon([(1,wall),(round(.13*w),ridge),(round(.87*w),ridge),(w-2,wall),
               (w-2,wall+6),(1,wall+6)], fill=INK)
    for y in range(ridge+3,wall,9):
        dx = round((wall-y)*w*.13/(wall-ridge))+3
        end = min(y+8,wall)
        d.rectangle((dx,y,w-dx,end),fill=roof[2])
        d.line((dx,y,w-dx,y),fill=roof[4],width=2)
        d.line((dx,end,w-dx,end),fill=roof[1],width=2)
        for xx in range(dx+(y//9%2)*6,w-dx-2,13):
            d.line((xx, y+1, xx-1, end),fill=roof[1],width=2)
            d.line((xx+2, y+2, xx+1, end-2),fill=roof[3],width=2)
    d.rectangle((round(.12*w),ridge-3,round(.88*w),ridge+5),fill=roof[1],outline=INK,width=2)
    d.line((round(.12*w)+3,ridge-1,round(.88*w)-3,ridge-1),fill=roof[4],width=2)
    d.rectangle((1,wall-3,w-2,wall+5),fill=roof[0],outline=INK,width=2)
    d.line((4,wall-1,w-5,wall-1),fill=roof[4],width=2)
    span = round(w*.21)
    apex = round(h*.23)
    d.polygon([(mid-span,wall+4),(mid,apex),(mid+span,wall+4)],fill="#fbe5ad",outline=INK,width=4)
    for x in (mid-span,mid+span):
        d.line((x,wall+2,mid,apex),fill=roof[0],width=8)
        d.line((x,wall-1,mid,apex-3),fill=roof[3],width=4)
    radius = max(5,min(round(h*.062),round(w*.066)))
    y = round(h*.443)
    d.ellipse((mid-radius,y-radius,mid+radius,y+radius),fill="#6bb3bf",outline=INK,width=3)
    d.line((mid,y-radius+2,mid,y+radius-2),fill="#fff2ca",width=2)
    d.line((mid-radius+2,y,mid+radius-2,y),fill="#fff2ca",width=2)
    return im


def tree(w, h, season, variant):
    rng = random.Random(90+variant)
    im = Image.new("RGBA", (w, h))
    d = ImageDraw.Draw(im)
    x = w//2
    trunk = max(4, round(w*0.085))
    d.polygon([(x-trunk*2,h-1),(x-trunk,h-10),(x-trunk,h//2),(x+trunk,h//2),
               (x+trunk,h-8),(x+trunk*2,h-1)],fill=BARK,outline=INK,width=2)
    d.rectangle((x-trunk+3, h*0.65, x-1, h-5),fill="#b47544")
    d.line((x+2,h-20,x+4,h-5),fill="#48342a",width=2)
    if season == 16:
        for i in range(3):
            y0 = round(h*(0.36-0.18*i))
            r = round(w*(0.48-i*0.084))
            for off, color in ((0,INK),(-4,"#20586a"),(-12,"#609697"),(-22,"#c5e7ee"),(-27,SNOW)):
                y = round(h*(.87-.18*i))+off
                a = max(4, r+off//2)
                d.polygon([(x,y0),(x+a,y-6),(x+a//2,y-10),(x+a//3,y-3),(x,y),
                           (x-a//2,y-7),(x-a,y-2)],fill=color)
        return im
    tones = ["#174941","#226452","#2d8352","#51a34e","#80c757","#b4e977"]
    if season==28:
        tones=["#574132","#8a5633","#bc7431","#dd9734","#f3b944","#ffe37d"]
    elif variant%3==1:
        tones=["#174140","#215449","#2b785a","#479959","#65b96b","#acce6d"]
    if season==3 and variant==2:
        tones=["#79465b","#a1546a","#c47078","#e39891","#ffb9ad","#ffdfc2"]
    # Staggered leaf clusters form the canopy and its individual scalloped rim.
    lobes=[(.50,.44,.42),(.30,.57,.28),(.67,.57,.29),(.5,.66,.24),
           (.24,.40,.20),(.76,.40,.20),(.52,.36,.32),(.42,.23,.22),(.64,.28,.21)]
    for i,(cx,cy,rad) in enumerate(lobes):
        xx,yy,r=round(cx*w),round(cy*h),round(rad*w)
        for dy,dx,k,c in [(0,0,1.0,0),(-2,0,.955,1),(-.18*r,-.06*r,.82,2),
                          (-.32*r,-.10*r,.67,3),(-.47*r,-.17*r,.46,4)]:
            rx=r*k;ry=rx*.78
            d.ellipse((xx+dx-rx,yy+dy-ry,xx+dx+rx,yy+dy+ry),fill=tones[c])
        for n in range(max(11,r)):
            a=rng.random()*math.tau
            dist=math.sqrt(rng.random())*.85
            u=round(xx+math.cos(a)*r*dist)
            v=round(yy+math.sin(a)*r*.74*dist)
            idx=max(1,min(5,round(3.3-(v-yy)*3/r)+rng.randrange(-1,2)))
            leaf=max(2,r//7)
            d.polygon([(u-leaf,v),(u,v-leaf//2-1),(u+leaf,v-1),(u,v+leaf//2)],fill=tones[idx])
    return im


def rail(points, rope=False):
    """Draw a sloping white fence or a sagging rope above its own foot line."""
    if rope:
        knots = [points[i:i+4] for i in range(0,len(points),4)]
    else:
        x,y,u,v,h=points
        count=max(1,round(math.hypot(u-x,v-y)/6))
        knots=[(x+(u-x)*i/count,y+(v-y)*i/count-h,y+(v-y)*i/count,2.0) for i in range(count+1)]
    left=min(px(x-w/2) for x,_,_,w in knots)-4
    right=max(px(x+w/2) for x,_,_,w in knots)+5
    top=min(px(y) for _,y,_,_ in knots)-6
    bottom=max(px(base) for _,_,base,_ in knots)+1
    im=Image.new("RGBA",(right-left,bottom-top))
    d=ImageDraw.Draw(im)
    for level in ([0] if rope else [0.22,0.62]):
        line=[(px(x)-left,px(y+(base-y)*level)-top) for x,y,base,_ in knots]
        for width,color in ([(6,INK),(3,"#f1b674")] if rope else [(10,"#505a60"),(7,"#dfd9bc"),(3,"#fffae5")]):
            d.line(line,fill=color,width=width)
    for x,y,base,w in knots:
        if not w:
            continue
        a,b=px(x)-left,px(y)-top
        span=max(3,px(w)//2)
        d.rectangle((a-span-1,b-1,a+span+1,px(base)-top),fill="#96603b" if rope else "#ede5c9",outline=INK,width=2)
        d.line((a-span+2,b,a-span+2,px(base)-top-3),fill="#fff5d7",width=2)
        d.rectangle((a-span-2,b-2,a+span+2,b+3),fill="#f4c982" if rope else "#ffffed",outline=INK)
    return left,top,im


def post(w,h):
    im=Image.new("RGBA",(w,h))
    d=ImageDraw.Draw(im)
    d.rectangle((w*.36,h*.31,w*.64,h),fill="#704c42",outline=INK,width=2)
    d.rectangle((w*.18,h*.85,w*.82,h),fill="#77604e",outline=INK,width=2)
    d.rectangle((1,h*.14,w-2,h*.46),fill="#e69836",outline=INK,width=2)
    d.rectangle((4,h*.17,w-5,h*.36),fill="#fff5a6")
    d.polygon([(0,h*.15),(w//2,0),(w-1,h*.15)],fill=INK)
    return im


def fountain(w,h):
    im=Image.new("RGBA",(w,h))
    d=ImageDraw.Draw(im)
    for inset,color in ((0,INK),(3,"#958573"),(12,"#fce4b1"),(16,"#a99480"),(19,INK),(22,"#377e94"),(27,"#57b8bc")):
        d.ellipse((inset,inset,w-1-inset,h-1-inset-(6 if inset>=12 else 0)),fill=color)
    x,y=w//2,h//2
    for a in (18,29,42):
        d.ellipse((x-a,y-a//2,x+a,y+a//2),outline="#b5f6e4",width=2)
    for angle in range(0,360,45):
        a=math.radians(angle)
        u,v=x+34*math.cos(a),y+22*math.sin(a)
        d.line((x,y,u,v-14,u+4,v),fill="#dbfff8",width=4)
    d.ellipse((x-14,y-23,x+14,y+4),fill="#e0ac62",outline=INK,width=2)
    d.ellipse((x-10,y-23,x+10,y-6),fill="#fff9a9")
    return im


def objects(district, items, cells, water):
    # All planted objects below use the bounds in the street plan. Background
    # forest is confined to already impassable land, away from path approaches.
    rng=random.Random(district)
    pieces=[]
    for item in items:
        kind=item.get("kind")
        if "home" in item:
            x,y,w,h,style=item["bounds"]
            bmp=cottage(px(w),px(h),style,district,item["door"])
        elif kind in ("rail","rope"):
            x,y,bmp=rail(item["anchors"],kind=="rope")
            pieces.append((None,x,y,bmp,item["foot"]))
            continue
        elif kind in ("tree","post"):
            x,y,w,h=item["anchors"]
            bmp=tree(px(w),px(h),district,rng.randrange(3)) if kind=="tree" else post(px(w),px(h))
        elif district==3 and item.get("base")==228:
            x,y=364,228
            bmp=fountain(px(66),px(42))
        else:
            raise ValueError(f"Missing tiled prop for map {district}: {item}")
        pieces.append((y,px(x)-bmp.width//2,px(y)-bmp.height,bmp,None))
    # Trees on the back bank share a handful of canopy sprites per region.
    # Keeping them independent gives a clean silhouette even at a bend.
    trees=[tree(px(35+i*2),px(46+i*2),district,i) for i in range(3)]
    for row in range(13):
        for col in range(18):
            x=col*42+12+row%2*19+rng.randrange(-5,6)
            y=row*39+14+rng.randrange(-3,9)
            if x>719 or y>476 or rng.random()<.18:
                continue
            if water[max(0,y-9):y+9,max(0,x-19):x+19].any():
                continue
            if cells[max(0,y-38):y+15,max(0,x-23):x+23].any():
                continue
            if any(abs(x-a["bounds"][0])<a["bounds"][2]*.5+22 and
                   a["base"]-a["bounds"][3]-10<y<a["base"]+30 for a in items if "home" in a):
                continue
            bmp=rng.choice(trees)
            pieces.append((y,px(x)-bmp.width//2,px(y)-bmp.height,bmp,None))
    return pieces


def cast_shadows(ground, scenery, items, floor_depth):
    d = ImageDraw.Draw(ground, "RGBA")
    houses = {(px(i["bounds"][0]), px(i["base"])) for i in items if "home" in i}
    shadow = (25, 50, 56, 64)
    for base,left,top,bmp,foot in scenery:
        w,h = bmp.size
        x,y = left+w//2,top+h
        if foot is not None:
            a = np.arange(left+4,left+w-4)
            b = floor_depth(a/SCALE,foot)*SCALE
            d.line(list(zip((a+3).tolist(),(b+1).astype(int).tolist())), fill=shadow, width=5)
        elif (x,y) in houses:
            r = round(.46*w)
            d.polygon([(x-r,y-12),(x+r-4,y-h//5),(x+r+17,y-6),
                       (x+r+7,y+8),(x-r+10,y+8)],fill=shadow)
            d.line((x-r,y,x+r,y),fill=shadow,width=4)
        else:
            r = w*0.39
            d.ellipse((x-r+6,y-r*.26,x+r+6,y+r*.16),fill=shadow)
            d.ellipse((x-r*.5,y-r*.11,x+r*.5,y+r*.07),fill=(15,20,35,72))


def bake_tiles(target, district, layout, items, floor_depth):
    ground,cells,water=terrain(district,layout,items)
    dest=target/"streets"/"tiles"
    dest.mkdir(parents=True,exist_ok=True)
    scenery=objects(district,items,cells,water)
    cast_shadows(ground,scenery,items,floor_depth)
    ids=export_chips(ground,dest/f"{district}.png")
    # A sloped fence may have the player in front of one end and behind
    # the other. Slice only at a change in the local contact-line depth.
    pieces=[]
    for base,left,top,bmp,foot in scenery:
        if foot is None:
            pieces.append((base,left,top,bmp))
            continue
        depths=np.round(floor_depth((np.arange(bmp.width)+left+0.5)/SCALE,foot))
        edges=np.flatnonzero(np.diff(depths))+1
        for a,b in zip([0,*edges],[*edges,bmp.width]):
            strip=bmp.crop((a,0,b,bmp.height))
            if strip.getbbox():
                pieces.append((float(depths[a]),left+int(a),top,strip))
    for base,left,top,bmp in sorted(pieces,key=lambda p:p[0]):
        ground.paste(bmp,(left,top),bmp)
    ground.save(target/"city/atlas"/f"{district}.png",compress_level=3)
    return ids,pieces
