"""Verify a packaged Mac build independently of the tile compiler."""
import json
from pathlib import Path
import unittest

from PIL import Image


ROOT = Path(__file__).resolve().parents[1]
GAME = ROOT / "build/宝可梦 重生 ZSZ 开发版.app/Contents/Game/Expedition"
TILE_ZONES = {"3", "16", "19", "28", "29", "30", "31"}


@unittest.skipUnless(GAME.is_dir(), "Run ./dev build first")
class SceneryTest(unittest.TestCase):
    def test_unfiltered_plates(self):
        for folder in ("atlas", "art"):
            for source in (ROOT / "expedition/city" / folder).glob("*.png"):
                if folder == "atlas" and source.stem in TILE_ZONES:
                    continue
                with self.subTest(plate=source.name):
                    packed = GAME / "city" / folder / source.name
                    self.assertTrue(source.read_bytes() == packed.read_bytes(), source.name)

    def test_floor_and_depth_layers_reconstruct_the_map(self):
        streets = GAME / "streets"
        index = json.loads((streets / "front/index.json").read_text())
        self.assertEqual(TILE_ZONES, {z for z, v in index.items() if "cells" in v})
        for z in sorted(TILE_ZONES):
            with self.subTest(zone=z):
                plan = index[z]
                cells = plan["cells"]
                self.assertEqual(len(cells), 48)
                self.assertEqual(plan["scale"], [3.2, 3.2])
                floor = Image.new("RGB", (72 * 32, 48 * 32))
                with Image.open(streets / "tiles" / (z + ".png")) as sheet:
                    cols = sheet.width // 32
                    self.assertEqual((sheet.width % 32, sheet.height % 32), (0, 0))
                    for j, row in enumerate(cells):
                        self.assertEqual(len(row), 72)
                        for i, tile in enumerate(row):
                            self.assertTrue(0 <= tile < cols * (sheet.height // 32))
                            x, y = tile % cols * 32, tile // cols * 32
                            floor.paste(sheet.crop((x, y, x+32, y+32)), (i*32, j*32))
                with Image.open(streets / "front" / (z + ".png")) as sheet:
                    self.assertTrue(plan["pieces"])
                    for _, a, b, x, y, w, h in sorted(plan["pieces"], key=lambda p: p[0]):
                        self.assertTrue(0 <= x < x+w <= sheet.width and 0 <= y < y+h <= sheet.height)
                        prop = sheet.crop((x, y, x+w, y+h))
                        floor.paste(prop, (a, b), prop)
                with Image.open(GAME / "city/atlas" / (z + ".png")) as overview:
                    self.assertTrue(floor.tobytes() == overview.tobytes(), z)


if __name__ == "__main__":
    unittest.main()
