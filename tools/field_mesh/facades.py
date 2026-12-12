"""Pack painted foreground silhouettes; sort sloping rails at their local contact with the floor."""

import json
import math
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter
from tilemaps import bake_tiles, SCALE


def roof_contour(polygon, art):
    # Follow high-contrast roof edges near the authored ridge. Limit slope between
    # neighbouring samples so a lit window or a cobblestone cannot pull it off the roof.
    edge = np.asarray(art.convert("L"), dtype=np.float32)
    gy = np.abs(np.gradient(edge, axis=0))
    height, width = gy.shape
    top = polygon[:9]
    xs = np.arange(math.ceil(top[0][0]), math.floor(top[-1][0]) + 1, 2)
    if len(xs) < 4:
        return polygon
    ridge = np.interp(xs, [x for x, _ in top], [y for _, y in top])
    reach = min(
        17,
        max(3, round((max(v for _, v in polygon) - min(v for _, v in polygon)) * 0.10)),
    )
    delta = np.arange(-reach, reach + 1)
    indices = np.arange(len(delta))
    cost = np.abs(delta) * 1.2
    parents = []
    for x, seed in zip(xs, ridge):
        ys = (round(seed) + delta).clip(0, height - 1)
        step = cost[:, None] + np.abs(indices[:, None] - indices) * 3.2
        back = np.argmin(step, axis=0)
        parents.append(back)
        cost = (
            step[back, indices]
            + np.abs(delta) * 0.65
            - np.minimum(36, gy[ys, int(np.clip(x, 0, width - 1))])
        )
    idx = int(np.argmin(cost))
    out = []
    for x, seed, back in reversed(list(zip(xs, ridge, parents))):
        out.append((x, round(seed) + delta[idx]))
        idx = back[idx]
    return list(reversed(out)) + polygon[9:]


def floor_depth(x, foot):
    points = np.array(foot)
    x = np.clip(x, min(points[:, 0]) + 0.00001, max(points[:, 0]) - 0.00001)
    front = np.full(x.shape, -np.inf)
    for (a, b), (u, v) in zip(foot, foot[1:] + foot[:1]):
        if u == a:
            continue
        inside = (x >= min(a, u)) & (x <= max(a, u))
        front = np.maximum(
            front, np.where(inside, b + (v - b) * (x - a) / (u - a), -np.inf)
        )
    return front


def fit_matte(art, mask, radius):
    """Within a narrow band, let continuous paint edges finish the drawn contour."""
    alpha = np.asarray(mask, dtype=np.float32) / 255
    rgb = np.asarray(art, dtype=np.float32)
    core = np.asarray(mask.filter(ImageFilter.MinFilter(2 * radius + 1))) > 176
    air = np.asarray(mask.filter(ImageFilter.MaxFilter(2 * radius + 1))) < 78
    # Keep a seed on thin iron bars and in the gaps between them even when
    # erosion removes their entire width. All fully interior pixels stay put.
    near = np.where(core, 0, np.where(alpha > 0.60, 2.5 * radius, 1e4)).astype(
        np.float32
    )
    far = np.where(air, 0, np.where(alpha < 0.40, 2.5 * radius, 1e4)).astype(np.float32)
    links = [(np.s_[1:, :], np.s_[:-1, :]), (np.s_[:, 1:], np.s_[:, :-1])]
    costs = [
        1 + np.minimum(12, np.abs(rgb[a] - rgb[b]).mean(axis=2) * 0.19)
        for a, b in links
    ]
    for _ in range(radius * 2 + 2):
        n, f = near.copy(), far.copy()
        for (a, b), cost in zip(links, costs):
            for dest, src in ((a, b), (b, a)):
                np.minimum(n[dest], near[src] + cost, out=n[dest])
                np.minimum(f[dest], far[src] + cost, out=f[dest])
        near, far = n, f
    fitted = np.clip(0.5 + (far - near) * 0.35 + (alpha - 0.5) * 0.35, 0, 1)
    return Image.fromarray(np.uint8(np.rint(fitted * 255)))


