"""Terrain, water, roads, caves and biomes for the sprite maker.

Lives here: grass and terrain tiles, water / pond shore / road auto-join
tiles, cave entrances, and the biome set (BIOMES, ground, liquid, shores,
obstacle rocks, decor) plus make_biomes which assembles them.
Shared palette, Canvas and helpers come from tools/sprites/core.py; the
entry point is tools/make_sprites.py (see tools/sprites/README.md).
"""
from __future__ import annotations

import hashlib
import io
import json
import random
import sys
from pathlib import Path

from PIL import Image
from .core import BAYER4, C, CLEAR, Canvas, DARKER, E, N, S, W, _blob, _flecks, _mottle, grit, rows_to


# --------------------------------------------------------------------------
# Terrain: 16 x 16 grass variants, tileable in any mix
# --------------------------------------------------------------------------
def grass_base(seed: int) -> Canvas:
    rnd = random.Random(seed)
    cv = Canvas(16, 16)
    # S3 quiet ground: softer mottle with a lighter dither, and the light and
    # dark marks as small 3-5 px clusters one ramp step nearer the base colour
    # (green4 / green2) instead of single bright flecks, so the grass stays the
    # quietest layer and units read on top of it. The same tile repeats all
    # over the map, so bright marks would line up into a lattice.
    _mottle(cv, seed, ("green2", "green3", "green4"), (0.10, 0.84, 0.06), dither=0.12,
            weights=(0.0, 0.35, 0.65))
    _blob(cv, rnd.uniform(2, 14), rnd.uniform(2, 14), 1.6, 1.2, "green4")
    _blob(cv, rnd.uniform(2, 14), rnd.uniform(2, 14), 1.8, 1.3, "green2")
    # Dusk C-gothic grit: a fine dither and a hairline in the turf
    grit(cv, seed + 13, "green3", share=0.22, cracks=1, dark="green2")
    return cv


def tuft(cv: Canvas, x, y):
    """Small grass tuft: light tips, dark root. Wraps across tile edges."""
    cv.px(x, y, "green4", True)
    cv.px(x - 1, y + 1, "green4", True)
    cv.px(x + 1, y + 1, "green5", True)
    cv.px(x, y + 1, "green2", True)
    cv.px(x - 1, y + 2, "green2", True)
    cv.px(x + 1, y + 2, "green2", True)


def make_terrain():
    files = []
    # 1: plain grass with two tufts
    cv = grass_base(11)
    tuft(cv, 4, 3)
    tuft(cv, 11, 10)
    files.append(cv.save("terrain/grass_1.png"))

    # 2: grass with tiny flowers
    cv = grass_base(22)
    tuft(cv, 12, 2)
    for (x, y, c) in ((3, 5, "white"), (9, 12, "gold2"), (13, 8, "white"), (5, 13, "gold3")):
        cv.px(x, y, c)
        cv.px(x, y + 1, "green1")
    files.append(cv.save("terrain/grass_2.png"))

    # 3: grass with a pebble
    cv = grass_base(33)
    tuft(cv, 3, 10)
    cv.rect(9, 5, 11, 6, "grey2")
    cv.px(9, 5, "grey3")
    cv.px(10, 5, "grey3")
    cv.hline(9, 11, 7, "green1")
    cv.px(12, 6, "green1")
    cv.px(4, 3, "grey2")
    files.append(cv.save("terrain/grass_3.png"))

    # 4: darker clover patch
    cv = grass_base(44)
    for (x, y) in ((5, 6), (7, 5), (6, 8), (8, 7), (10, 9), (4, 9)):
        cv.px(x, y, "green2")
        cv.px(x + 1, y, "green2")
        cv.px(x, y + 1, "green1")
    cv.px(7, 6, "green4")
    tuft(cv, 13, 12)
    files.append(cv.save("terrain/grass_4.png"))

    # 5: worn dirt patch (used sparingly for variety)
    cv = grass_base(55)
    for (x0, x1, y) in ((5, 9, 5), (4, 11, 6), (4, 11, 7), (5, 10, 8), (6, 9, 9)):
        cv.hline(x0, x1, y, "brown3")
    for (x, y) in ((6, 6), (9, 7), (7, 8)):
        cv.px(x, y, "brown2")
    cv.px(5, 6, "brown4")
    cv.px(7, 5, "brown4")
    cv.hline(6, 9, 10, "green2")
    files.append(cv.save("terrain/grass_5.png"))
    return files


# --------------------------------------------------------------------------
# Water, pond shore and road tiles (auto-joining by neighbour mask)
# Mask bits: N=1, E=2, S=4, W=8 (set = the same kind of tile is on that side)
# --------------------------------------------------------------------------
def make_water():
    """terrain/water_0.png and water_1.png: tileable water, ripples move on frame 1."""
    files = []
    for frame in (0, 1):
        cv = Canvas(16, 16)
        cv.rect(0, 0, 15, 15, "blue1")
        rnd = random.Random(77)
        for _ in range(10):
            x, y = rnd.randrange(16), rnd.randrange(16)
            cv.px(x, y, "blue0", True)
        for (x, y) in ((2, 3), (9, 6), (4, 11), (12, 13)):
            x += frame                      # ripples drift one pixel
            cv.px(x, y, "blue2", True)
            cv.px(x + 1, y, "blue2", True)
            cv.px(x + 2, y + 1, "blue2", True)
            cv.px(x - 1, y + 1, "blue0", True)
        cv.px((13 + frame * 2) % 16, 2, "white")   # glint
        files.append(cv.save(f"terrain/water_{frame}.png"))
    return files


def make_pond_shores():
    """buildings/pond_<mask>.png: shore overlay drawn on top of animated water.
    Sides with no pond neighbour get a mud bank; outer corners are rounded
    with grass so separate ponds look round and joined ponds merge."""
    files = []
    for mask in range(16):
        cv = Canvas(16, 16)
        sides = {N: [(x, 0) for x in range(16)], S: [(x, 15) for x in range(16)],
                 W: [(0, y) for y in range(16)], E: [(15, y) for y in range(16)]}
        inner = {N: [(x, 1) for x in range(1, 15)], S: [(x, 14) for x in range(1, 15)],
                 W: [(1, y) for y in range(1, 15)], E: [(14, y) for y in range(1, 15)]}
        for bit in (N, E, S, W):
            if not mask & bit:
                for (x, y) in sides[bit]:
                    cv.px(x, y, "brown2")
                for (x, y) in inner[bit]:
                    cv.px(x, y, "blue2")
        for (bx, by, cx, cy) in ((N, W, 0, 0), (N, E, 15, 0), (S, W, 0, 15), (S, E, 15, 15)):
            if not mask & bx and not mask & by:
                dx = 1 if cx == 0 else -1
                dy = 1 if cy == 0 else -1
                cv.px(cx, cy, "green3")
                cv.px(cx + dx, cy, "green2")
                cv.px(cx, cy + dy, "green2")
                cv.px(cx + dx, cy + dy, "brown2")
        files.append(cv.save(f"buildings/pond_{mask}.png"))
    return files


