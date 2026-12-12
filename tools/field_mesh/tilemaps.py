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
from countryside import border_props, grass_rows, home_sprite, tree_sprite, wild_surface, loam, outcrop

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
    chips = [np.asarray(ground_chip(kind, i, district in (16,30), district == 28)) for i in range(12)]
    weights = rng.integers(0, len(chips), size=(ROWS, COLS))
    if kind == "grass":
        flowers = [np.asarray(ground_chip("flowers", i, False, district == 28)) for i in range(4)]
        patches = rng.random((ROWS, COLS)) < (0.10 if district not in (16,30,31) else 0.0)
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
    if district == 3:
        # The fountain is on a stone apron. Its collision cutout isn't a forest.
        land[px(186):px(229),px(330):px(398)] = True
    grass = layer("grass", district, rng)
    soil = np.zeros_like(grass)
    y, x = np.ogrid[:SIZE[1], :SIZE[0]]
    if district == 29:
        water = np.abs(y-px(272)-30*np.sin(x/157)) < 112 + np.cos(x/68)*36
    elif district == 31:
        water = ((x-px(371))/px(210))**2 + ((y-px(268))/px(119))**2 < 1
    elif district == 30:
        water = np.zeros_like(land)
    elif district == 19:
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
    if district in (19,28,29,30):
        # Mottled earth interspersed with paving stones on the less travelled paths.
        trail = loam(district,SIZE,district*31)
        soil[stone] = trail[stone]
        if district == 28:
            soil[stone & ((x-px(360))**2+(y-px(270))**2<px(40)**2)] = paving[stone & ((x-px(360))**2+(y-px(270))**2<px(40)**2)]
    else:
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
    if district == 29:
        bridge = ((y>px(235)) & (y<px(310)) & (x>px(315)) & (x<px(373))) | (
            (x>px(140)) & (x<px(172)) & (y>px(237)) & (y<px(312)))
    if bridge is not None:
        mask = bridge & land
        soil[mask] = layer("planks", district, rng)[mask]
        stone |= mask
    ground = wild_surface(district, plan, soil, land, stone, water, items)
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
    if district==31:
        return
    for _ in range(1750):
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
    # A copper ridge cap, three panes of lit glass, a fluted iron post.
    im=Image.new("RGBA",(20,56))
    d=ImageDraw.Draw(im)
    d.rectangle((7,20,12,53),fill="#485266",outline=INK)
    d.line((8,21,8,49),fill="#98abb2")
    for y,dx in ((48,4),(52,6),(22,5),(28,4)):
        d.rectangle((10-dx,y,9+dx,y+3),fill="#715146",outline=INK)
        d.line((11-dx,y+1,8+dx,y+1),fill="#dfac66")
    d.polygon([(1,8),(18,8),(16,22),(3,22)],fill=INK)
    for x1,x2,color in ((3,5,"#ffc25a"),(7,12,"#ffef9b"),(14,16,"#e29044")):
        d.rectangle((x1,10,x2,19),fill=color)
    d.rectangle((8,11,11,17),fill="#fffedf")
    d.polygon([(0,9),(0,7),(8,2),(11,2),(19,7),(19,9)],fill=INK)
    d.polygon([(3,7),(9,3),(10,3),(15,7)],fill="#965947")
    d.line((4,7,9,3),fill="#e9b576",width=2)
    d.rectangle((8,0,11,3),fill="#c08a51",outline=INK)
    return im.resize((w,h),Image.Resampling.NEAREST)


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
            bmp=home_sprite(px(w),px(h),style,district,item["door"])
        elif kind in ("rail","rope"):
            x,y,bmp=rail(item["anchors"],kind=="rope")
            pieces.append((None,x,y,bmp,item["foot"]))
            continue
        elif kind in ("ridge","crystal"):
            x,y,w,h=item["anchors"]
            bmp=outcrop(kind,district,px(w),px(h),int(x))
        elif kind in ("tree","post"):
            x,y,w,h=item["anchors"]
            bmp=tree_sprite(px(w),px(h),district,rng.randrange(5)) if kind=="tree" else post(px(w),px(h))
        elif district==3 and item.get("base")==228:
            x,y=364,228
            bmp=fountain(px(66),px(42))
        else:
            raise ValueError(f"Missing tiled prop for map {district}: {item}")
        pieces.append((y,px(x)-bmp.width//2,px(y)-bmp.height,bmp,None))
    for y,left,top,bmp,foot in border_props(district,cells,water):
        if any(abs(left+bmp.width/2-px(h['bounds'][0]))<px(h['bounds'][2]/2+12) and
               h['base']-h['bounds'][3]-10<y<h['base']+38 for h in items if 'home' in h):
            continue
        pieces.append((y,left,top,bmp,foot))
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
    pieces=list(grass_rows(district,layout))
    for base,left,top,bmp,foot in scenery:
        if foot is None:
            pieces.append((base,left,top,bmp))
            continue
        if bmp.width < 26 and bmp.height > 90:
            # A rail parallel to the line of sight has many floor depths at one x.
            for a in range(0,bmp.height,16):
                strip=bmp.crop((0,a,bmp.width,min(a+16,bmp.height)))
                pieces.append((min((top+a+29)/SCALE,max(p[1] for p in foot)),left,top+a,strip))
            continue
        depths=np.round(floor_depth((np.arange(bmp.width)+left+0.5)/SCALE,foot))
        edges=np.flatnonzero(np.diff(depths))+1
        for a,b in zip([0,*edges],[*edges,bmp.width]):
            strip=bmp.crop((a,0,b,bmp.height))
            if strip.getbbox():
                pieces.append((float(depths[a]),left+int(a),top,strip))
    # At equal foot depth the packed renderer draws taller props first.
    # Preserve the same overlap in the district map and the minimap.
    for base,left,top,bmp in sorted(pieces,key=lambda p:(p[0],-p[3].height)):
        ground.paste(bmp,(left,top),bmp)
    ground.save(target/"city/atlas"/f"{district}.png",compress_level=3)
    return ids,pieces