def fragments(art, item, doors):
    kx, ky = art.width / 720, art.height / 480
    pts = [(x * kx, y * ky) for shape in item["ink"] for x, y in shape]
    radius = max(2, round(kx * (1.25 if "home" in item else 0.85)))
    margin = max(radius + 2, 20 if "home" in item else 0)
    x0 = max(0, math.floor(min(x for x, _ in pts)) - margin)
    y0 = max(0, math.floor(min(y for _, y in pts)) - margin)
    x1 = min(art.width, math.ceil(max(x for x, _ in pts)) + margin)
    y1 = min(art.height, math.ceil(max(y for _, y in pts)) + margin)
    if x1 <= x0 or y1 <= y0:
        return
    base = art.crop((x0, y0, x1, y1))
    mask = Image.new("L", (base.width * 2, base.height * 2))
    brush = ImageDraw.Draw(mask)
    for shape in item["ink"]:
        poly = [(x * kx - x0, y * ky - y0) for x, y in shape]
        if "home" in item:
            poly = roof_contour(poly, base)
        brush.polygon([(x * 2, y * 2) for x, y in poly], fill=255)
    mask = fit_matte(base, mask.resize(base.size, Image.Resampling.LANCZOS), radius)
    if "base" in item:
        # A joined row of shopfronts may have one older shared silhouette as
        # well as a separate front wall per address. Let the selected wall
        # own its doorway; keep genuinely nearer rails and planters intact.
        openings = ImageDraw.Draw(mask)
        for owner, (left, top, right, sill) in doors:
            if owner == item.get("home") or not 0 <= item["base"] - sill <= 9:
                continue
            openings.rectangle(
                (
                    math.floor((left - 1) * kx - x0),
                    math.floor((top - 2) * ky - y0),
                    math.ceil((right + 1) * kx - x0),
                    math.ceil((sill + 1) * ky - y0),
                ),
                fill=0,
            )
    if "base" in item:
        depths = np.full(base.width, item["base"])
    else:
        depths = floor_depth((np.arange(base.width) + x0 + 0.5) / kx, item["foot"])
    # At most one design pixel of depth error along a diagonal railing.
    bins = np.rint(depths / 2).astype(int) if "base" not in item else depths
    for index in np.unique(bins):
        strip = mask.copy()
        if "base" not in item:
            strip = ImageChops.multiply(
                mask,
                Image.fromarray(np.uint8((bins == index) * 255)[None, :]).resize(
                    mask.size, Image.Resampling.NEAREST
                ),
            )
        box = strip.getbbox()
        if box:
            patch = base.crop(box)
            patch.putalpha(strip.crop(box))
            yield (
                float(index if "base" in item else 2 * index),
                x0 + box[0],
                y0 + box[1],
                patch,
            )


def bake(target):
    front = target / "streets/front"
    front.mkdir(exist_ok=True, parents=True)
    plan = json.loads((target / "streets/city.json").read_text())
    source = plan["foreground"]
    index = {}
    for zone, items in source.items():
        if zone in plan["tilemaps"]:
            grid, pieces = bake_tiles(target, int(zone), plan["tilemaps"][zone], items, floor_depth)
            index[zone] = {"scale": [SCALE, SCALE], "cells": grid}
            if zone == "31":
                index[zone]["lights"] = [
                    [x, y, (0xAC8BFF, 0x689BFF, 0xFF70C9, 0x56F7E0)[int(x)%4]]
                    for x, y, *_ in (i["anchors"] for i in items if i.get("kind") == "crystal")
                ]
        else:
            with Image.open(target / "city/atlas" / f"{zone}.png") as raw:
                art = raw.convert("RGB")
            fixture = target / "city/art" / f"fixture-{zone}.png"
            if fixture.exists():
                with Image.open(fixture) as overlay:
                    details = overlay.resize(art.size, Image.Resampling.NEAREST)
                    art.paste(details, mask=details.getchannel("A"))
            doors = [(item["home"], item["door"]) for item in items if "home" in item]
            pieces = [p for item in items for p in fragments(art, item, doors)]
            index[zone] = {"scale": [art.width / 720, art.height / 480]}
        if not pieces:
            continue
        # Pack one texture per area. Tile origins stay registered to the original map.
        width = max(1024, max(p.width + 2 for _, _, _, p in pieces))
        x = y = row = 0
        entries = []
        packed = {}
        for depth, left, top, patch in sorted(pieces, key=lambda a: -a[3].height):
            w, h = patch.size
            if id(patch) in packed:
                entries.append((depth, left, top, *packed[id(patch)], patch))
                continue
            if x + w + 1 > width:
                x = 0
                y += row + 2
                row = 0
            entries.append((depth, left, top, x, y, patch))
            packed[id(patch)] = (x, y)
            row = max(row, h)
            x += w + 2
        sheet = Image.new("RGBA", (width, y + row + 1))
        rows = []
        for depth, left, top, x, y, patch in entries:
            sheet.paste(patch, (x, y))
            w, h = patch.size
            rows.append([depth, left, top, x, y, w, h])
        sheet.save(front / f"{zone}.png", compress_level=3)
        index[zone]["pieces"] = rows
    (front / "index.json").write_text(json.dumps(index, separators=(",", ":")))


if __name__ == "__main__":
    bake(Path(sys.argv[1]))