def make_roads():
    """buildings/road_<mask>.png: a 6 px dirt path joining to neighbouring roads."""
    files = []
    for mask in range(16):
        cv = Canvas(16, 16)
        fill = set()
        for y in range(5, 11):
            for x in range(5, 11):
                fill.add((x, y))
        if mask & N:
            fill |= {(x, y) for x in range(5, 11) for y in range(0, 5)}
        if mask & S:
            fill |= {(x, y) for x in range(5, 11) for y in range(11, 16)}
        if mask & W:
            fill |= {(x, y) for x in range(0, 5) for y in range(5, 11)}
        if mask & E:
            fill |= {(x, y) for x in range(11, 16) for y in range(5, 11)}
        for (x, y) in fill:
            edge = any(0 <= x + dx < 16 and 0 <= y + dy < 16 and (x + dx, y + dy) not in fill
                       for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)))
            if edge:
                c = "brown2"
            elif (x * 7 + y * 3) % 11 == 0:
                c = "brown4"
            elif (x * 5 + y * 9) % 23 == 0:
                c = "grey2"
            else:
                c = "brown3"
            cv.px(x, y, c)
        # soft grass shadow along the lower / right edges of the path
        src = cv.img.copy().load()
        for y in range(16):
            for x in range(16):
                if src[x, y][3] == 0 and ((x - 1 >= 0 and (x - 1, y) in fill) or (y - 1 >= 0 and (x, y - 1) in fill)):
                    cv.px(x, y, "green2")
        files.append(cv.save(f"buildings/road_{mask}.png"))
    return files


