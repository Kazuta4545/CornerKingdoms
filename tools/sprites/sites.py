"""Building sites (under construction) for the sprite maker.

Lives here: the scaffold poles / planks / braces / ladder / slabs and the
dirt pad helpers, and make_sites (buildings/site_*.png) drawn by the game
from the ground up.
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
from .core import Canvas


# --------------------------------------------------------------------------
# Building sites built in chunks (2026-12-14). grid_view.gd draws a site from
# the ground up: the foundation (site_<id>_base.png, else a dirt pad), a faint
# outline of the finished building, this scaffold in every 8 x 8 block not yet
# laid, and the laid blocks. Planks sit on the 8 px block lines, so each block
# still to come shows one level of the scaffold.
# --------------------------------------------------------------------------
def _pole(cv: Canvas, x, y0, y1):
    """A 2 px timber pole, lit on the left, shaded on the right."""
    cv.vline(x, y0, y1, "brown3")
    cv.vline(x + 1, y0, y1, "brown1")


def _plank(cv: Canvas, x0, x1, y):
    """A 1 px plank (lit) with its shadow under it; y = the shadow row."""
    cv.hline(x0, x1, y - 1, "brown4")
    cv.hline(x0, x1, y, "brown1")


def _brace(cv: Canvas, x0, y0, x1, y1):
    n = max(abs(x1 - x0), abs(y1 - y0))
    for i in range(n + 1):
        cv.px(round(x0 + (x1 - x0) * i / n), round(y0 + (y1 - y0) * i / n), "brown2")


def _ladder(cv: Canvas, x, y0, y1):
    cv.vline(x, y0, y1, "brown3")
    cv.vline(x + 3, y0, y1, "brown3")
    for y in range(y0 + 1, y1 + 1, 3):
        cv.hline(x + 1, x + 2, y, "brown4")


def _scaffold(w, h, poles, ladder=None, braces=True):
    cv = Canvas(w, h)
    for bx in range(0, w, 8):
        for by in range(0, h, 8):
            if braces and (bx // 8 + by // 8) % 2 == 0:
                _brace(cv, bx + 1, by + 6, bx + 6, by + 1)
    for y in range(7, h, 8):
        _plank(cv, 1, w - 2, y)
    for x in poles:
        _pole(cv, x, 0, h - 1)
    if ladder is not None:
        _ladder(cv, ladder, 2, h - 2)
    return cv   # no outline: it stays light, so the building's outline shows through


def _slab(cv: Canvas, x0, y0, x1, y1, face, lit, dark):
    """A stone slab: face, lit top and left edge, dark bottom and right edge."""
    cv.rect(x0, y0, x1, y1, face)
    cv.hline(x0, x1, y0, lit)
    cv.vline(x0, y0, y1, lit)
    cv.hline(x0, x1, y1, dark)
    cv.vline(x1, y0, y1, dark)


def _dirt(cv: Canvas, seed: int):
    cv.rect(0, 0, cv.w - 1, cv.h - 1, "brown2")
    rnd = random.Random(seed)
    for _ in range(cv.w * cv.h // 12):
        cv.px(rnd.randrange(cv.w), rnd.randrange(cv.h), rnd.choice(["brown1", "brown3"]))


def make_sites():
    files = []
    # The scaffold of each size, for every site without its own.
    files.append(_scaffold(16, 16, [1, 13], braces=False).save("buildings/site_scaffold_1x1.png"))
    files.append(_scaffold(32, 32, [2, 28]).save("buildings/site_scaffold_2x2.png"))
    files.append(_scaffold(48, 48, [2, 22, 44]).save("buildings/site_scaffold_3x3.png"))

    # Market: a plank floor on four corner stones; the scaffold has a ladder.
    cv = Canvas(32, 32)
    _dirt(cv, 301)
    for y in range(6, 30, 3):
        cv.hline(3, 28, y, "brown3")
        cv.hline(3, 28, y + 1, "brown4")
        cv.hline(3, 28, y + 2, "brown1")
    for x, y in ((1, 4), (26, 4), (1, 26), (26, 26)):
        _slab(cv, x, y, x + 4, y + 4, "grey2", "grey3", "grey0")
    cv.outline()
    files.append(cv.save("buildings/site_market_base.png"))
    files.append(_scaffold(32, 32, [2, 15, 28], ladder=8).save("buildings/site_market_scaffold.png"))

    # Barracks: a ring of grey foundation stones round packed earth, stakes at
    # the corners; the scaffold is a heavy braced frame.
    cv = Canvas(32, 32)
    _dirt(cv, 302)
    for x in range(1, 31, 6):
        _slab(cv, x, 3, min(x + 5, 30), 6, "grey1", "grey2", "grey0")
        _slab(cv, x, 26, min(x + 5, 30), 29, "grey1", "grey2", "grey0")
    for y in range(7, 26, 6):
        _slab(cv, 1, y, 4, min(y + 5, 25), "grey1", "grey2", "grey0")
        _slab(cv, 27, y, 30, min(y + 5, 25), "grey1", "grey2", "grey0")
    for x, y in ((6, 9), (24, 9), (6, 22), (24, 22)):
        cv.vline(x, y - 3, y, "brown3")
        cv.px(x, y - 3, "brown4")
    cv.outline()
    files.append(cv.save("buildings/site_barracks_base.png"))
    sc = _scaffold(32, 32, [2, 10, 20, 28])
    for bx in range(0, 32, 8):
        for by in range(0, 32, 8):
            if (bx // 8 + by // 8) % 2 == 1:
                _brace(sc, bx + 1, by + 1, bx + 6, by + 6)
    files.append(sc.save("buildings/site_barracks_scaffold.png"))

    # Monument: two steps of pale marble slabs; the scaffold is three storeys of
    # poles with a ladder and a small crane holding a stone block at the top.
    cv = Canvas(48, 48)
    _dirt(cv, 303)
    for y in range(4, 44, 5):
        for x in range(2 + (y // 5) % 2 * 4, 44, 8):
            _slab(cv, x, y, min(x + 7, 45), y + 4, "grey3", "grey4", "grey1")
    for y in range(12, 36, 5):
        for x in range(10 + (y // 5) % 2 * 4, 36, 8):
            _slab(cv, x, y, min(x + 7, 37), y + 4, "grey4", "white", "grey2")
    cv.outline()
    files.append(cv.save("buildings/site_monument_base.png"))
    sc = _scaffold(48, 48, [2, 16, 30, 44], ladder=7)
    sc.hline(24, 46, 1, "brown3")              # the crane's beam on the top level
    sc.hline(24, 46, 2, "brown1")
    sc.vline(42, 3, 9, "outline")             # its rope
    _slab(sc, 39, 10, 45, 14, "grey3", "grey4", "grey1")   # the stone it lifts
    files.append(sc.save("buildings/site_monument_scaffold.png"))
    return files
