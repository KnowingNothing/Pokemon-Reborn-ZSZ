"""Bake animation backgrounds at the painting's original resolution, before cutting foregrounds."""

import hashlib
import os
import shutil
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter

ROOT = Path(__file__).resolve().parents[2]
LUMA = np.array([0.24, 0.62, 0.14], dtype=np.float32)


def colour_wash(rgb, coverage, radius, tolerance):
    """Average within colour regions. Strong colour edges and transparent cutouts stop the brush."""
    size = rgb.shape[:2]
    pad = np.pad(rgb, ((radius, radius), (radius, radius), (0, 0)), mode="edge")
    alpha = np.pad(coverage, radius, mode="edge")
    accum = rgb.copy()
    mass = np.ones(size, dtype=np.float32)
    for dy, dx in (
        (-1, 0),
        (0, -1),
        (0, 1),
        (1, 0),
        (-1, -1),
        (-1, 1),
        (1, -1),
        (1, 1),
    ):
        y, x = radius + dy * radius, radius + dx * radius
        other = pad[y : y + size[0], x : x + size[1]]
        diff = other - rgb
        distance = np.sum(diff * diff * LUMA, axis=2)
        weight = np.maximum(0, 1 - distance / (tolerance * tolerance)) ** 2
        weight *= alpha[y : y + size[0], x : x + size[1]] * (0.70 if dx and dy else 1.0)
        accum += other * weight[:, :, None]
        mass += weight
    return accum / mass[:, :, None]


def paint(image):
    alpha = image.convert("RGBA").getchannel("A") if "A" in image.getbands() else None
    # The coarse pass unifies cobbles, bark and reflections into larger colour shapes.
    # A small amount of the original line drawing survives at the final resolution.
    rgb = image.convert("RGB")
    w, h = rgb.size
    sw = min(w, max(320, round(w * 0.63)))
    size = (sw, max(1, round(h * sw / w)))
    low = (image.convert("RGBA") if alpha else rgb).resize(
        size, Image.Resampling.LANCZOS
    )
    fine = np.asarray(rgb, dtype=np.float32)
    coverage = (
        np.asarray(low.getchannel("A"), dtype=np.float32) / 255
        if alpha
        else np.ones((size[1], size[0]), np.float32)
    )
    clean = np.asarray(
        low.convert("RGB").filter(ImageFilter.MedianFilter(3)), dtype=np.float32
    )
    for radius, tolerance in ((1, 48), (3, 44), (5, 37), (2, 39)):
        clean = colour_wash(clean, coverage, radius, tolerance)
    base = Image.fromarray(np.uint8(np.clip(clean, 0, 255))).resize(
        (w, h), Image.Resampling.BICUBIC
    )
    base = np.asarray(base, dtype=np.float32)
    line_colour = np.asarray(
        rgb.filter(ImageFilter.GaussianBlur(0.62)), dtype=np.float32
    )
    residual = line_colour - base
    edge = np.minimum(1, np.abs(residual @ LUMA) / 31)
    base = base + residual * (0.23 + 0.64 * edge[:, :, None])
    tone = base @ LUMA
    # Keep a small family of soft-edged values per material; darken only the
    # shadow side of large, persistent edges, not every speck of paint.
    lum = Image.fromarray(np.uint8(tone.clip(0, 255)))
    nearby = np.asarray(lum.filter(ImageFilter.GaussianBlur(3.5)), dtype=np.float32)
    ink = np.minimum(33, np.maximum(0, nearby - tone - 3) * 1.14)
    band = -2.65 * np.sin((tone - 7) * (2 * np.pi / 22))
    value = 8 + tone * 0.96 + band - ink
    shade = np.maximum(0, 1 - tone / 148)
    light = np.maximum(0, (tone - 112) / 143)
    colour = value[:, :, None] + (base - tone[:, :, None]) * 0.99
    colour += shade[:, :, None] * np.array([-2, 1, 8], np.float32) + light[
        :, :, None
    ] * np.array([4, 2, -3], np.float32)
    colour += np.clip(fine - line_colour, -55, 55) * 0.12
    if alpha:
        # Silhouette colours of thin leaves, spokes and other alpha edges survive downsampling.
        mix = (1 - np.asarray(alpha, dtype=np.float32) / 255) * 0.85
        colour = colour * (1 - mix[:, :, None]) + fine * mix[:, :, None]
    out = Image.fromarray(np.uint8(np.clip(colour, 0, 255)))
    if alpha:
        out.putalpha(alpha)
    return out


def stage(target):
    cache = ROOT / "build" / "scenery-paint"
    cache.mkdir(exist_ok=True, parents=True)
    version = Path(__file__).read_bytes()
    paths = list((target / "city/atlas").glob("*.png"))
    paths += [
        target / p
        for p in (
            "art/grove.png",
            "art/vista.png",
            "city/art/cityprop.png",
            "city/art/citybuild.png",
            "city/art/cityvista.png",
            "city/art/arrival.png",
            "city/art/furnishings.png",
            "city/art/interiors.png",
            "city/art/workrooms.png",
            "city/art/coastal-rooms.png",
        )
    ]

    def bake(path):
        entry = cache / (
            hashlib.sha256(version + path.read_bytes()).hexdigest() + ".png"
        )
        if not entry.exists():
            with tempfile.NamedTemporaryFile(
                dir=cache, suffix=".png", delete=False
            ) as f:
                tmp = Path(f.name)
            try:
                with Image.open(path) as im:
                    result = paint(im)
                    if path.parent.name == "atlas" and path.stem.isdecimal():
                        # The camera zooms into part of this painting on Retina displays.
                        # Reconstruct the contour once before both ground and cutouts sample it.
                        result = result.resize(
                            (im.width * 3 // 2, im.height * 3 // 2),
                            Image.Resampling.LANCZOS,
                        )
                        result = result.filter(
                            ImageFilter.UnsharpMask(
                                radius=1.35, percent=105, threshold=3
                            )
                        )
                    result.save(tmp, compress_level=3)
                os.replace(tmp, entry)
            finally:
                tmp.unlink(missing_ok=True)
        shutil.copyfile(entry, path)

    with ThreadPoolExecutor(max_workers=2) as pool:
        list(pool.map(bake, paths))


if __name__ == "__main__":
    stage(Path(sys.argv[1]))