def make_caves():
    """buildings/cave.png and cave_cleared.png, 32 x 32 (2x2 tiles): Dusk
    C-gothic: the mossy rock mound keeps its silhouette, but the mouth is a
    pointed stone arch (ash blocks, a pointed cap stone, a little grit) with
    iron gate bars, flanked by two leaning grave markers. Cleared: the bars
    are broken stubs, rubble in the mouth and the gold flag."""
    files = []
    # Opening half-width by row from the point (y 15) to the spring (y 22);
    # the walls run straight down from there.
    point = [1, 2, 2, 3, 3, 4, 5, 6]
    for cleared in (False, True):
        rnd = random.Random(31)
        cv = Canvas(32, 32)
        inside = set()
        # rock mound (ellipse as before), with a fine checker dither in the stone
        for y in range(32):
            for x in range(32):
                if ((x - 15.5) / 15.0) ** 2 + ((y - 19.0) / 12.5) ** 2 <= 1.0 and y <= 30:
                    shade = (x - 15.5) / 15.0 + (y - 19.0) / 12.5
                    c = "grey3" if shade < -0.7 else "grey2" if shade < 0.5 else "grey1"
                    if rnd.random() < 0.05:
                        c = "grey0"
                    if (x + y) % 2 == 0 and rnd.random() < 0.28:
                        c = DARKER.get(c, c)
                    cv.px(x, y, c)
        # moss along the top of the mound
        for (x, y) in ((9, 8), (10, 8), (11, 7), (12, 7), (13, 7), (19, 8), (20, 8), (8, 9), (21, 9)):
            cv.px(x, y, "green3")
            cv.px(x, y + 1, "green2")
        # --- pointed stone arch -------------------------------------------------
        # the pointed cap stone above the mouth
        for (x, y, c) in ((15, 12, "ash2"), (16, 12, "ash1"), (14, 13, "ash2"), (15, 13, "ash2"),
                          (16, 13, "ash1"), (17, 13, "ash1"), (13, 14, "ash2"), (14, 14, "ash2"),
                          (15, 14, "ash1"), (16, 14, "ash1"), (17, 14, "ash0"), (18, 14, "ash0")):
            cv.px(x, y, c)
        for y in range(15, 31):
            hw = point[y - 15] if y <= 22 else 6
            ohw = min(hw + 2, 7 if y < 28 else 8)
            for x in range(16 - ohw, 16 + ohw):
                if abs(x - 15.5) <= hw:
                    inside.add((x, y))
                    cv.px(x, y, "outline")
                    continue
                # gothic stone blocks: ash body, lit top-left edge, dark mortar
                c = "ash1"
                if y % 3 == 0:
                    c = "grey0"
                elif (x + (y // 3) * 2) % 4 == 0:
                    c = "grey0"
                elif (x + y) % 2 == 0 and cv.get(x, y - 1) != CLEAR and y > 15:
                    c = "ash2" if (x < 16) else "ash0"
                cv.px(x, y, c)
        # the dark mouth: a shade deeper at the rim, red eyes inside
        for (x, y) in inside:
            if y >= 27 and abs(x - 15.5) > 4.5:
                cv.px(x, y, "shadow")
        if not cleared:
            cv.px(12, 22, "red3")
            cv.px(19, 22, "red3")
            # iron gate bars inside the arch
            for bx in (12, 15, 18):
                for y in range(15, 30):
                    if (bx, y) in inside:
                        cv.px(bx, y, "grey2" if y == 20 else "grey1")
            for x in range(11, 21):
                if (x, 24) in inside:
                    cv.px(x, 24, "cold1" if x % 2 == 0 else "grey1")
            for x in (12, 15, 18):
                cv.px(x, 20, "grey2")
        else:
            # broken bar stubs, rubble in the mouth, the gold flag
            for (x, y) in ((12, 28), (12, 29), (18, 28), (18, 29), (15, 29)):
                if (x, y) in inside:
                    cv.px(x, y, "grey1")
            for (x, y, c) in ((10, 28, "grey3"), (11, 27, "grey2"), (12, 28, "grey3"), (14, 27, "grey3"),
                              (15, 28, "grey2"), (17, 27, "grey3"), (18, 28, "grey2"), (20, 28, "grey3"),
                              (13, 29, "grey2"), (16, 29, "grey3"), (19, 29, "grey2"), (12, 26, "grey2"),
                              (16, 26, "grey3"), (19, 26, "grey2")):
                cv.px(x, y, c)
            cv.vline(22, 1, 10, "brown1")
            cv.rect(23, 1, 27, 4, "gold2")
            cv.hline(23, 27, 1, "gold3")
            cv.px(27, 4, CLEAR)
        # --- two leaning grave markers flanking the mouth -----------------------
        for (x0, lean, y0) in ((1, 1, 22), (25, -1, 23)):
            for i in range(8):
                y = y0 + i
                cx = x0 + (i // 3) * lean
                for k in range(3):
                    if i == 0 and k != 1:
                        continue
                    c = "ash2" if k == 0 else "ash1"
                    if i == 3 and k == 1:
                        c = "grey0"       # a crack across the slab
                    cv.px(cx + k, y, c)
        cv.outline()
        files.append(cv.save("buildings/cave_cleared.png" if cleared else "buildings/cave.png"))
    return files


# --------------------------------------------------------------------------
# Biomes (raids + biomes chat): ground, liquid + shores, obstacles and
# decorations for every biome except meadow (meadow keeps the original
# grass_N / water_N / pond_N files). terrain/<biome>/...:
#   ground_1..5.png (5 = rare), liquid_0/1.png, shore_<mask>.png (N1 E2 S4 W8),
#   rock_1/2.png (obstacle terrain), decor_1..3.png (drawn on some ground tiles)
# --------------------------------------------------------------------------
BIOMES = {
    # base, speckles [(chance, colour)], liquid (base, dark, light, glint),
    # shore (bank, inner), corner ground
    # Dusk C-ground S7: recoloured inside the Dusk palette, each biome on its
    # own ramp (forest / cold / ash / fog / red / brown), ready for the
    # per-biome look without touching the 12 biome grades in day_night.json.
    "forest":   dict(base="forest2", spk=[(0.10, "forest1"), (0.05, "forest3"), (0.02, "brown1")],
                     liquid=("blue1", "blue0", "blue2", "white"), shore=("brown1", "blue2")),
    "tundra":   dict(base="white", spk=[(0.10, "grey4"), (0.04, "blue2")],
                     liquid=("blue2", "grey3", "white", "white"), shore=("grey3", "grey4")),
    "desert":   dict(base="ash3", spk=[(0.10, "ash1"), (0.05, "ash2")],
                     liquid=("blue1", "blue0", "blue2", "white"), shore=("ash1", "ash2")),
    "swamp":    dict(base="forest1", spk=[(0.10, "forest0"), (0.05, "brown1"), (0.03, "forest2")],
                     liquid=("green0", "brown0", "green1", "purple"), shore=("brown0", "forest2")),
    "volcanic": dict(base="grey0", spk=[(0.10, "shadow"), (0.06, "grey1"), (0.015, "red1")],
                     liquid=("red2", "red1", "red3", "gold2"), shore=("outline", "red0")),
    "mountain": dict(base="grey2", spk=[(0.10, "cold2"), (0.06, "grey1"), (0.03, "green1")],
                     liquid=("blue0", "outline", "blue1", "blue2"), shore=("grey1", "blue1")),
    "coast":    dict(base="cold2", spk=[(0.08, "cold1"), (0.05, "fog0"), (0.02, "ash2")],
                     liquid=("blue1", "blue0", "blue2", "white"), shore=("cold1", "fog0")),
    "badlands": dict(base="red2", spk=[(0.10, "red1"), (0.05, "brown2"), (0.02, "red3")],
                     liquid=("brown2", "brown1", "brown3", "brown4"), shore=("red1", "brown3")),
    "autumn":   dict(base="brown3", spk=[(0.10, "brown2"), (0.05, "gold1"), (0.04, "red2")],
                     liquid=("blue1", "blue0", "blue2", "white"), shore=("brown2", "blue2")),
    "heath":    dict(base="forest2", spk=[(0.10, "purple"), (0.06, "forest1"), (0.03, "brown1")],
                     liquid=("blue0", "purple", "blue1", "blue2"), shore=("brown1", "forest1")),
    "saltflat": dict(base="ash3", spk=[(0.08, "fog2"), (0.05, "fog0")],
                     liquid=("blue2", "blue1", "white", "white"), shore=("fog0", "ash3")),
}


def _ground(biome: str, seed: int) -> Canvas:
    b = BIOMES[biome]
    rnd = random.Random(seed)
    cv = Canvas(16, 16)
    cv.rect(0, 0, 15, 15, b["base"])
    # Dusk C-ground S3 / W8: speckles come as small wrapped clusters of 3-6
    # pixels, not even per-pixel noise (the old chance was a share of single
    # pixels; n clusters of about 5 px cover the same ground in clumps).
    for chance, col in b["spk"]:
        n = max(1, int(round(chance * 40.0)))
        for _ in range(n):
            cx, cy = rnd.uniform(0, 15), rnd.uniform(0, 15)
            rx, ry = rnd.choice(((1.7, 1.2), (1.2, 1.7), (2.0, 1.1)))
            for dy in range(-2, 3):
                for dx in range(-2, 3):
                    if (dx / rx) ** 2 + (dy / ry) ** 2 <= 1.0:
                        cv.px(int(cx) + dx, int(cy) + dy, col, True)
    # Dusk C-gothic grit: fine dither and a crack instead of the flat base
    grit(cv, seed + 5, b["base"], share=0.26, cracks=1)
    return cv


def _put(cv: Canvas, pts, c, wrap=True):
    for (x, y) in pts:
        cv.px(x, y, c, wrap)


# Small hand-placed details per biome and ground variant (2, 3, 4, 5).
def _ground_detail(biome: str, v: int, cv: Canvas):
    if biome in ("forest", "autumn"):
        leaf = "brown2" if biome == "forest" else "red2"
        leaf2 = "brown3" if biome == "forest" else "gold2"
        if v == 2:
            _put(cv, [(3, 4), (4, 4), (10, 11), (11, 12), (12, 11)], leaf)
            _put(cv, [(4, 5), (11, 11)], leaf2)
        elif v == 3:
            _put(cv, [(7, 7), (8, 7), (7, 8)], "green1" if biome == "forest" else "green3")
            _put(cv, [(8, 8)], "green4" if biome == "forest" else "gold1")
        elif v == 4:
            _put(cv, [(2, 9), (3, 9), (12, 3), (13, 4)], leaf2)
        elif v == 5:
            cv.rect(5, 6, 10, 9, "brown2")
            _put(cv, [(6, 6), (9, 8), (7, 9)], "brown3")
            cv.hline(5, 10, 10, "green1" if biome == "forest" else "green3")
    elif biome == "tundra":
        if v == 2:
            _put(cv, [(4, 5), (5, 4), (11, 10), (12, 11)], "blue2")
        elif v == 3:
            cv.rect(9, 6, 11, 7, "grey3")
            _put(cv, [(9, 6), (10, 6)], "white")
            cv.hline(9, 11, 8, "grey4")
        elif v == 4:
            _put(cv, [(3, 11), (4, 10), (5, 11), (12, 4), (13, 3)], "green1")
        elif v == 5:
            for (x0, x1, y) in ((5, 10, 6), (4, 11, 7), (5, 10, 8)):
                cv.hline(x0, x1, y, "blue2")
            _put(cv, [(6, 7), (9, 7)], "white")
    elif biome in ("desert", "coast"):
        dark = "brown4"
        if v == 2:
            for x in range(2, 14):
                cv.px(x, 5 + (x // 3) % 2, dark)
        elif v == 3:
            _put(cv, [(4, 10), (5, 10), (11, 4)], "brown3")
            _put(cv, [(4, 9)], "brown5")
        elif v == 4:
            if biome == "coast":
                _put(cv, [(6, 8), (7, 8), (7, 7)], "white")
                _put(cv, [(8, 8)], "red3")
            else:
                for x in range(3, 13):
                    cv.px(x, 11 - (x // 4) % 2, dark)
        elif v == 5:
            for (x0, x1, y) in ((5, 10, 6), (4, 11, 7), (5, 10, 8)):
                cv.hline(x0, x1, y, "gold3" if biome == "desert" else "brown4")
    elif biome == "swamp":
        if v == 2:
            for (x0, x1, y) in ((4, 8, 6), (3, 9, 7), (4, 8, 8)):
                cv.hline(x0, x1, y, "green0")
            _put(cv, [(5, 7)], "brown0")
        elif v == 3:
            _put(cv, [(10, 4), (10, 5), (11, 3), (11, 4), (12, 5)], "green3")
        elif v == 4:
            _put(cv, [(3, 11), (4, 11), (12, 9)], "brown1")
        elif v == 5:
            cv.rect(5, 5, 10, 9, "brown1")
            _put(cv, [(6, 6), (8, 8)], "brown0")
            _put(cv, [(9, 6)], "purple")
    elif biome == "volcanic":
        if v == 2:
            _put(cv, [(3, 7), (4, 8), (5, 8), (6, 9), (7, 9)], "red1")
            _put(cv, [(5, 8)], "red2")
        elif v == 3:
            cv.rect(9, 5, 11, 6, "grey1")
            _put(cv, [(9, 5)], "grey2")
        elif v == 4:
            _put(cv, [(11, 11), (12, 10), (12, 12), (4, 3)], "grey1")
        elif v == 5:
            for (x0, x1, y) in ((6, 9, 6), (5, 10, 7), (6, 9, 8)):
                cv.hline(x0, x1, y, "red1")
            _put(cv, [(7, 7), (8, 7)], "gold2")
    elif biome == "mountain":
        if v == 2:
            cv.rect(4, 4, 6, 5, "grey3")
            cv.hline(4, 6, 6, "grey1")
        elif v == 3:
            _put(cv, [(10, 9), (11, 9), (10, 10), (11, 10), (12, 10)], "green2")
            _put(cv, [(11, 9)], "green3")
        elif v == 4:
            _put(cv, [(3, 12), (4, 11), (5, 12)], "grey1")
            _put(cv, [(12, 4)], "purple")
        elif v == 5:
            for x in range(3, 13):
                cv.px(x, 7 + (x % 3 == 0), "grey1")
    elif biome == "badlands":
        if v == 2:
            for x in range(2, 14):
                cv.px(x, 6, "red2")
        elif v == 3:
            cv.rect(9, 9, 11, 10, "brown3")
            _put(cv, [(9, 9)], "brown4")
        elif v == 4:
            _put(cv, [(4, 4), (5, 3), (5, 5), (6, 4)], "brown2")
        elif v == 5:
            for (x0, x1, y) in ((4, 11, 6), (3, 12, 7), (4, 11, 8)):
                cv.hline(x0, x1, y, "red2")
            cv.hline(5, 10, 7, "red1")
    elif biome == "heath":
        if v == 2:
            _put(cv, [(3, 5), (4, 4), (5, 5), (4, 5), (11, 11), (12, 10), (12, 11)], "purple")
        elif v == 3:
            _put(cv, [(9, 4), (10, 4), (10, 3)], "gold2")
            _put(cv, [(9, 5), (10, 5)], "green1")
        elif v == 4:
            cv.rect(6, 9, 7, 10, "grey2")
            _put(cv, [(6, 9)], "grey3")
        elif v == 5:
            cv.rect(5, 6, 10, 9, "brown2")
            _put(cv, [(6, 7), (9, 8)], "brown1")
    elif biome == "saltflat":
        if v in (2, 4):
            # cracked salt crust: a few joined lines
            pts = [(2, 5), (3, 5), (4, 6), (5, 6), (6, 6), (7, 5), (6, 7), (6, 8), (11, 10), (12, 10), (12, 11), (13, 12)]
            if v == 4:
                pts = [(x, (y + 6) % 16) for (x, y) in pts]
            _put(cv, pts, "grey3")
        elif v == 3:
            _put(cv, [(9, 9), (10, 8), (10, 9)], "white")
        elif v == 5:
            for (x0, x1, y) in ((5, 10, 6), (4, 11, 7), (5, 10, 8)):
                cv.hline(x0, x1, y, "grey3")
            cv.hline(6, 9, 7, "white")


# The played maps' biomes get the richer ground (soft clumps + strokes); the
# others keep the speckle ground above.
RICH_GROUND = ("tundra", "volcanic")


def _ripple(cv: Canvas, x: int, y: int, n: int, shade="grey4", crest="white"):
    """A wind ripple in snow: a shallow arc of shadow, its ends one pixel lower,
    with a lit crest above the middle. Wraps across tile edges."""
    for i in range(n):
        end = i == 0 or i == n - 1
        cv.px(x + i, y + (1 if end else 0), shade, True)
        if not end:
            cv.px(x + i, y - 1, crest, True)


def _crack(cv: Canvas, rnd: random.Random, x: int, y: int, n: int, dark="outline", lip="grey1"):
    """A crack in rock: a wandering dark line; light from the top-left catches
    its far (lower) lip now and then."""
    dx = rnd.choice((1, -1))
    for _ in range(n):
        cv.px(x, y, dark, True)
        if rnd.random() < 0.45:
            cv.px(x, y + 1, lip, True)
        r = rnd.random()
        if r < 0.55:
            x += dx
        elif r < 0.8:
            y += 1
        else:
            x += dx
            y += 1


def _rich_ground(biome: str, v: int) -> Canvas:
    seed = 1000 + v * 37 + len(biome)
    rnd = random.Random(seed + 1)
    cv = Canvas(16, 16)
    if biome == "tundra":
        # snow: soft grey hollows, wind ripples, now and then a cold blue shadow
        # tiles 1-4 are each a quarter of the land, so their marks stay small;
        # the bold ones are for the rare tile 5 and the decor overlays
        _mottle(cv, seed, ("grey3", "grey4", "white"), (0.02, 0.17, 0.81), weights=(0.1, 0.4, 0.5))
        for _ in range(2):
            _ripple(cv, rnd.randrange(16), rnd.randrange(16), rnd.randint(4, 6))
        _flecks(cv, rnd, 1, "blue2", on="grey4")
        grit(cv, seed + 3, "white", share=0.20, cracks=1, dark="grey4")   # C-gothic grit
        if v == 2:      # a glint of ice
            _put(cv, [(5, 9), (6, 9)], "blue2")
            _put(cv, [(5, 8)], "white")
            _put(cv, [(6, 10)], "grey4")
        elif v == 3:    # a pebble poking out, snow on its top
            _put(cv, [(10, 6)], "white")
            _put(cv, [(10, 7)], "grey2")
            _put(cv, [(11, 7)], "grey1")
            _put(cv, [(11, 8)], "grey4")
        elif v == 4:    # dry grass stalks through the snow
            for (x, y) in ((3, 10), (5, 10), (12, 4)):
                cv.px(x, y, "brown2")
                cv.px(x, y + 1, "green1")
                cv.px(x + 1, y + 2, "grey4")
        elif v == 5:    # a frozen pond (rare tile)
            for (x0, x1, y) in ((6, 9, 5), (4, 11, 6), (4, 11, 7), (5, 10, 8)):
                cv.hline(x0, x1, y, "blue2")
            _put(cv, [(6, 6), (7, 6), (5, 7), (9, 7)], "white")
            _put(cv, [(10, 8), (11, 7)], "blue1")
            cv.hline(5, 10, 9, "grey3")
    else:
        # volcanic basalt: dark and lighter patches, cracks with a lit lip,
        # a little pale ash
        _mottle(cv, seed, ("shadow", "grey0", "grey1"), (0.18, 0.67, 0.15), weights=(0.1, 0.4, 0.5))
        _crack(cv, rnd, rnd.randrange(16), rnd.randrange(16), rnd.randint(5, 7))
        _flecks(cv, rnd, 2, "grey2", on="grey1")
        if v == 2:      # a crack with one ember deep inside
            path = [(4, 7), (5, 7), (6, 8), (7, 8), (8, 9)]
            for (x, y) in path:
                cv.px(x, y, "outline")
            _put(cv, [(6, 8)], "red1")
            _put(cv, [(7, 9)], "grey1")
        elif v == 3:    # a loose basalt chunk
            cv.hline(10, 11, 6, "grey1")
            _put(cv, [(10, 6)], "grey2")
            cv.hline(10, 12, 7, "outline")
        elif v == 4:    # a thin ash drift
            cv.hline(3, 6, 11, "grey1")
            cv.hline(4, 7, 12, "grey1")
            _put(cv, [(4, 11)], "grey2")
        elif v == 5:    # a small lava vent (rare tile)
            for (x0, x1, y) in ((6, 9, 5), (5, 10, 6), (5, 10, 7), (6, 9, 8)):
                cv.hline(x0, x1, y, "outline")
            cv.hline(7, 8, 6, "red2")
            cv.hline(6, 9, 7, "red1")
            _put(cv, [(7, 6)], "gold2")
            _put(cv, [(8, 7)], "red3")
            cv.hline(6, 9, 9, "shadow")
    return cv


def make_biome_ground(biome: str):
    files = []
    for v in range(1, 6):
        if biome in RICH_GROUND:
            cv = _rich_ground(biome, v)
        else:
            cv = _ground(biome, 1000 + v * 37 + len(biome))
            if v > 1:
                _ground_detail(biome, v, cv)
        files.append(cv.save(f"terrain/{biome}/ground_{v}.png"))
    return files


def make_biome_liquid(biome: str):
    base, dark, light, glint = BIOMES[biome]["liquid"]
    files = []
    for frame in (0, 1):
        cv = Canvas(16, 16)
        cv.rect(0, 0, 15, 15, base)
        rnd = random.Random(500 + len(biome))
        for _ in range(12):
            cv.px(rnd.randrange(16), rnd.randrange(16), dark, True)
        if biome == "tundra":
            # ice: still cracks, the glint moves
            _put(cv, [(2, 4), (3, 5), (4, 5), (5, 6), (9, 10), (10, 10), (11, 11), (12, 12), (6, 13)], "white")
            _put(cv, [(3, 4), (10, 11)], "grey3")
            cv.px((11 + frame * 3) % 16, 3, glint)
        elif biome == "volcanic":
            # lava: bright crust lines that drift, a bubble that pops
            for (x, y) in ((2, 3), (9, 6), (4, 11), (12, 13)):
                x += frame
                _put(cv, [(x, y), (x + 1, y), (x + 2, y + 1)], light)
                cv.px(x - 1, y + 1, dark, True)
            cv.px(7, 9, glint if frame == 0 else light)
            cv.px(13, 4, light if frame == 0 else glint)
        else:
            for (x, y) in ((2, 3), (9, 6), (4, 11), (12, 13)):
                x += frame
                _put(cv, [(x, y), (x + 1, y), (x + 2, y + 1)], light)
                cv.px(x - 1, y + 1, dark, True)
            cv.px((13 + frame * 2) % 16, 2, glint)
        files.append(cv.save(f"terrain/{biome}/liquid_{frame}.png"))
    return files


def make_biome_shores(biome: str):
    bank, inner_c = BIOMES[biome]["shore"]
    ground = BIOMES[biome]["base"]
    spk = BIOMES[biome]["spk"][0][1]
    files = []
    for mask in range(16):
        cv = Canvas(16, 16)
        sides = {N: [(x, 0) for x in range(16)], S: [(x, 15) for x in range(16)],
                 W: [(0, y) for y in range(16)], E: [(15, y) for y in range(16)]}
        inner = {N: [(x, 1) for x in range(1, 15)], S: [(x, 14) for x in range(1, 15)],
                 W: [(1, y) for y in range(1, 15)], E: [(14, y) for y in range(1, 15)]}
        for bit in (N, E, S, W):
            if not mask & bit:
                _put(cv, sides[bit], bank, False)
                _put(cv, inner[bit], inner_c, False)
        for (bx, by, cx, cy) in ((N, W, 0, 0), (N, E, 15, 0), (S, W, 0, 15), (S, E, 15, 15)):
            if not mask & bx and not mask & by:
                dx = 1 if cx == 0 else -1
                dy = 1 if cy == 0 else -1
                cv.px(cx, cy, ground)
                cv.px(cx + dx, cy, spk)
                cv.px(cx, cy + dy, spk)
                cv.px(cx + dx, cy + dy, bank)
        files.append(cv.save(f"terrain/{biome}/shore_{mask}.png"))
    return files


def _obstacle(biome: str, v: int) -> Canvas:
    """A 16x16 tile of impassable obstacle that tiles side by side (fills the
    whole tile, so a block of them reads as one cliff / thicket / dune)."""
    cv = _ground(biome, 2000 + v)
    rnd = random.Random(3000 + v * 7 + len(biome))
    if biome in ("forest", "autumn", "swamp"):
        # tree canopy clumps filling the tile
        dark, mid, light = {"forest": ("green0", "green1", "green3"),
                            "autumn": ("red1", "red2", "gold2"),
                            "swamp": ("brown0", "green0", "green2")}[biome]
        cv.rect(0, 0, 15, 15, dark)
        layouts = {1: ((4, 4), (12, 3), (8, 9), (3, 12), (13, 12)),
                   2: ((3, 3), (11, 5), (6, 11), (13, 13), (0, 8)),
                   3: ((7, 4), (13, 9), (2, 6), (8, 12), (4, 14))}
        for (cx, cy) in layouts[min(v, 3)]:
            _blob(cv, cx, cy, 4.2, 3.6, mid)
            _blob(cv, cx - 1, cy - 1, 2.2, 1.8, light)
            cv.px(cx + 1, cy + 2, dark)
        if biome == "swamp":
            for _ in range(4):
                cv.px(rnd.randrange(16), rnd.randrange(16), "purple")
    elif biome in ("desert", "coast", "saltflat"):
        # dunes / salt banks / sea rocks: rounded humps
        hi, mid, lo = {"desert": ("brown5", "brown4", "brown3"),
                       "coast": ("grey3", "grey2", "grey1"),
                       "saltflat": ("white", "grey4", "grey3")}[biome]
        cv.rect(0, 0, 15, 15, mid)
        for y in range(16):
            for x in range(16):
                wave = (x + y * 2 + v * 5) % 9
                if wave == 0:
                    cv.px(x, y, lo)
                elif wave == 1:
                    cv.px(x, y, hi)
        if biome == "coast":
            for x in range(16):
                if (x + v) % 5 == 0:
                    cv.px(x, 15, "blue0")
    elif biome == "tundra":
        cv.rect(0, 0, 15, 15, "grey4")
        for y in range(16):
            for x in range(16):
                if (x * 3 + y + v * 4) % 11 == 0:
                    cv.px(x, y, "blue2")
                elif (x + y * 5 + v) % 13 == 0:
                    cv.px(x, y, "white")
        cv.hline(0, 15, 15, "grey3")
    else:
        # rock: volcanic basalt, mountain cliff, badlands mesa, heath stone
        hi, mid, lo, dk = {"volcanic": ("grey1", "grey0", "shadow", "outline"),
                           "mountain": ("grey4", "grey3", "grey2", "grey1"),
                           "badlands": ("red3", "red2", "red1", "red0"),
                           "heath": ("grey3", "grey2", "grey1", "grey0")}[biome]
        cv.rect(0, 0, 15, 15, mid)
        # layered strata / blocks
        for y in range(16):
            if (y + v * 2) % 5 == 0:
                cv.hline(0, 15, y, lo)
            elif (y + v * 2) % 5 == 1:
                cv.hline(0, 15, y, hi)
        for _ in range(6):
            x, y = rnd.randrange(16), rnd.randrange(16)
            cv.px(x, y, dk)
            cv.px(x + 1, y, lo)
        if biome == "volcanic":
            for _ in range(2):
                cv.px(rnd.randrange(16), rnd.randrange(16), "red2")
    return cv


def _cell_map(seed: int, n: int) -> list:
    """Tileable cells on 16 x 16 (nearest of `n` random points, distances
    wrapped): id[y][x] says which cell a pixel is in."""
    rnd = random.Random(seed)
    pts = [(rnd.uniform(0, 16), rnd.uniform(0, 16)) for _ in range(n)]
    ids = [[0] * 16 for _ in range(16)]
    for y in range(16):
        for x in range(16):
            best = None
            for i, (px, py) in enumerate(pts):
                dx = abs(x + 0.5 - px)
                dy = abs(y + 0.5 - py)
                d = min(dx, 16 - dx) ** 2 + min(dy, 16 - dy) ** 2
                if best is None or d < best[0]:
                    best = (d, i)
            ids[y][x] = best[1]
    return ids


def _bevel_cells(cv: Canvas, ids: list, border, light, body, dark, alt=None):
    """Draw cells as raised blocks lit from the top-left: a border line, a lit
    inner edge on the top and left, a shaded one on the bottom and right.
    `alt` (optional) is a second body colour for every other cell."""
    def at(x, y):
        return ids[y % 16][x % 16]
    for y in range(16):
        for x in range(16):
            i = at(x, y)
            if at(x + 1, y) != i or at(x, y + 1) != i:
                c = border
            elif at(x - 1, y) != i or at(x, y - 1) != i:
                c = light
            elif at(x + 2, y) != i or at(x, y + 2) != i:
                c = dark
            else:
                c = alt if (alt and i % 2) else body
            cv.px(x, y, c)


def _rich_obstacle(biome: str, v: int) -> Canvas:
    """Cliff tiles for the played maps. rock_1, rock_2 and rock_3 (S4: three
    rock shapes per biome) share one cell layout (so any mix of them joins
    without a seam) and differ only inside."""
    cv = Canvas(16, 16)
    ids = _cell_map(4000 + len(biome), 5)
    if biome == "volcanic":
        # columnar basalt seen from above
        if v == 3:      # a lighter run of columns with one glowing seam
            _bevel_cells(cv, ids, "outline", "grey2", "grey0", "shadow", alt="grey1")
            for (x, y) in ((3, 10), (4, 11), (11, 3), (12, 4)):
                if cv.get(x, y) == C["outline"]:
                    cv.px(x, y, "red1")
            cv.px(4, 11, "red2")
            cv.px(12, 12, "grey2")
        elif v == 2:    # heat glowing up one joint, and a fleck of ash
            _bevel_cells(cv, ids, "outline", "grey2", "grey1", "shadow", alt="grey0")
            for (x, y) in ((6, 6), (7, 7), (8, 7), (9, 8)):
                if cv.get(x, y) == C["outline"]:
                    cv.px(x, y, "red1")
            cv.px(7, 7, "red2")
            cv.px(11, 4, "grey2")
        else:           # plain dark basalt
            _bevel_cells(cv, ids, "outline", "grey2", "grey1", "shadow")
            cv.px(5, 10, "grey2")
            cv.px(9, 4, "grey0")
    else:
        # frost-covered rock: grey blocks, snow on their lit tops, ice in joints
        if v == 3:      # a darker, snow-dusted face with a blue crack
            _bevel_cells(cv, ids, "grey1", "white", "grey2", "grey1", alt="grey3")
            for (x, y) in ((7, 6), (8, 7), (9, 7), (10, 8)):
                if cv.get(x, y) in (C["grey2"], C["grey3"]):
                    cv.px(x, y, "blue2")
            cv.px(3, 4, "white")
            cv.px(13, 12, "white")
        elif v == 2:    # snow-bright blocks with blue joints
            _bevel_cells(cv, ids, "grey1", "white", "grey3", "grey2", alt="grey4")
            for (x, y) in ((4, 9), (5, 9), (10, 3)):
                if cv.get(x, y) == C["grey1"]:
                    cv.px(x, y, "blue2")
            cv.px(9, 11, "white")
        else:           # plain grey blocks
            _bevel_cells(cv, ids, "grey1", "white", "grey4", "grey3")
            cv.px(6, 4, "blue2")
            cv.px(11, 10, "grey2")
    return cv


def make_biome_rocks(biome: str):
    # S4: three rock shapes per biome (rock_1..3), picked by the tile hash at draw time.
    if biome in RICH_GROUND:
        return [_rich_obstacle(biome, v).save(f"terrain/{biome}/rock_{v}.png") for v in (1, 2, 3)]
    return [_obstacle(biome, v).save(f"terrain/{biome}/rock_{v}.png") for v in (1, 2, 3)]


DECOR = {
    # three 16x16 transparent decorations per biome: rows + key
    "forest":   [(["..r..", ".rwr.", "rrrrr", "..b.."], {"r": "red2", "w": "white", "b": "brown4"}),
                 (["g...g", ".g.g.", "..g..", ".ggg."], {"g": "green3"}),
                 (["bbbbbb", "Bbbbbb"], {"b": "brown3", "B": "brown1"})],
    "tundra":   [(["..g..", ".g.g.", "g.g.g"], {"g": "green1"}),
                 ([".ww.", "wggw", "gggg"], {"w": "white", "g": "grey3"}),
                 (["b.b", ".b.", "b.b"], {"b": "brown1"})],
    "desert":   [((".g.", ".gg", "gg.", ".g.", ".g."), {"g": "green3"}),
                 (["w.w", "www", ".w."], {"w": "grey4"}),
                 (["bb.", ".bb"], {"b": "brown3"})],
    "swamp":    [(["g.g.g", "g.g.g", ".ggg."], {"g": "green3"}),
                 ([".p.", "pwp", ".b."], {"p": "purple", "w": "white", "b": "brown2"}),
                 ([".gg.", "gggg", ".gg."], {"g": "green4"})],
    "volcanic": [(["r..", ".rr", "..r"], {"r": "red2"}),
                 ([".g.", "ggg"], {"g": "grey1"}),
                 (["b.b", ".b.", ".b."], {"b": "outline"})],
    "mountain": [([".p.", "pgp", ".g."], {"p": "purple", "g": "green3"}),
                 ([".gg", "ggg"], {"g": "grey3"}),
                 (["gg.", "ggg"], {"g": "green2"})],
    "coast":    [(["w.w", ".w."], {"w": "white"}),
                 (["bbbb.", ".bbbb"], {"b": "brown3"}),
                 (["g.g", "ggg"], {"g": "green1"})],
    "badlands": [(["b.b.b", ".bbb.", "..b.."], {"b": "brown2"}),
                 ([".g.", "ggg"], {"g": "brown3"}),
                 (["w.w", "www"], {"w": "grey4"})],
    "autumn":   [((".rg", "grr", ".g."), {"r": "red3", "g": "gold2"}),
                 ((".gg.", "goog", ".gg."), {"g": "green3", "o": "gold1"}),
                 (["..r..", ".rwr.", "..b.."], {"r": "red2", "w": "white", "b": "brown4"})],
    "heath":    [(["p.p.p", ".ppp.", "..g.."], {"p": "purple", "g": "green1"}),
                 ((".y.", "yyy", ".g."), {"y": "gold2", "g": "green1"}),
                 ([".g.", "ggg"], {"g": "grey2"})],
    "saltflat": [((".w.", "www"), {"w": "white"}),
                 (["g..g", ".gg."], {"g": "grey3"}),
                 (["w.w", ".w."], {"w": "grey3"})],
}


def make_biome_decor(biome: str):
    files = []
    for i, (rows, key) in enumerate(DECOR[biome], start=1):
        cv = Canvas(16, 16)
        h = len(rows)
        w = len(rows[0])
        ox = 8 - w // 2 + (i - 2) * 2
        oy = 9 - h // 2
        rows_to(cv, list(rows), {**key, ".": None}, ox, oy)
        files.append(cv.save(f"terrain/{biome}/decor_{i}.png"))
    # Dusk C-ground W8 / gloom props: decor_4 stones, decor_5 moss, decor_6 mushrooms
    g = GLOOM[biome]
    files.append(_decor_stone(g).save(f"terrain/{biome}/decor_4.png"))
    files.append(_decor_moss(g).save(f"terrain/{biome}/decor_5.png"))
    files.append(_decor_mushrooms(g).save(f"terrain/{biome}/decor_6.png"))
    return files


# --------------------------------------------------------------------------
# Dusk C-ground: gloom props, seam dither bands (W4 / W5), hollow fog, bones
# --------------------------------------------------------------------------
# Per-biome colours (Dusk palette names): stone (lit, shade), moss (body, tip),
# mushroom (cap, cap light, stem).
GLOOM = {
    "forest":   dict(stone=("grey2", "grey1"), moss=("forest2", "forest3"), cap=("fog1", "white", "ash2")),
    "tundra":   dict(stone=("grey3", "grey2"), moss=("forest1", "forest2"), cap=("cold3", "fog1", "grey4")),
    "desert":   dict(stone=("ash2", "ash1"), moss=("brown3", "brown4"), cap=("ash3", "white", "ash1")),
    "swamp":    dict(stone=("grey1", "grey0"), moss=("green2", "green3"), cap=("purple", "carpet2", "ash1")),
    "volcanic": dict(stone=("grey1", "grey0"), moss=("forest0", "forest1"), cap=("ash2", "ash3", "ash0")),
    "mountain": dict(stone=("grey2", "grey1"), moss=("cold1", "forest1"), cap=("fog1", "white", "grey3")),
    "coast":    dict(stone=("cold2", "cold1"), moss=("forest2", "forest3"), cap=("fog1", "white", "ash2")),
    "badlands": dict(stone=("red1", "red0"), moss=("brown2", "brown3"), cap=("ash2", "ash3", "brown1")),
    "autumn":   dict(stone=("grey2", "grey1"), moss=("forest1", "green2"), cap=("brown4", "gold3", "brown2")),
    "heath":    dict(stone=("grey2", "grey1"), moss=("forest2", "forest3"), cap=("purple", "carpet2", "grey3")),
    "saltflat": dict(stone=("grey3", "grey2"), moss=("brown3", "brown4"), cap=("fog2", "white", "ash2")),
    "meadow":   dict(stone=("grey2", "grey1"), moss=("forest2", "green3"), cap=("ash2", "ash3", "fog1")),
}

# Dither band colours: rock (light, dark), water bank (bank, shade), hollow fog (pale, dim).
BANDS = {
    "forest":   dict(rock=("forest1", "forest0"), bank=("brown1", "brown0"), fog=("fog1", "fog0")),
    "tundra":   dict(rock=("grey3", "grey2"), bank=("grey3", "grey2"), fog=("white", "grey4")),
    "desert":   dict(rock=("ash2", "ash1"), bank=("ash1", "ash0"), fog=("fog1", "fog0")),
    "swamp":    dict(rock=("forest1", "forest0"), bank=("brown0", "outline"), fog=("fog0", "green3")),
    "volcanic": dict(rock=("grey1", "shadow"), bank=("outline", "grey0"), fog=("grey2", "grey1")),
    "mountain": dict(rock=("grey2", "grey1"), bank=("grey1", "grey0"), fog=("fog1", "fog0")),
    "coast":    dict(rock=("cold2", "cold1"), bank=("cold1", "cold0"), fog=("fog1", "fog0")),
    "badlands": dict(rock=("red2", "red1"), bank=("red1", "red0"), fog=("fog1", "fog0")),
    "autumn":   dict(rock=("brown2", "brown1"), bank=("brown2", "brown1"), fog=("fog1", "fog0")),
    "heath":    dict(rock=("grey2", "grey1"), bank=("brown1", "brown0"), fog=("fog1", "fog0")),
    "saltflat": dict(rock=("fog0", "grey3"), bank=("fog0", "grey3"), fog=("fog2", "fog1")),
    "meadow":   dict(rock=("grey2", "grey1"), bank=("brown2", "brown1"), fog=("fog1", "fog0")),
}


def _decor_stone(g: dict) -> Canvas:
    """A small rounded stone with a shadow pixel beneath and a second pebble."""
    lit, shade = g["stone"]
    cv = Canvas(16, 16)
    _blob(cv, 7.0, 8.0, 3.0, 2.1, lit)
    _blob(cv, 8.2, 8.8, 1.9, 1.2, shade)
    cv.px(5, 7, lit)
    _blob(cv, 12.0, 11.0, 1.4, 1.0, shade)
    cv.px(11, 11, lit)
    return cv


def _decor_moss(g: dict) -> Canvas:
    """A low moss patch: a soft flat bed with a tip cluster and a stray fleck."""
    body, tip = g["moss"]
    cv = Canvas(16, 16)
    _blob(cv, 7.0, 8.5, 3.8, 1.7, body)
    _blob(cv, 10.5, 9.5, 1.8, 1.0, body)
    for (x, y) in ((5, 7), (7, 7), (8, 8), (6, 8), (11, 9)):
        cv.px(x, y, tip)
    return cv


def _decor_mushrooms(g: dict) -> Canvas:
    """Two pale gloom mushrooms (one tall, one small) with dark stems."""
    cap, lit, stem = g["cap"]
    cv = Canvas(16, 16)
    rows_to(cv, [".lcl.", "ccccc", "..s..", "..s.."], {"c": cap, "l": lit, "s": stem, ".": None}, 4, 4)
    rows_to(cv, ["lc.", "ccc", ".s."], {"c": cap, "l": lit, "s": stem, ".": None}, 10, 8)
    return cv


def _side_cells(bit: int, depth: int):
    """The 16 pixels of one tile edge, `depth` pixels in."""
    if bit == N:
        return [(x, depth) for x in range(16)]
    if bit == S:
        return [(x, 15 - depth) for x in range(16)]
    if bit == W:
        return [(depth, y) for y in range(16)]
    return [(15 - depth, y) for y in range(16)]


def _band(mask: int, cols, densities) -> Canvas:
    """Dusk C-ground W5 / W4: a 2-3 px Bayer-dithered band along every side in
    `mask` (N1 E2 S4 W8): `densities[0]` % of the pixels on the edge row in
    `cols[1]` (the dark seam tone), then falling shares in `cols[0]`."""
    cv = Canvas(16, 16)
    for bit in (N, E, S, W):
        if not mask & bit:
            continue
        for d, pct in enumerate(densities):
            col = cols[1] if d == 0 else cols[0]
            for (x, y) in _side_cells(bit, d):
                if BAYER4[y % 4][x % 4] * 100.0 / 15.0 < pct:
                    cv.px(x, y, col)
    return cv


def _hollow(seed: int, band: dict) -> Canvas:
    """Gloom fog lying in a hollow: a low static bank of ordered-dither fog
    (palette pixels, no alpha), denser in the middle and thinning at the rim."""
    pale, dim = band["fog"]
    rnd = random.Random(seed)
    cv = Canvas(16, 16)
    cx, cy = 7.5 + rnd.uniform(-1.0, 1.0), 8.5 + rnd.uniform(-1.0, 1.0)
    rx, ry = 6.2, 3.2
    for y in range(16):
        for x in range(16):
            d = ((x - cx) / rx) ** 2 + ((y - cy) / ry) ** 2
            if d > 1.0:
                continue
            dens = 0.55 * (1.0 - d) + 0.08
            if BAYER4[y % 4][x % 4] / 15.0 < dens:
                cv.px(x, y, pale if d < 0.5 else dim)
    return cv


def _bones(kind: int) -> Canvas:
    """Ash-land bones half buried: 1 = a rib cage rising out of the ash, 2 = a long
    bone beside a buried skull. Bone in ash3 / ash2, shade in ash1, ash over them."""
    bone, shade, buried = "ash3", "ash1", "grey0"
    cv = Canvas(16, 16)
    if kind == 1:
        for i, x0 in enumerate((4, 6, 9, 11)):
            h = 4 + (i % 2)
            for k in range(h):
                bend = k // 2 if 1 <= i <= 2 else 0
                cv.px(x0 - bend, 11 - k, bone if k < h - 1 else shade)
                cv.px(x0 - bend + 1, 11 - k, shade)
        for (x, y) in ((3, 12), (4, 12), (5, 12), (6, 12), (7, 12), (8, 12), (9, 12), (10, 12),
                       (11, 12), (12, 12), (5, 13), (7, 13), (10, 13)):
            cv.px(x, y, buried)
    else:
        for i in range(7):
            cv.px(3 + i, 10 - i // 2, bone)
            cv.px(3 + i, 11 - i // 2, shade)
        _blob(cv, 11.5, 6.5, 2.4, 2.0, bone)
        cv.px(11, 6, shade)
        cv.px(12, 7, shade)
        cv.px(13, 8, shade)
        for (x, y) in ((5, 12), (6, 12), (7, 11), (10, 8), (12, 8)):
            cv.px(x, y, buried)
    return cv


def make_biome_edges(biome: str):
    """Saves the seam dither bands (dither_<rock mask>, seam_<water mask> for
    masks 1..14), the hollow fog (hollow_1/2) and, on volcanic, the bones."""
    files = []
    band = BANDS[biome]
    for mask in range(1, 15):
        files.append(_band(mask, band["rock"], (75, 50, 25)).save(f"terrain/{biome}/dither_{mask}.png"))
        files.append(_band(mask, band["bank"], (50, 25, 12)).save(f"terrain/{biome}/seam_{mask}.png"))
    for k in (1, 2):
        files.append(_hollow(700 + k * 13 + len(biome), band).save(f"terrain/{biome}/hollow_{k}.png"))
    if biome == "volcanic":
        for k in (1, 2):
            files.append(_bones(k).save(f"terrain/volcanic/bones_{k}.png"))
    return files


def make_meadow_extras():
    """Dusk C-ground: the meadow (terrain/ root) gets the same scatter decor
    (decor_1..6), water seam bands (seam_1..14) and hollow fog (hollow_1/2).
    Its rock dither bands are terrain/mountain/dither_* (meadow's rocks are the
    mountain rock set, see terrain_view.gd)."""
    files = []
    g = GLOOM["meadow"]
    band = BANDS["meadow"]
    cv = Canvas(16, 16)
    rows_to(cv, ["..l...", ".l.d..", "l.l.l.", ".ldl.."], {"l": "green3", "d": "green2", ".": None}, 5, 6)
    files.append(cv.save("terrain/decor_1.png"))   # grass tuft
    cv = Canvas(16, 16)
    rows_to(cv, [".l.l.", "ldldl", ".l.l."], {"l": "green3", "d": "green2", ".": None}, 5, 7)
    files.append(cv.save("terrain/decor_2.png"))   # clover knot
    cv = Canvas(16, 16)
    rows_to(cv, ["bb.", ".bb", "..b"], {"b": "brown3", ".": None}, 7, 8)
    cv.px(8, 9, "brown2")
    files.append(cv.save("terrain/decor_3.png"))   # dry leaf
    files.append(_decor_stone(g).save("terrain/decor_4.png"))
    files.append(_decor_moss(g).save("terrain/decor_5.png"))
    files.append(_decor_mushrooms(g).save("terrain/decor_6.png"))
    for mask in range(1, 15):
        files.append(_band(mask, band["bank"], (50, 25, 12)).save(f"terrain/seam_{mask}.png"))
    for k in (1, 2):
        files.append(_hollow(700 + k * 13 + 6, band).save(f"terrain/hollow_{k}.png"))
    return files


def make_biomes():
    files = []
    for b in BIOMES:
        files += make_biome_ground(b)
        files += make_biome_liquid(b)
        files += make_biome_shores(b)
        files += make_biome_rocks(b)
        files += make_biome_decor(b)
        files += make_biome_edges(b)
    files += make_meadow_extras()
    return files
