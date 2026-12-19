"""Trees and map objects for the sprite maker.

Lives here: tree sprites (make_trees) and the object sprites rock / crate /
barrel / door (OBJECTS, make_objects). Biome obstacle rocks and decor live
with the biomes in tools/sprites/ground.py.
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
from .core import CLEAR, Canvas, _blob, finish
from .fx import flash_of


# --------------------------------------------------------------------------
# Map objects (raids + biomes chat): objects/<type>_0.png (whole),
# objects/<type>_1.png (cracked, under half HP), objects/<type>_w.png (hit
# flash). 16x16, transparent, drawn on top of the ground of any biome.
# --------------------------------------------------------------------------
def _obj_rock(cracked: bool) -> Canvas:
    cv = Canvas(16, 16)
    _blob(cv, 7.5, 9.0, 6.0, 4.6, "grey2")
    _blob(cv, 6.5, 7.8, 4.2, 3.0, "grey3")
    _blob(cv, 5.5, 6.8, 1.8, 1.2, "grey4")
    for (x, y) in ((11, 11), (12, 10), (10, 12), (3, 11), (4, 12)):
        cv.px(x, y, "grey1")
    if cracked:
        for (x, y) in ((7, 5), (7, 6), (8, 7), (8, 8), (7, 9), (9, 9), (10, 10), (6, 10), (5, 11)):
            cv.px(x, y, "outline")
    cv.outline()
    return cv


def _obj_crate(cracked: bool) -> Canvas:
    cv = Canvas(16, 16)
    cv.rect(2, 3, 13, 14, "brown3")
    for y in (6, 10):
        cv.hline(3, 12, y, "brown2")
    cv.rect(2, 3, 13, 3, "brown4")
    cv.vline(2, 3, 14, "brown2")
    cv.vline(13, 3, 14, "brown1")
    cv.hline(2, 13, 14, "brown1")
    for i in range(10):   # diagonal brace
        cv.px(3 + i, 13 - i, "brown1")
        cv.px(4 + i, 13 - i, "brown2")
    if cracked:
        for (x, y) in ((6, 4), (7, 5), (7, 6), (6, 7), (10, 9), (11, 10), (10, 11), (11, 12)):
            cv.px(x, y, "outline")
        cv.px(12, 3, CLEAR)
        cv.px(13, 4, CLEAR)
    cv.outline()
    return cv


def _obj_barrel(cracked: bool) -> Canvas:
    cv = Canvas(16, 16)
    for y in range(3, 15):
        bulge = 1 if 5 <= y <= 12 else 0
        cv.hline(4 - bulge, 11 + bulge, y, "brown2")
        cv.px(5 - bulge, y, "brown3")
        cv.px(6 - bulge, y, "brown4")
        cv.px(10 + bulge, y, "brown1")
    cv.rect(5, 2, 10, 3, "brown3")
    cv.hline(6, 9, 2, "brown4")
    for y in (5, 11):
        cv.hline(3, 12, y, "grey1")
        cv.px(4, y, "grey3")
    if cracked:
        for (x, y) in ((8, 4), (8, 5), (7, 6), (8, 7), (9, 8), (8, 9), (6, 12), (5, 13)):
            cv.px(x, y, "outline")
    cv.outline()
    return cv


def _obj_door(cracked: bool) -> Canvas:
    cv = Canvas(16, 16)
    cv.rect(0, 0, 15, 15, "grey1")          # stone frame filling the gap
    cv.rect(0, 0, 15, 1, "grey2")
    cv.rect(2, 2, 13, 15, "brown2")
    for x in (5, 8, 11):
        cv.vline(x, 2, 15, "brown1")
    cv.vline(3, 2, 15, "brown3")
    for y in (5, 11):
        cv.hline(2, 13, y, "grey2")
        cv.px(3, y, "grey4")
    cv.px(11, 8, "gold2")
    cv.px(11, 9, "gold0")
    if cracked:
        for (x, y) in ((6, 3), (7, 4), (7, 5), (6, 6), (7, 7), (9, 9), (10, 10), (9, 12), (10, 13)):
            cv.px(x, y, "outline")
    return cv


OBJECTS = {"rock": _obj_rock, "crate": _obj_crate, "barrel": _obj_barrel, "door": _obj_door}


def make_objects():
    files = []
    for name, fn in OBJECTS.items():
        whole = fn(False)
        files.append(whole.save(f"objects/{name}_0.png"))
        files.append(fn(True).save(f"objects/{name}_1.png"))
        files.append(flash_of(16, 16, whole.get).save(f"objects/{name}_w.png"))
    return files


# --------------------------------------------------------------------------
# Trees (trees.gd): grown tree, young tree, sapling + hit-flash copies
# --------------------------------------------------------------------------
def make_trees():
    """objects/tree_standing.png (grown), tree_young.png, tree_sapling.png
    (16 x 16) + white hit-flash copies, drawn here because scripts/trees.gd
    used to paint hard-coded off-palette rects. A chunky round-canopy tree and
    its two younger stages, each inset from the tile edge so the outline and
    shadow stay inside. The old stump art stays for older saves' look and for
    nothing in the code (a felled tree now vanishes), so it is still drawn."""
    files = []
    # --- standing: round canopy over a short trunk ---------------------------
    cv = Canvas(16, 16)
    cx, cy, rx, ry = 7.5, 6.0, 6.4, 5.2
    for y in range(0, 16):
        for x in range(0, 16):
            u, v = (x - cx) / rx, (y - cy) / ry
            d = u * u + v * v
            if d > 1.0:
                continue
            light = (u + v) * 0.5 + d * 0.4      # light from the top-left
            c = "green4" if light < -0.45 else "green3" if light < -0.05 else \
                "green2" if light < 0.45 else "green1"
            if d > 0.78:
                c = "green1"                     # darker rim separates it from grass
            cv.px(x, y, c)
    # a few leaf clusters that still read at 3x
    for (lx, ly) in ((3, 4), (4, 3), (8, 3), (9, 4), (5, 7)):
        cv.px(lx, ly, "green5")
    for (lx, ly) in ((4, 4), (9, 3), (6, 6)):
        cv.px(lx, ly, "green4")
    # trunk below the canopy, with roots
    cv.rect(7, 10, 8, 13, "brown2")
    cv.vline(7, 10, 13, "brown3")
    cv.vline(8, 10, 13, "brown1")
    cv.px(6, 13, "brown2")
    cv.px(9, 13, "brown1")
    finish(cv)
    files.append(cv.save("objects/tree_standing.png"))
    files.append(flash_of(16, 16, cv.get).save("objects/tree_standing_w.png"))
    # --- young: the same tree at roughly half the canopy, a shorter trunk -----
    yg = Canvas(16, 16)
    cx, cy, rx, ry = 7.5, 8.0, 4.4, 3.6
    for y in range(0, 16):
        for x in range(0, 16):
            u, v = (x - cx) / rx, (y - cy) / ry
            d = u * u + v * v
            if d > 1.0:
                continue
            light = (u + v) * 0.5 + d * 0.4
            c = "green4" if light < -0.45 else "green3" if light < -0.05 else \
                "green2" if light < 0.45 else "green1"
            if d > 0.78:
                c = "green1"
            yg.px(x, y, c)
    for (lx, ly) in ((6, 6), (8, 6), (7, 8)):
        yg.px(lx, ly, "green5")
    yg.rect(7, 11, 8, 13, "brown2")
    yg.vline(7, 11, 13, "brown3")
    yg.vline(8, 11, 13, "brown1")
    yg.px(6, 13, "brown2")
    yg.px(9, 13, "brown1")
    finish(yg)
    files.append(yg.save("objects/tree_young.png"))
    files.append(flash_of(16, 16, yg.get).save("objects/tree_young_w.png"))
    # --- sapling: a two-leaf sprout on a thin stem ---------------------------
    sp = Canvas(16, 16)
    sp.rect(7, 10, 8, 13, "brown2")              # stem
    sp.vline(7, 10, 13, "brown3")
    sp.px(7, 9, "green3")                        # two small leaves
    sp.rect(5, 8, 7, 9, "green3")
    sp.px(5, 8, "green2")
    sp.px(6, 8, "green4")
    sp.rect(8, 7, 10, 8, "green3")
    sp.px(9, 7, "green4")
    sp.px(10, 8, "green2")
    sp.px(8, 9, "green5")
    finish(sp)
    files.append(sp.save("objects/tree_sapling.png"))
    files.append(flash_of(16, 16, sp.get).save("objects/tree_sapling_w.png"))
    # --- stump: a sawn trunk whose pale end-grain reads as a cut tree --------
    st = Canvas(16, 16)
    # bark body (a short, slightly tapering trunk)
    st.rect(4, 11, 11, 13, "brown2")
    st.vline(4, 11, 13, "brown3")
    st.vline(11, 11, 13, "brown1")
    for bx in (6, 9):                            # bark grooves
        st.vline(bx, 11, 13, "brown1")
    st.px(7, 12, "brown3")
    st.px(3, 13, "brown1")                       # root flares
    st.px(12, 13, "brown1")
    # oval sawn face, lighter than the bark, with rings
    for y in range(7, 13):
        for x in range(3, 13):
            u, v = (x - 7.5) / 4.3, (y - 9.6) / 2.2
            d = u * u + v * v
            if d > 1.0:
                continue
            light = (u + v) * 0.5 + d * 0.5
            st.px(x, y, "brown5" if light < -0.35 else "brown4" if light < 0.35 else "brown3")
    st.px(7, 9, "brown2")                        # pith
    st.px(8, 9, "brown3")
    st.px(6, 8, "brown2")
    finish(st)
    files.append(st.save("objects/tree_stump.png"))
    files.append(flash_of(16, 16, st.get).save("objects/tree_stump_w.png"))
    # --- Dusk C-ground S4: gloom trees in the same 16 x 16 tile ---------------
    tw = _tree_twisted()
    files.append(tw.save("objects/tree_twisted.png"))
    files.append(flash_of(16, 16, tw.get).save("objects/tree_twisted_w.png"))
    ba = _tree_bare()
    files.append(ba.save("objects/tree_bare.png"))
    files.append(flash_of(16, 16, ba.get).save("objects/tree_bare_w.png"))
    ps = _tree_pine_snow()
    files.append(ps.save("objects/tree_pine_snow.png"))
    files.append(flash_of(16, 16, ps.get).save("objects/tree_pine_snow_w.png"))
    return files


def _tree_twisted() -> Canvas:
    """Dusk C-ground S4: a gnarled leaning tree: crooked trunk, a dead branch
    poking out and a thin, broken dark canopy (twisted gloom tree)."""
    cv = Canvas(16, 16)
    for (cx, cy, rx, ry) in ((5.0, 4.6, 3.2, 2.5), (10.6, 4.0, 3.0, 2.3), (8.0, 6.4, 2.4, 1.8)):
        _blob(cv, cx, cy, rx, ry, "green2")
    for (cx, cy, rx, ry) in ((5.6, 5.4, 1.8, 1.3), (8.2, 6.9, 1.5, 1.0), (11.0, 4.6, 1.6, 1.1)):
        _blob(cv, cx, cy, rx, ry, "green1")
    for (x, y) in ((4, 4), (5, 3), (9, 3), (10, 3), (7, 5)):
        cv.px(x, y, "green3")
    # crooked trunk bending left and a dead branch poking out right
    for (x, y) in ((8, 13), (8, 12), (7, 11), (7, 10), (8, 9), (8, 8), (7, 7)):
        cv.px(x, y, "brown2")
    for (x, y) in ((9, 12), (8, 11), (9, 8), (10, 9), (11, 8), (12, 8), (13, 7)):
        cv.px(x, y, "brown1")
    for (x, y) in ((7, 12), (7, 8), (11, 9)):
        cv.px(x, y, "brown3")
    cv.px(6, 13, "brown2")
    cv.px(9, 13, "brown1")
    finish(cv)
    return cv


def _tree_bare() -> Canvas:
    """Dusk C-ground S4: a bare, twisted tree: no leaves, three crooked limbs
    stepping up and out from a leaning trunk, twig tips."""
    cv = Canvas(16, 16)
    for y in range(9, 14):
        cv.px(7, y, "brown2")
        cv.px(8, y, "brown1")
    cv.px(7, 10, "brown3")
    cv.px(6, 13, "brown2")
    cv.px(9, 13, "brown1")
    limbs = [
        [(7, 8), (6, 7), (6, 6), (5, 5), (4, 4), (4, 3), (3, 2)],
        [(8, 8), (8, 7), (9, 6), (10, 5), (11, 4), (12, 3), (12, 2)],
        [(7, 8), (7, 7), (7, 6), (8, 5), (8, 4), (9, 3), (9, 2)],
    ]
    for limb in limbs:
        for (i, (x, y)) in enumerate(limb):
            cv.px(x, y, "brown2" if i % 2 == 0 else "brown3")
    for (x, y) in ((2, 3), (5, 3), (5, 4), (11, 3), (13, 2), (10, 2), (10, 4)):
        cv.px(x, y, "brown2")
    for (x, y) in ((6, 5), (9, 5), (8, 6), (7, 7)):
        cv.px(x, y, "brown1")
    finish(cv)
    return cv


def _tree_pine_snow() -> Canvas:
    """Dusk C-ground: a snow-heavy pine for Glacier Teeth: a dark tiered pine
    with a deep white cap on every tier and blue shadows under the snow."""
    cv = Canvas(16, 16)
    cv.rect(7, 10, 8, 13, "brown2")
    cv.vline(7, 10, 13, "brown3")
    cv.vline(8, 10, 13, "brown1")
    cv.px(6, 13, "brown2")
    cv.px(9, 13, "brown1")
    # half-width of the pine by row (y = 1..10): narrow tip, three tiers widening down
    hw = [0, 1, 1, 1, 2, 2, 2, 3, 4, 5]
    tops = (1, 4, 7)
    for y in range(1, 11):
        w = hw[y - 1]
        for x in range(7 - w, 9 + w):
            c = "forest2" if x <= 7 else "forest1"
            if y in tops:
                c = "white"
            elif y in (2, 5, 8):
                c = "grey4" if (x + y) % 3 != 0 else "blue2"
            elif (x + y) % 5 == 0 and y < 8:
                c = "forest3"
            cv.px(x, y, c)
    finish(cv)
    return cv
